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
        let f = CGGammaValue(factors[id] ?? 1)
        return Table(r: o.r.map { $0 * f }, g: o.g.map { $0 * f }, b: o.b.map { $0 * f })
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

    /// After a display reconfiguration or a colour-profile change macOS reloads the tables;
    /// re-read the fresh ones and dim them again.
    func rebase() {
        guard factors.values.contains(where: { $0 < 1 }) else { originals.removeAll(); return }
        CGDisplayRestoreColorSyncSettings()
        originals.removeAll()
        for id in factors.keys { originals[id] = readTable(id); write(id) }
    }

    /// Something else (Night Shift, a profile change) may have replaced our table: put the dimming back.
    func verify() {
        for (id, f) in factors where f < 1 {
            guard let current = readTable(id), let want = expected(id) else { continue }
            let probe = current.r.count / 2
            if probe < want.r.count, abs(current.r[probe] - want.r[probe]) > 0.002 {
                originals[id] = current   // the new baseline from ColorSync
                write(id)
            }
        }
    }

    func forget(_ id: CGDirectDisplayID) { originals[id] = nil; factors[id] = nil }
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

    private func key(_ id: CGDirectDisplayID) -> String {
        "brightness.\(CGDisplayVendorNumber(id)).\(CGDisplayModelNumber(id)).\(CGDisplaySerialNumber(id))"
    }

    /// Call whenever the display list changes.
    func sync(with displays: [DisplayInfo]) {
        let external = displays.filter { $0.isPhysicalExternal && $0.mirrors == 0 }
        let ids = Set(external.map(\.id))
        for id in methods.keys where !ids.contains(id) {
            methods[id] = nil; values[id] = nil; channels[id] = nil; gamma.forget(id)
        }
        for d in external where methods[d.id] == nil {
            methods[d.id] = .probing
            let stored = UserDefaults.standard.object(forKey: key(d.id)) as? Double
            values[d.id] = stored ?? 1
            let id = d.id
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

    func method(_ id: CGDirectDisplayID) -> Method { methods[id] ?? .probing }
    func value(_ id: CGDirectDisplayID) -> Double { values[id] ?? 1 }
    func rebaseSoftwareDimming() { gamma.rebase() }
    func verifySoftwareDimming() { gamma.verify() }
}
