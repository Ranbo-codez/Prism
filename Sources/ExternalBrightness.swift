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
    /// Per-channel white-balance gains in linear light (1 = unchanged).
    private(set) var gains: [CGDirectDisplayID: (r: Double, g: Double, b: Double)] = [:]

    private func isActive(_ id: CGDirectDisplayID) -> Bool {
        let f = factors[id] ?? 1, g = gains[id] ?? (1, 1, 1)
        return f < 1 || g.r < 1 || g.g < 1 || g.b < 1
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
        let f = factors[id] ?? 1, g = gains[id] ?? (1, 1, 1)
        // The table holds gamma-encoded values: a linear-light gain k becomes k^(1/2.2) here.
        let fr = CGGammaValue(f * pow(g.r, 1 / 2.2)), fg = CGGammaValue(f * pow(g.g, 1 / 2.2)), fb = CGGammaValue(f * pow(g.b, 1 / 2.2))
        return Table(r: o.r.map { $0 * fr }, g: o.g.map { $0 * fg }, b: o.b.map { $0 * fb })
    }

    private func write(_ id: CGDirectDisplayID) {
        guard let t = expected(id) else { return }
        CGSetDisplayTransferByTable(id, UInt32(t.r.count), t.r, t.g, t.b)
    }

    func set(_ id: CGDirectDisplayID, factor: Double) {
        if originals[id] == nil { originals[id] = readTable(id) }
        factors[id] = min(max(factor, 0.1), 1)
        write(id)
    }

    func setGains(_ id: CGDirectDisplayID, _ g: (r: Double, g: Double, b: Double)) {
        if originals[id] == nil { originals[id] = readTable(id) }
        gains[id] = g
        write(id)
    }

    /// After a display reconfiguration or a colour-profile change macOS reloads the tables;
    /// re-read the fresh ones and dim them again.
    func rebase() {
        let active = Set(factors.keys).union(gains.keys).filter(isActive)
        guard !active.isEmpty else { originals.removeAll(); return }
        CGDisplayRestoreColorSyncSettings()
        originals.removeAll()
        for id in active { originals[id] = readTable(id); write(id) }
    }

    /// Something else (Night Shift, a profile change) may have replaced our table: put the dimming back.
    func verify() {
        for id in Set(factors.keys).union(gains.keys) where isActive(id) {
            guard let current = readTable(id), let want = expected(id) else { continue }
            let probe = current.r.count / 2
            if probe < want.r.count, abs(current.r[probe] - want.r[probe]) > 0.002 {
                originals[id] = current   // the new baseline from ColorSync
                write(id)
            }
        }
    }

    func forget(_ id: CGDirectDisplayID) { originals[id] = nil; factors[id] = nil; gains[id] = nil }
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
    private(set) var warmth: [CGDirectDisplayID: Double] = [:]
    private(set) var nativeKelvin: [CGDirectDisplayID: Double] = [:]
    private var gamuts: [CGDirectDisplayID: Gamut] = [:]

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
            warmth[id] = nil; followRatio[id] = nil
        }
        for d in external where methods[d.id] == nil {
            methods[d.id] = .probing
            let stored = UserDefaults.standard.object(forKey: key(d.id)) as? Double
            values[d.id] = stored ?? 1
            let id = d.id
            let details = Identity.monitor(id, fallbackName: d.name)
            gamuts[id] = details.gamut
            nativeKelvin[id] = (details.gamut?.whiteKelvin).map { min(max($0, 5000), 9300) } ?? 6500
            if let k = UserDefaults.standard.object(forKey: "warmth." + self.id(id)) as? Double { applyWarmth(id, k) }
            if let r = UserDefaults.standard.object(forKey: "follow." + self.id(id)) as? Double { followRatio[id] = r }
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

    // MARK: Warmth (white balance)

    /// Sets the display's white to `kelvin`, using the display's own primaries. Its native white = no change.
    func setWarmth(_ id: CGDirectDisplayID, _ kelvin: Double?) {
        if let kelvin {
            UserDefaults.standard.set(kelvin, forKey: "warmth." + self.id(id))
            applyWarmth(id, kelvin)
        } else {
            UserDefaults.standard.removeObject(forKey: "warmth." + self.id(id))
            warmth[id] = nil
            gamma.setGains(id, (1, 1, 1))
        }
    }

    private func applyWarmth(_ id: CGDirectDisplayID, _ kelvin: Double) {
        warmth[id] = kelvin
        let native = nativeKelvin[id] ?? 6500
        gamma.setGains(id, WhiteBalance.gains(kelvin: kelvin, native: native, gamut: gamuts[id]))
    }

    func native(_ id: CGDirectDisplayID) -> Double { nativeKelvin[id] ?? 6500 }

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
    func verifySoftwareDimming() { gamma.verify() }
}
