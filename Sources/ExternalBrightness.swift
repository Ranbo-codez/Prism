import AppKit
import CoreGraphics
import IOKit

// IOAVService is exported by IOKit on Apple silicon but has no public header.
@_silgen_name("IOAVServiceCreateWithService")
private func IOAVServiceCreateWithService(_ allocator: CFAllocator?, _ service: io_service_t) -> Unmanaged<CFTypeRef>?
@_silgen_name("IOAVServiceReadI2C")
private func IOAVServiceReadI2C(_ service: CFTypeRef, _ chip: UInt32, _ offset: UInt32, _ buffer: UnsafeMutableRawPointer, _ size: UInt32) -> IOReturn
@_silgen_name("IOAVServiceWriteI2C")
private func IOAVServiceWriteI2C(_ service: CFTypeRef, _ chip: UInt32, _ address: UInt32, _ buffer: UnsafeMutableRawPointer, _ size: UInt32) -> IOReturn

/// Hardware brightness over DDC/CI (the monitor's own backlight), Apple silicon only.
final class DDCChannel {
    private let service: CFTypeRef

    init(service: CFTypeRef) { self.service = service }

    /// Finds the AV service of the external display with this vendor/model, if any.
    static func find(vendor: UInt32, model: UInt32) -> DDCChannel? {
        var iterator = io_iterator_t()
        guard IORegistryEntryCreateIterator(IORegistryGetRootEntry(kIOMainPortDefault), kIOServicePlane,
                                            IOOptionBits(kIORegistryIterateRecursively), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var lastMatch = false
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            var nameBuf = [CChar](repeating: 0, count: 128)
            IORegistryEntryGetName(entry, &nameBuf)
            let name = String(cString: nameBuf)
            if name == "AppleCLCD2" || name == "IOMobileFramebufferShim" {
                let attrs = IORegistryEntryCreateCFProperty(entry, "DisplayAttributes" as CFString, nil, 0)?
                    .takeRetainedValue() as? [String: Any]
                let product = attrs?["ProductAttributes"] as? [String: Any]
                let v = (product?["LegacyManufacturerID"] as? NSNumber)?.uint32Value
                let p = (product?["ProductID"] as? NSNumber)?.uint32Value
                lastMatch = (v == vendor && p == model)
            } else if name == "DCPAVServiceProxy", lastMatch {
                let location = IORegistryEntryCreateCFProperty(entry, "Location" as CFString, nil, 0)?
                    .takeRetainedValue() as? String
                if location == "External", let av = IOAVServiceCreateWithService(kCFAllocatorDefault, entry) {
                    return DDCChannel(service: av.takeRetainedValue())
                }
            }
        }
        return nil
    }

    /// Get VCP feature (0x10 = luminance). Returns nil when the monitor doesn't answer correctly.
    func read(_ code: UInt8) -> (current: Int, maximum: Int)? {
        var packet: [UInt8] = [0x82, 0x01, code, 0]
        packet[3] = 0x6E ^ packet[0] ^ packet[1] ^ packet[2]
        for _ in 0..<3 {
            var wrote = false
            for _ in 0..<2 {
                usleep(10_000)
                if IOAVServiceWriteI2C(service, 0x37, 0x51, &packet, UInt32(packet.count)) == kIOReturnSuccess { wrote = true }
            }
            guard wrote else { usleep(20_000); continue }
            usleep(50_000)
            var reply = [UInt8](repeating: 0, count: 11)
            if IOAVServiceReadI2C(service, 0x37, 0x51, &reply, 11) == kIOReturnSuccess {
                var check: UInt8 = 0x50
                for i in 0..<10 { check ^= reply[i] }
                if check == reply[10], reply[2] == 0x02, reply[3] == 0x00, reply[4] == code {
                    let maximum = Int(reply[6]) << 8 | Int(reply[7])
                    let current = Int(reply[8]) << 8 | Int(reply[9])
                    if maximum > 0 { return (current, maximum) }
                }
            }
            usleep(20_000)
        }
        return nil
    }

    @discardableResult
    func write(_ code: UInt8, _ value: Int) -> Bool {
        var packet: [UInt8] = [0x84, 0x03, code, UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF), 0]
        packet[5] = 0x6E ^ 0x51 ^ packet[0] ^ packet[1] ^ packet[2] ^ packet[3] ^ packet[4]
        var ok = false
        for _ in 0..<2 {
            usleep(10_000)
            if IOAVServiceWriteI2C(service, 0x37, 0x51, &packet, UInt32(packet.count)) == kIOReturnSuccess { ok = true }
        }
        return ok
    }
}

/// Software dimming: scales the display's gamma table. Works on any monitor, needs no cable support,
/// and macOS restores the original colours automatically when Prism quits.
final class GammaDimmer {
    private struct Table { var r: [CGGammaValue]; var g: [CGGammaValue]; var b: [CGGammaValue] }
    private var originals: [CGDirectDisplayID: Table] = [:]
    private(set) var factors: [CGDirectDisplayID: Double] = [:]
    /// A tone curve on top of the dimming: channel gains (linear light), contrast and midtone gamma.
    struct Tone: Equatable {
        var r = 1.0, g = 1.0, b = 1.0
        var contrast = 1.0
        var midtones = 1.0
        var isIdentity: Bool { r >= 1 && g >= 1 && b >= 1 && abs(contrast - 1) < 0.001 && abs(midtones - 1) < 0.001 }
    }
    private(set) var tones: [CGDirectDisplayID: Tone] = [:]
    /// Lowest software-dimming level (Prism › Advanced).
    var floor = 0.1

    private func isActive(_ id: CGDirectDisplayID) -> Bool {
        (factors[id] ?? 1) < 1 || !(tones[id] ?? Tone()).isIdentity
    }

    private func readTable(_ id: CGDirectDisplayID) -> Table? {
        let capacity = CGDisplayGammaTableCapacity(id)
        guard capacity > 0 else { return nil }
        var r = [CGGammaValue](repeating: 0, count: Int(capacity))
        var g = r, b = r
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(id, capacity, &r, &g, &b, &count) == .success, count > 0 else { return nil }
        return Table(r: Array(r.prefix(Int(count))), g: Array(g.prefix(Int(count))), b: Array(b.prefix(Int(count))))
    }

    private func expected(_ id: CGDirectDisplayID) -> Table? {
        guard let o = originals[id] else { return nil }
        let f = factors[id] ?? 1, t = tones[id] ?? Tone()
        // The table holds gamma-encoded values: a linear-light gain k becomes k^(1/2.2) here.
        func curve(_ v: CGGammaValue, _ gain: Double) -> CGGammaValue {
            var x = Double(v)
            if t.midtones != 1 { x = pow(max(x, 0), 1 / t.midtones) }
            if t.contrast != 1 { x = (x - 0.5) * t.contrast + 0.5 }
            x = min(max(x, 0), 1) * f * pow(gain, 1 / 2.2)
            return CGGammaValue(min(max(x, 0), 1))
        }
        return Table(r: o.r.map { curve($0, t.r) }, g: o.g.map { curve($0, t.g) }, b: o.b.map { curve($0, t.b) })
    }

    private func write(_ id: CGDirectDisplayID) {
        guard let t = expected(id) else { return }
        CGSetDisplayTransferByTable(id, UInt32(t.r.count), t.r, t.g, t.b)
    }

    func set(_ id: CGDirectDisplayID, factor: Double) {
        if originals[id] == nil { originals[id] = readTable(id) }
        factors[id] = min(max(factor, floor), 1)
        write(id)
    }

    func setTone(_ id: CGDirectDisplayID, _ tone: Tone) {
        if originals[id] == nil { originals[id] = readTable(id) }
        tones[id] = tone
        write(id)
    }

    /// After a display reconfiguration or a colour-profile change macOS reloads the tables;
    /// re-read the fresh ones and dim them again.
    func rebase() {
        let active = Set(factors.keys).union(tones.keys).filter(isActive)
        guard !active.isEmpty else { originals.removeAll(); return }
        CGDisplayRestoreColorSyncSettings()
        originals.removeAll()
        for id in active { originals[id] = readTable(id); write(id) }
    }

    /// Something else (Night Shift, a profile change) may have replaced our table: put the dimming back.
    func verify() {
        for id in Set(factors.keys).union(tones.keys) where isActive(id) {
            guard let current = readTable(id), let want = expected(id) else { continue }
            let probe = current.r.count / 2
            if probe < want.r.count, abs(current.r[probe] - want.r[probe]) > 0.002 {
                originals[id] = current   // the new baseline from ColorSync
                write(id)
            }
        }
    }

    func forget(_ id: CGDirectDisplayID) { originals[id] = nil; factors[id] = nil; tones[id] = nil }
}

/// Brightness for external displays: DDC when the monitor accepts it, otherwise software dimming.
final class ExternalBrightness {
    static let shared = ExternalBrightness()
    enum Method: Equatable { case probing, ddc, software }

    private let gamma = GammaDimmer()
    private var channels: [CGDirectDisplayID: DDCChannel] = [:]
    private var ddcMax: [CGDirectDisplayID: Int] = [:]
    private(set) var methods: [CGDirectDisplayID: Method] = [:]
    private(set) var values: [CGDirectDisplayID: Double] = [:]
    private let queue = DispatchQueue(label: "prism.ddc", qos: .userInitiated)
    private var pendingWrite: [CGDirectDisplayID: Int] = [:]
    var onChange: (() -> Void)?

    /// Colour temperature per display (kelvin) and the display's own white, from its EDID.
    private(set) var pictures: [CGDirectDisplayID: PictureSettings] = [:]
    private(set) var nativeKelvin: [CGDirectDisplayID: Double] = [:]
    private var gamuts: [CGDirectDisplayID: Gamut] = [:]
    private var gammas: [CGDirectDisplayID: Double] = [:]
    private var names: [CGDirectDisplayID: String] = [:]

    /// "Follow built-in brightness": external level = built-in level × ratio.
    private(set) var followRatio: [CGDirectDisplayID: Double] = [:]
    private var builtInID: CGDirectDisplayID?
    private var lastBuiltIn: Double?
    private var followTimer: Timer?

    private func id(_ id: CGDirectDisplayID) -> String {
        "\(CGDisplayVendorNumber(id)).\(CGDisplayModelNumber(id)).\(CGDisplaySerialNumber(id))"
    }
    private func key(_ id: CGDirectDisplayID) -> String { "brightness." + self.id(id) }

    /// Call whenever the display list changes.
    func sync(with displays: [DisplayInfo]) {
        let external = displays.filter { $0.isPhysicalExternal && $0.mirrors == 0 }
        let ids = Set(external.map(\.id))
        builtInID = displays.first(where: \.isBuiltIn)?.id
        for id in methods.keys where !ids.contains(id) {
            methods[id] = nil; values[id] = nil; channels[id] = nil; gamma.forget(id)
            pictures[id] = nil; followRatio[id] = nil
        }
        for d in external where methods[d.id] == nil {
            methods[d.id] = .probing
            let stored = UserDefaults.standard.object(forKey: key(d.id)) as? Double
            values[d.id] = stored ?? 1
            let id = d.id
            let details = Identity.monitor(id, fallbackName: d.name)
            gamuts[id] = details.gamut
            gammas[id] = details.gamma
            names[id] = [details.maker, details.model].compactMap { $0 }.joined(separator: " ")
            nativeKelvin[id] = (details.gamut?.whiteKelvin).map { min(max($0, 5000), 9300) } ?? 6500
            var picture = PictureSettings()
            if let data = UserDefaults.standard.data(forKey: "picture." + self.id(id)),
               let saved = try? JSONDecoder().decode(PictureSettings.self, from: data) {
                picture = saved
            } else if let k = UserDefaults.standard.object(forKey: "warmth." + self.id(id)) as? Double {
                picture.kelvin = k   // from Prism 1.0
            }
            if !picture.isNeutral { pictures[id] = picture; applyPicture(id) }
            if let r = UserDefaults.standard.object(forKey: "follow." + self.id(id)) as? Double { followRatio[id] = r }
            if PrismSettings.current.softwareOnly {
                methods[id] = .software
                if let stored, stored < 1 { gamma.set(id, factor: stored) }
                continue
            }
            let vendor = CGDisplayVendorNumber(id), model = CGDisplayModelNumber(id)
            queue.async { [weak self] in
                let channel = DDCChannel.find(vendor: vendor, model: model)
                let reading = channel?.read(0x10)
                DispatchQueue.main.async {
                    guard let self, self.methods[id] == .probing else { return }
                    if let channel, let reading {
                        self.channels[id] = channel
                        self.ddcMax[id] = reading.maximum
                        self.methods[id] = .ddc
                        self.values[id] = Double(reading.current) / Double(reading.maximum)
                    } else {
                        self.methods[id] = .software
                        if let stored, stored < 1 { self.gamma.set(id, factor: stored) }
                    }
                    self.onChange?()
                }
            }
        }
        gamma.rebase()
        updateFollowTimer()
    }

    func set(_ id: CGDirectDisplayID, _ value: Double) {
        let v = min(max(value, 0), 1)
        values[id] = v
        UserDefaults.standard.set(v, forKey: key(id))
        switch methods[id] {
        case .ddc:
            guard let channel = channels[id], let maximum = ddcMax[id] else { return }
            let raw = Int((v * Double(maximum)).rounded())
            let needsWorker = pendingWrite[id] == nil
            pendingWrite[id] = raw
            if needsWorker {
                // Coalesce slider drags: only the latest value is sent.
                queue.async { [weak self] in
                    while true {
                        var next: Int?
                        DispatchQueue.main.sync {
                            next = self?.pendingWrite[id]
                            self?.pendingWrite[id] = nil
                        }
                        guard let value = next else { break }
                        channel.write(0x10, value)
                    }
                }
            }
        case .software:
            gamma.set(id, factor: v)
        default:
            break
        }
    }

    // MARK: Picture (warmth, tint, contrast, midtones, levels, saturation)

    func picture(_ id: CGDirectDisplayID) -> PictureSettings { pictures[id] ?? .neutral }

    func setPicture(_ id: CGDirectDisplayID, _ p: PictureSettings) {
        let key = "picture." + self.id(id)
        if p.isNeutral {
            UserDefaults.standard.removeObject(forKey: key)
            pictures[id] = nil
        } else {
            UserDefaults.standard.set(try? JSONEncoder().encode(p), forKey: key)
            pictures[id] = p
        }
        UserDefaults.standard.removeObject(forKey: "warmth." + self.id(id))
        applyPicture(id)
    }

    private func applyPicture(_ id: CGDirectDisplayID) {
        let p = pictures[id] ?? .neutral
        let native = nativeKelvin[id] ?? 6500
        var r = 1.0, g = 1.0, b = 1.0
        if let k = p.kelvin {
            let w = WhiteBalance.gains(kelvin: k, native: native, gamut: gamuts[id])
            r = w.r; g = w.g; b = w.b
        }
        // Tint: towards magenta takes green away; towards green takes red and blue away.
        if p.tint > 0 { g *= 1 - 0.3 * p.tint } else if p.tint < 0 { r *= 1 + 0.3 * p.tint; b *= 1 + 0.3 * p.tint }
        r *= p.red; g *= p.green; b *= p.blue
        let top = max(r, g, b, 0.001)
        gamma.setTone(id, GammaDimmer.Tone(r: r / top, g: g / top, b: b / top, contrast: p.contrast, midtones: p.midtones))
        SaturationProfiles.shared.set(id, key: self.id(id), saturation: p.saturation, gamut: gamuts[id],
                                      gamma: gammas[id], name: names[id] ?? "Display")
    }

    func native(_ id: CGDirectDisplayID) -> Double { nativeKelvin[id] ?? 6500 }
    func canAdjustSaturation(_ id: CGDirectDisplayID) -> Bool { gamuts[id] != nil }

    /// The user picked a colour profile in the list: that replaces any saturation profile.
    func userChoseProfile(_ id: CGDirectDisplayID) {
        SaturationProfiles.shared.userChoseProfile(id, key: self.id(id))
        guard var p = pictures[id], p.saturation != 1 else { return }
        p.saturation = 1
        pictures[id] = p.isNeutral ? nil : p
        UserDefaults.standard.set(p.isNeutral ? nil : try? JSONEncoder().encode(p), forKey: "picture." + self.id(id))
    }

    /// On quit: put every display's own profile back (macOS resets the gamma tables by itself).
    func restoreProfilesForQuit() {
        for id in pictures.keys { SaturationProfiles.shared.restore(id, key: self.id(id)) }
    }

    // MARK: Follow the built-in display

    func setFollow(_ id: CGDirectDisplayID, _ on: Bool) {
        if on, let b = builtInID, let level = BuiltInBrightness.get(b) {
            let ratio = level > 0.05 ? min(max(value(id) / level, 0.2), 3) : 1
            followRatio[id] = ratio
            UserDefaults.standard.set(ratio, forKey: "follow." + self.id(id))
            lastBuiltIn = level
        } else {
            followRatio[id] = nil
            UserDefaults.standard.removeObject(forKey: "follow." + self.id(id))
        }
        updateFollowTimer()
    }

    /// The user moved this display's own slider while following: keep the new offset.
    func rebaseFollow(_ id: CGDirectDisplayID) {
        guard followRatio[id] != nil, let b = builtInID, let level = BuiltInBrightness.get(b), level > 0.05 else { return }
        followRatio[id] = min(max(value(id) / level, 0.2), 3)
        UserDefaults.standard.set(followRatio[id], forKey: "follow." + self.id(id))
    }

    private func updateFollowTimer() {
        let needed = !followRatio.isEmpty && builtInID != nil
        if needed, followTimer == nil {
            followTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in self?.followTick() }
        } else if !needed {
            followTimer?.invalidate(); followTimer = nil
        }
    }

    private func followTick() {
        guard let b = builtInID, let level = BuiltInBrightness.get(b) else { return }
        if let last = lastBuiltIn, abs(last - level) < 0.004 { return }
        lastBuiltIn = level
        for (id, ratio) in followRatio where methods[id] == .ddc || methods[id] == .software {
            set(id, min(max(level * ratio, 0.02), 1))
        }
        onChange?()
    }

    func method(_ id: CGDirectDisplayID) -> Method { methods[id] ?? .probing }
    func value(_ id: CGDirectDisplayID) -> Double { values[id] ?? 1 }
    func rebaseSoftwareDimming() { gamma.rebase() }

    /// How dark software dimming may go (Options › Advanced).
    func setDimFloor(_ floor: Double) {
        gamma.floor = floor
        for (id, m) in methods where m == .software { gamma.set(id, factor: values[id] ?? 1) }
    }

    /// Forgets how each monitor is controlled, so the next sync picks again (after "Software only" changes).
    func reprobe() {
        for (id, m) in methods {
            if m == .software { gamma.set(id, factor: 1) }
            // The monitor keeps its own backlight level; start software dimming from full so it doesn't double up.
            if m == .ddc, PrismSettings.current.softwareOnly { values[id] = 1; UserDefaults.standard.set(1.0, forKey: key(id)) }
            channels[id] = nil; ddcMax[id] = nil
        }
        methods = [:]
    }
    func verifySoftwareDimming() { gamma.verify() }
}
