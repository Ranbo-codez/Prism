import AppKit
import IOKit

// Identifies the monitor and the Mac from what the hardware reports about itself:
// the monitor's EDID (the data block every display sends over the cable) and the Mac's device tree.
// Nothing here is guessed from a lookup list, and nothing is sent anywhere.

/// A point on the CIE 1931 xy chromaticity diagram.
struct Chroma: Equatable {
    var x: Double
    var y: Double
}

/// The colours a screen can show: its red, green and blue primaries and its white.
struct Gamut: Equatable {
    var red: Chroma
    var green: Chroma
    var blue: Chroma
    var white: Chroma

    static let sRGB = Gamut(red: .init(x: 0.640, y: 0.330), green: .init(x: 0.300, y: 0.600),
                            blue: .init(x: 0.150, y: 0.060), white: .init(x: 0.3127, y: 0.3290))
    static let displayP3 = Gamut(red: .init(x: 0.680, y: 0.320), green: .init(x: 0.265, y: 0.690),
                                 blue: .init(x: 0.150, y: 0.060), white: .init(x: 0.3127, y: 0.3290))

    var triangle: [Chroma] { [red, green, blue] }

    /// Share of `reference`'s triangle this gamut covers (0…1), the usual "% sRGB / % P3" figure.
    func coverage(of reference: Gamut) -> Double {
        let overlap = Polygon.clip(reference.triangle, by: triangle)
        let area = Polygon.area(reference.triangle)
        return area > 0 ? min(Polygon.area(overlap) / area, 1) : 0
    }

    /// Correlated colour temperature of the white point (McCamy's approximation), in kelvin.
    var whiteKelvin: Double {
        let n = (white.x - 0.3320) / (0.1858 - white.y)
        return 449 * n * n * n + 3525 * n * n + 6823.3 * n + 5520.33
    }
}

enum Polygon {
    static func area(_ p: [Chroma]) -> Double {
        guard p.count > 2 else { return 0 }
        var sum = 0.0
        for i in p.indices {
            let a = p[i], b = p[(i + 1) % p.count]
            sum += a.x * b.y - b.x * a.y
        }
        return abs(sum) / 2
    }

    /// Sutherland–Hodgman: `subject` clipped to the convex polygon `clip`.
    static func clip(_ subject: [Chroma], by clip: [Chroma]) -> [Chroma] {
        // Work counter-clockwise.
        let ccw: [Chroma] = signedArea(clip) < 0 ? clip.reversed() : clip
        var output = subject
        for i in ccw.indices {
            let a = ccw[i], b = ccw[(i + 1) % ccw.count]
            let input = output
            output = []
            guard !input.isEmpty else { break }
            func inside(_ p: Chroma) -> Bool { (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) >= 0 }
            func intersect(_ p: Chroma, _ q: Chroma) -> Chroma {
                let a1 = b.y - a.y, b1 = a.x - b.x, c1 = a1 * a.x + b1 * a.y
                let a2 = q.y - p.y, b2 = p.x - q.x, c2 = a2 * p.x + b2 * p.y
                let det = a1 * b2 - a2 * b1
                guard abs(det) > 1e-12 else { return p }
                return Chroma(x: (b2 * c1 - b1 * c2) / det, y: (a1 * c2 - a2 * c1) / det)
            }
            for j in input.indices {
                let current = input[j], previous = input[(j + input.count - 1) % input.count]
                if inside(current) {
                    if !inside(previous) { output.append(intersect(previous, current)) }
                    output.append(current)
                } else if inside(previous) {
                    output.append(intersect(previous, current))
                }
            }
        }
        return output
    }

    private static func signedArea(_ p: [Chroma]) -> Double {
        var sum = 0.0
        for i in p.indices {
            let a = p[i], b = p[(i + 1) % p.count]
            sum += a.x * b.y - b.x * a.y
        }
        return sum / 2
    }
}

// MARK: - EDID

/// The parts of a monitor's EDID that Prism shows. Parsed from the raw bytes; the serial number is never read.
struct EDID: Equatable {
    var manufacturerCode = ""
    var productCode: UInt16 = 0
    var name: String?
    var week: Int?
    var year: Int?
    var version = ""
    var widthMM: Double?
    var heightMM: Double?
    var pixels: (width: Int, height: Int)?
    var maxRefresh: Int?
    var bitDepth: Int?
    var interface: String?
    var gamma: Double?
    var sRGBDefault = false
    var gamut: Gamut?
    var hdrPeakNits: Int?
    var hdrFormats: [String] = []
    /// The kind of port macOS found the monitor on, when the EDID doesn't say (DisplayPort covers USB-C too).
    var transport: String?

    static func == (a: EDID, b: EDID) -> Bool {
        a.manufacturerCode == b.manufacturerCode && a.productCode == b.productCode && a.name == b.name
    }

    var vendorNumber: UInt32 {
        let letters = Array(manufacturerCode.utf8)
        guard letters.count == 3 else { return 0 }
        return letters.reduce(UInt32(0)) { ($0 << 5) | UInt32($1 - 64) }
    }

    init() {}

    init?(_ data: Data) {
        let b = [UInt8](data)
        guard b.count >= 128, b[0...7].elementsEqual([0, 255, 255, 255, 255, 255, 255, 0]) else { return nil }
        let v = UInt16(b[8]) << 8 | UInt16(b[9])
        manufacturerCode = String(bytes: [UInt8((v >> 10) & 31) + 64, UInt8((v >> 5) & 31) + 64, UInt8(v & 31) + 64],
                                  encoding: .ascii) ?? ""
        productCode = UInt16(b[10]) | UInt16(b[11]) << 8
        if b[16] > 0 && b[16] <= 54 { week = Int(b[16]) }
        if b[17] > 0 { year = Int(b[17]) + 1990 }
        version = "\(b[18]).\(b[19])"
        let isV14 = b[18] == 1 && b[19] >= 4
        if b[20] & 0x80 != 0 && isV14 {
            let depths = [1: 6, 2: 8, 3: 10, 4: 12, 5: 14, 6: 16]
            bitDepth = depths[Int((b[20] >> 4) & 7)]
            interface = [1: "DVI", 2: "HDMI", 3: "HDMI", 4: "MDDI", 5: "DisplayPort"][Int(b[20] & 0x0F)]
        }
        if b[21] > 0 && b[22] > 0 { widthMM = Double(b[21]) * 10; heightMM = Double(b[22]) * 10 }
        if b[23] != 0xFF { gamma = (Double(b[23]) + 100) / 100 }
        sRGBDefault = b[24] & 0x04 != 0

        func c(_ hi: UInt8, _ lo: UInt8) -> Double { Double(Int(hi) << 2 | Int(lo)) / 1024 }
        let lo1 = b[25], lo2 = b[26]
        let g = Gamut(red: .init(x: c(b[27], lo1 >> 6 & 3), y: c(b[28], lo1 >> 4 & 3)),
                      green: .init(x: c(b[29], lo1 >> 2 & 3), y: c(b[30], lo1 & 3)),
                      blue: .init(x: c(b[31], lo2 >> 6 & 3), y: c(b[32], lo2 >> 4 & 3)),
                      white: .init(x: c(b[33], lo2 >> 2 & 3), y: c(b[34], lo2 & 3)))
        if Polygon.area(g.triangle) > 0.05, g.white.y > 0.1 { gamut = g }

        for i in 0..<4 {
            let d = Array(b[(54 + 18 * i)..<(72 + 18 * i)])
            if d[0] != 0 || d[1] != 0 {
                if pixels == nil {
                    let w = Int(d[2]) | Int(d[4] & 0xF0) << 4, h = Int(d[5]) | Int(d[7] & 0xF0) << 4
                    if w > 0 && h > 0 { pixels = (w, h) }
                    let wmm = Int(d[12]) | Int(d[14] & 0xF0) << 4, hmm = Int(d[13]) | Int(d[14] & 0x0F) << 8
                    if wmm > 0 && hmm > 0 { widthMM = Double(wmm); heightMM = Double(hmm) }
                }
                continue
            }
            switch d[3] {
            case 0xFC:
                let text = String(bytes: d[5...].prefix { $0 != 0x0A }, encoding: .ascii)?
                    .trimmingCharacters(in: .whitespaces)
                if let text, !text.isEmpty { name = text }
            case 0xFD:
                maxRefresh = Int(d[6]) + (isV14 && d[4] & 0x02 != 0 ? 255 : 0)
            default:
                break   // 0xFF is the serial number: deliberately ignored.
            }
        }

        // CTA-861 extension blocks: HDR static metadata.
        var offset = 128
        while offset + 128 <= b.count {
            let block = Array(b[offset..<(offset + 128)])
            offset += 128
            guard block[0] == 0x02 else { continue }
            let end = min(Int(block[2]), 127)
            var i = 4
            while i < end {
                let tag = block[i] >> 5, length = Int(block[i] & 31)
                if tag == 7, length >= 3, i + length < 128, block[i + 1] == 6 {
                    let eotf = block[i + 2]
                    if eotf & 0x04 != 0 { hdrFormats.append("HDR10") }
                    if eotf & 0x08 != 0 { hdrFormats.append("HLG") }
                    if length >= 4, block[i + 4] > 0 {
                        hdrPeakNits = Int((50 * pow(2, Double(block[i + 4]) / 32)).rounded())
                    }
                }
                i += length + 1
            }
        }
    }
}

// MARK: - Monitor and Mac

/// Everything Prism knows about one screen.
struct ScreenDetails: Equatable {
    var maker: String?
    var model: String
    var diagonalInches: Double?
    var pixels: String?
    var refresh: Int?
    var made: String?
    var gamut: Gamut?
    var hdr: String?
    var connection: String?
    var bitDepth: Int?
    var gamma: Double?
    /// A monitor (not the Mac's own screen): its card always shows every row, saying when one isn't reported.
    var isExternal = false
    /// The monitor's EDID was read, so no HDR listed in it means no HDR.
    var hdrKnown = false

    /// Bit depth and connection, as far as the monitor says.
    var signalText: String? {
        let parts = [bitDepth.map { "\($0)-bit" }, connection].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var sizeText: String? {
        guard let d = diagonalInches else { return nil }
        let rounded = d.rounded()
        return abs(d - rounded) < 0.35 ? "\(Int(rounded))-inch" : String(format: "%.1f-inch", d)
    }

    var summary: String {
        [sizeText, pixels, refresh.map { "\($0) Hz" }].compactMap { $0 }.joined(separator: " · ")
    }

    var coverageText: String? {
        guard let g = gamut else { return nil }
        let s = Int((g.coverage(of: .sRGB) * 100).rounded()), p = Int((g.coverage(of: .displayP3) * 100).rounded())
        return "\(s)% sRGB · \(p)% P3"
    }
}

enum Identity {
    /// Raw EDID blobs of every connected external display (Apple silicon keeps them on the port's transport state).
    static func edids() -> [EDID] {
        var result: [EDID] = []
        for cls in ["IOPortTransportStateDisplayPort", "IOPortTransportStateHDMI"] {
            var iterator: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(cls), &iterator) == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(iterator) }
            while case let service = IOIteratorNext(iterator), service != 0 {
                defer { IOObjectRelease(service) }
                if let data = IORegistryEntryCreateCFProperty(service, "EDID" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? Data, var edid = EDID(data) {
                    edid.transport = cls.hasSuffix("HDMI") ? "HDMI" : "DisplayPort"
                    result.append(edid)
                }
            }
        }
        return result
    }

    /// Details of an external display, matched to its EDID by vendor and product number.
    static func monitor(_ id: CGDirectDisplayID, fallbackName: String) -> ScreenDetails {
        let vendor = CGDisplayVendorNumber(id), product = CGDisplayModelNumber(id)
        let edid = edids().first { $0.vendorNumber == vendor && UInt32($0.productCode) == product }
        var d = ScreenDetails(model: edid?.name ?? fallbackName)
        d.isExternal = true
        if let edid {
            d.maker = Manufacturers.name(edid.manufacturerCode)
            if let w = edid.widthMM, let h = edid.heightMM { d.diagonalInches = (w * w + h * h).squareRoot() / 25.4 }
            if let p = edid.pixels { d.pixels = "\(p.width) × \(p.height)" }
            d.refresh = edid.maxRefresh
            if let year = edid.year {
                d.made = edid.week.map { "Week \($0), \(year)" } ?? "\(year)"
            }
            d.gamut = edid.gamut
            if !edid.hdrFormats.isEmpty {
                d.hdr = edid.hdrFormats.joined(separator: ", ") + (edid.hdrPeakNits.map { " · \($0) nits peak" } ?? "")
            }
            d.connection = edid.interface ?? edid.transport
            d.bitDepth = edid.bitDepth
            d.hdrKnown = true
            d.gamma = edid.gamma
        }
        let mm = CGDisplayScreenSize(id)
        if d.diagonalInches == nil, mm.width > 0 { d.diagonalInches = (mm.width * mm.width + mm.height * mm.height).squareRoot() / 25.4 }
        if d.pixels == nil, let native = nativePixels(id) { d.pixels = native }
        if d.refresh == nil, let r = maxRefresh(id) { d.refresh = r }
        return d
    }

    /// The built-in screen: macOS's own name for it, its size, resolution and colour space.
    static func builtIn(_ id: CGDirectDisplayID, name: String) -> ScreenDetails {
        var d = ScreenDetails(model: name)
        d.maker = "Apple"
        let mm = CGDisplayScreenSize(id)
        if mm.width > 0 { d.diagonalInches = (mm.width * mm.width + mm.height * mm.height).squareRoot() / 25.4 }
        d.pixels = nativePixels(id)
        d.refresh = maxRefresh(id)
        let screen = NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id }
        d.gamut = screen?.canRepresent(.p3) == true ? .displayP3 : .sRGB
        return d
    }

    private static func modes(_ id: CGDirectDisplayID) -> [CGDisplayMode] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        return (CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode]) ?? []
    }

    private static func nativePixels(_ id: CGDirectDisplayID) -> String? {
        guard let best = modes(id).max(by: { $0.pixelWidth * $0.pixelHeight < $1.pixelWidth * $1.pixelHeight }) else { return nil }
        return "\(best.pixelWidth) × \(best.pixelHeight)"
    }

    private static func maxRefresh(_ id: CGDirectDisplayID) -> Int? {
        let rate = modes(id).map(\.refreshRate).max() ?? 0
        return rate > 0 ? Int(rate.rounded()) : nil
    }

    /// The Mac's own name from its device tree, e.g. "MacBook Pro (16-inch, 2021)", and its chip.
    static func mac() -> (name: String, chip: String?) {
        func property(_ key: String) -> String? {
            let entry = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
            guard entry != 0 else { return nil }
            defer { IOObjectRelease(entry) }
            guard let data = IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? Data else { return nil }
            return String(decoding: data.prefix { $0 != 0 }, as: UTF8.self)
        }
        var chip = property("product-soc-name")
        if chip == nil {
            var size = 0
            sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
            var buffer = [CChar](repeating: 0, count: max(size, 1))
            sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0)
            chip = String(cString: buffer)
        }
        return (property("product-name") ?? "Mac", chip)
    }
}

/// Manufacturer IDs from the PNP registry that appear in monitor EDIDs (three letters → company).
enum Manufacturers {
    static let table: [String: String] = [
        "AAC": "AcerView", "ACI": "ASUS", "ACR": "Acer", "AOC": "AOC", "AUO": "AU Optronics", "AUS": "ASUS",
        "APP": "Apple", "BNQ": "BenQ", "BOE": "BOE", "CMN": "Innolux", "CMO": "Chi Mei", "CPQ": "Compaq",
        "CTX": "CTX", "DEL": "Dell", "EIZ": "EIZO", "ENC": "EIZO", "EPI": "Envision", "FUS": "Fujitsu",
        "GBT": "Gigabyte", "GGL": "Google", "GSM": "LG", "GTW": "Gateway", "HEC": "Hisense", "HIT": "Hitachi",
        "HPN": "HP", "HWP": "HP", "HSD": "HannStar", "HKC": "HKC", "IBM": "IBM", "INL": "InnoLux",
        "IVM": "iiyama", "JVC": "JVC", "LEN": "Lenovo", "LGD": "LG Display", "LPL": "LG Philips",
        "MAG": "MAG InnoVision", "MEI": "Panasonic", "MSI": "MSI", "NEC": "NEC", "PHL": "Philips",
        "PIO": "Pioneer", "PNR": "Planar", "SAM": "Samsung", "SDC": "Samsung Display", "SEC": "Samsung",
        "SGI": "SGI", "SHP": "Sharp", "SNY": "Sony", "SPT": "Sceptre", "TOS": "Toshiba", "TSB": "Toshiba",
        "VIZ": "Vizio", "VSC": "ViewSonic", "WAC": "Wacom", "XMI": "Xiaomi", "ELO": "Elo Touch",
        "FNI": "Funai", "ONK": "Onkyo", "YMH": "Yamaha", "RTK": "Realtek", "MAX": "Maxdata",
    ]

    static func name(_ code: String) -> String? { table[code.uppercased()] }
}

// MARK: - White balance

/// Turns a target colour temperature into per-channel gains for a screen with the given primaries,
/// relative to the screen's own white, so the screen's native white maps to gains of exactly 1.
enum WhiteBalance {
    /// Planckian locus (Kang et al., 2002), valid 1,667–25,000 K.
    static func chroma(kelvin t: Double) -> Chroma {
        let t = min(max(t, 1667), 25000)
        let x: Double = t <= 4000
            ? -0.2661239e9 / (t * t * t) - 0.2343589e6 / (t * t) + 0.8776956e3 / t + 0.179910
            : -3.0258469e9 / (t * t * t) + 2.1070379e6 / (t * t) + 0.2226347e3 / t + 0.240390
        let y: Double
        if t <= 2222 { y = -1.1063814 * x * x * x - 1.34811020 * x * x + 2.18555832 * x - 0.20219683 }
        else if t <= 4000 { y = -0.9549476 * x * x * x - 1.37418593 * x * x + 2.09137015 * x - 0.16748867 }
        else { y = 3.0817580 * x * x * x - 5.87338670 * x * x + 3.75112997 * x - 0.37001483 }
        return Chroma(x: x, y: y)
    }

    /// Linear-light RGB that produces `target` on a screen with `gamut`.
    private static func rgb(for target: Chroma, in gamut: Gamut) -> (Double, Double, Double)? {
        func xyz(_ c: Chroma) -> (Double, Double, Double) { (c.x / c.y, 1, (1 - c.x - c.y) / c.y) }
        let r = xyz(gamut.red), g = xyz(gamut.green), b = xyz(gamut.blue), w = xyz(gamut.white)
        // Solve for primary scales so that R + G + B = white.
        guard let s = solve([[r.0, g.0, b.0], [r.1, g.1, b.1], [r.2, g.2, b.2]], [w.0, w.1, w.2]) else { return nil }
        let m = [[r.0 * s[0], g.0 * s[1], b.0 * s[2]], [r.1 * s[0], g.1 * s[1], b.1 * s[2]], [r.2 * s[0], g.2 * s[1], b.2 * s[2]]]
        let t = xyz(target)
        guard let out = solve(m, [t.0, t.1, t.2]) else { return nil }
        return (out[0], out[1], out[2])
    }

    /// Gains (each ≤ 1, applied in linear light) that move the screen's white from `native` K to `kelvin` K.
    static func gains(kelvin: Double, native: Double, gamut: Gamut?) -> (r: Double, g: Double, b: Double) {
        let g = gamut ?? .sRGB
        guard abs(kelvin - native) > 1,
              let target = rgb(for: chroma(kelvin: kelvin), in: g),
              let base = rgb(for: chroma(kelvin: native), in: g),
              base.0 > 0, base.1 > 0, base.2 > 0 else { return (1, 1, 1) }
        var r = max(target.0 / base.0, 0), gg = max(target.1 / base.1, 0), b = max(target.2 / base.2, 0)
        let top = max(r, gg, b)
        guard top > 0 else { return (1, 1, 1) }
        r /= top; gg /= top; b /= top
        return (r, gg, b)
    }

    private static func solve(_ a: [[Double]], _ v: [Double]) -> [Double]? {
        let det = a[0][0] * (a[1][1] * a[2][2] - a[1][2] * a[2][1])
            - a[0][1] * (a[1][0] * a[2][2] - a[1][2] * a[2][0])
            + a[0][2] * (a[1][0] * a[2][1] - a[1][1] * a[2][0])
        guard abs(det) > 1e-12 else { return nil }
        func replaced(_ col: Int) -> [[Double]] { a.enumerated().map { i, row in row.enumerated().map { j, x in j == col ? v[i] : x } } }
        func d(_ m: [[Double]]) -> Double {
            m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1]) - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
                + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0])
        }
        return [d(replaced(0)) / det, d(replaced(1)) / det, d(replaced(2)) / det]
    }
}
