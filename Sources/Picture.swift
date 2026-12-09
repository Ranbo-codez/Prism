import AppKit
import ColorSync

/// Picture adjustments for one external display. Everything except saturation goes into the display's
/// gamma table (macOS resets it when Prism quits); saturation needs a colour profile (see `SaturationProfiles`).
struct PictureSettings: Codable, Equatable {
    /// White point in kelvin; nil = the display's own white.
    var kelvin: Double?
    /// -1 = greener, +1 = more magenta.
    var tint = 0.0
    /// 1 = unchanged; above 1 = punchier, below 1 = flatter.
    var contrast = 1.0
    /// Gamma for the midtones: above 1 = brighter midtones, below 1 = darker.
    var midtones = 1.0
    /// Channel levels, 0.5…1.
    var red = 1.0
    var green = 1.0
    var blue = 1.0
    /// 1 = the display's own colours; below 1 = calmer, above 1 = more vivid.
    var saturation = 1.0

    static let neutral = PictureSettings()
    var isNeutral: Bool { self == .neutral }
}

// MARK: - ICC profiles

/// Writes a small ICC v2 display profile (matrix + gamma), the same structure macOS builds from a monitor's EDID.
enum ICCProfile {
    private static let d50 = (x: 0.9642, y: 1.0, z: 0.8249)

    /// Primaries pushed away from (saturation < 1) or towards (> 1) the white point. Telling ColorSync the panel is
    /// wider than it is makes everything it draws calmer; narrower makes it more vivid.
    static func adjusted(_ g: Gamut, saturation s: Double) -> Gamut {
        let k = 1 / max(s, 0.1)
        func move(_ p: Chroma) -> Chroma { Chroma(x: g.white.x + (p.x - g.white.x) * k, y: g.white.y + (p.y - g.white.y) * k) }
        return Gamut(red: move(g.red), green: move(g.green), blue: move(g.blue), white: g.white)
    }

    /// The profile's colorants (D50-adapted, as ICC requires) for `gamut`, or nil if the primaries are degenerate.
    static func colorants(_ g: Gamut) -> (r: [Double], g: [Double], b: [Double], white: [Double])? {
        func xyz(_ c: Chroma) -> [Double] { [c.x / c.y, 1, (1 - c.x - c.y) / c.y] }
        let r = xyz(g.red), gr = xyz(g.green), b = xyz(g.blue), w = xyz(g.white)
        let m = [[r[0], gr[0], b[0]], [r[1], gr[1], b[1]], [r[2], gr[2], b[2]]]
        guard let s = Matrix3.solve(m, w) else { return nil }
        let cols = [r.map { $0 * s[0] }, gr.map { $0 * s[1] }, b.map { $0 * s[2] }]
        // Bradford adaptation from the display's white to D50.
        let brad = [[0.8951, 0.2664, -0.1614], [-0.7502, 1.7135, 0.0367], [0.0389, -0.0685, 1.0296]]
        let inv = [[0.9869929, -0.1470543, 0.1599627], [0.4323053, 0.5183603, 0.0492912], [-0.0085287, 0.0400428, 0.9684867]]
        let src = Matrix3.apply(brad, w), dst = Matrix3.apply(brad, [d50.x, d50.y, d50.z])
        func adapt(_ v: [Double]) -> [Double] {
            let cone = Matrix3.apply(brad, v)
            return Matrix3.apply(inv, [cone[0] * dst[0] / src[0], cone[1] * dst[1] / src[1], cone[2] * dst[2] / src[2]])
        }
        return (adapt(cols[0]), adapt(cols[1]), adapt(cols[2]), w)
    }

    static func make(description: String, gamut: Gamut, gamma: Double = 2.2) -> Data? {
        guard let c = colorants(gamut) else { return nil }
        func be32(_ v: UInt32) -> Data { withUnsafeBytes(of: v.bigEndian) { Data($0) } }
        func be16(_ v: UInt16) -> Data { withUnsafeBytes(of: v.bigEndian) { Data($0) } }
        func s15(_ v: Double) -> Data { be32(UInt32(bitPattern: Int32((v * 65536).rounded()))) }
        func sig(_ s: String) -> Data { Data(s.utf8.prefix(4)) }
        func xyzTag(_ v: [Double]) -> Data { sig("XYZ ") + be32(0) + s15(v[0]) + s15(v[1]) + s15(v[2]) }
        let ascii = Data(description.unicodeScalars.map { $0.isASCII ? UInt8($0.value) : UInt8(ascii: "-") })
        let desc = sig("desc") + be32(0) + be32(UInt32(ascii.count + 1)) + ascii + Data([0])
            + be32(0) + be32(0) + be16(0) + Data([0]) + Data(count: 67)
        let copyright = Data("No copyright, use freely. Made by Prism.".utf8)
        let cprt = sig("text") + be32(0) + copyright + Data([0])
        let curve = sig("curv") + be32(0) + be32(1) + be16(UInt16((gamma * 256).rounded()))
        let tags: [(String, Data)] = [("desc", desc), ("cprt", cprt), ("wtpt", xyzTag(c.white)),
                ("rXYZ", xyzTag(c.r)), ("gXYZ", xyzTag(c.g)), ("bXYZ", xyzTag(c.b)),
                ("rTRC", curve), ("gTRC", curve), ("bTRC", curve)]

        let tableSize = 4 + 12 * tags.count
        let offset = 128 + tableSize
        var table = be32(UInt32(tags.count)), body = Data()
        for (name, data) in tags {
            while (offset + body.count) % 4 != 0 { body.append(0) }
            table += sig(name) + be32(UInt32(offset + body.count)) + be32(UInt32(data.count))
            body += data
        }
        while body.count % 4 != 0 { body.append(0) }
        let total = 128 + tableSize + body.count
        let now = Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "UTC")!, from: Date())
        var header = be32(UInt32(total)) + sig("appl") + be32(0x0240_0000) + sig("mntr") + sig("RGB ") + sig("XYZ ")
        for v in [now.year!, now.month!, now.day!, now.hour!, now.minute!, now.second!] { header += be16(UInt16(v)) }
        header += sig("acsp") + sig("APPL") + be32(0) + be32(0) + be32(0) + Data(count: 8) + be32(0)
        header += s15(d50.x) + s15(d50.y) + s15(d50.z) + sig("Prsm") + Data(count: 16) + Data(count: 28)
        return header + table + body
    }
}

enum Matrix3 {
    static func apply(_ m: [[Double]], _ v: [Double]) -> [Double] {
        (0..<3).map { i in m[i][0] * v[0] + m[i][1] * v[1] + m[i][2] * v[2] }
    }
    static func det(_ m: [[Double]]) -> Double {
        m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1]) - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
            + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0])
    }
    static func solve(_ a: [[Double]], _ v: [Double]) -> [Double]? {
        let d = det(a)
        guard abs(d) > 1e-12 else { return nil }
        func replaced(_ col: Int) -> [[Double]] { a.enumerated().map { i, row in row.enumerated().map { j, x in j == col ? v[i] : x } } }
        return [det(replaced(0)) / d, det(replaced(1)) / d, det(replaced(2)) / d]
    }
}

// MARK: - Saturation through a generated profile

/// Saturation can't be done with a gamma table (it mixes channels), so Prism writes a profile with adjusted
/// primaries and sets it on the display. The display's previous profile is remembered and put back when
/// saturation returns to normal, when you pick another profile, or when Prism quits.
final class SaturationProfiles {
    static let shared = SaturationProfiles()
    static let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/ColorSync/Profiles")
    static let prefix = "Prism Saturation"
    private var pending: [CGDirectDisplayID: DispatchWorkItem] = [:]
    private(set) var active: [CGDirectDisplayID: URL] = [:]
    /// The saturation each display was last asked for, so other sliders don't re-apply the profile.
    private var requested: [CGDirectDisplayID: Double] = [:]
    var onApplied: ((CGDirectDisplayID) -> Void)?

    private func baseKey(_ key: String) -> String { "picture.baseProfile." + key }

    /// Applies (debounced) the saturation for a display. `key` identifies the monitor in Prism's preferences.
    func set(_ id: CGDirectDisplayID, key: String, saturation: Double, gamut: Gamut?, gamma: Double?, name: String) {
        let rounded = (saturation * 100).rounded() / 100
        if let last = requested[id], last == rounded { return }
        if requested[id] == nil, rounded == 1, UserDefaults.standard.string(forKey: baseKey(key)) == nil { requested[id] = 1; return }
        requested[id] = rounded
        pending[id]?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.apply(id, key: key, saturation: saturation, gamut: gamut, gamma: gamma, name: name)
        }
        pending[id] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    private func apply(_ id: CGDirectDisplayID, key: String, saturation: Double, gamut: Gamut?, gamma: Double?, name: String) {
        if abs(saturation - 1) < 0.005 { restore(id, key: key); return }
        guard let gamut else { return }
        let defaults = UserDefaults.standard
        if defaults.string(forKey: baseKey(key)) == nil {
            let current = ColorProfiles.customProfileURL(for: id)
            let isOurs = current?.lastPathComponent.hasPrefix(Self.prefix) == true
            defaults.set(isOurs ? "default" : (current?.path ?? "default"), forKey: baseKey(key))
        }
        let percent = Int((saturation * 100).rounded())
        let safeName = name.replacingOccurrences(of: "/", with: "-")
        let url = Self.folder.appendingPathComponent("\(Self.prefix) \(percent)% – \(safeName).icc")
        guard let data = ICCProfile.make(description: "Prism – \(name) – saturation \(percent)%",
                                         gamut: ICCProfile.adjusted(gamut, saturation: saturation), gamma: gamma ?? 2.2)
        else { return }
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch { NSLog("Prism: couldn't write profile: %@", "\(error)"); return }
        guard ColorProfiles.setProfile(url, for: id) else { return }
        let previous = active[id]
        active[id] = url
        if let previous, previous != url { try? FileManager.default.removeItem(at: previous) }
        removeStrays(keeping: Set(active.values))
        onApplied?(id)
    }

    /// Puts back the profile the display had before Prism's saturation profile.
    func restore(_ id: CGDirectDisplayID, key: String) {
        pending[id]?.cancel()
        requested[id] = 1
        let defaults = UserDefaults.standard
        guard let base = defaults.string(forKey: baseKey(key)) else { return }
        ColorProfiles.setProfile(base == "default" ? nil : URL(fileURLWithPath: base), for: id)
        defaults.removeObject(forKey: baseKey(key))
        if let url = active[id] { try? FileManager.default.removeItem(at: url) }
        active[id] = nil
        removeStrays(keeping: Set(active.values))
        onApplied?(id)
    }

    /// The user chose a profile themselves: forget the remembered one, so it isn't restored over their choice.
    func userChoseProfile(_ id: CGDirectDisplayID, key: String) {
        pending[id]?.cancel()
        requested[id] = 1
        UserDefaults.standard.removeObject(forKey: baseKey(key))
        if let url = active[id] { try? FileManager.default.removeItem(at: url) }
        active[id] = nil
    }

    func isOurs(_ url: URL?) -> Bool { url?.lastPathComponent.hasPrefix(Self.prefix) == true }

    private func removeStrays(keeping: Set<URL>) {
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? []
        for f in files where f.lastPathComponent.hasPrefix(Self.prefix) && !keeping.contains(f) {
            try? FileManager.default.removeItem(at: f)
        }
    }
}
