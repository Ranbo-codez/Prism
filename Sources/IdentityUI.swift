import SwiftUI

// MARK: - Gamut diagram

/// The CIE 1931 chromaticity diagram with a screen's colour triangle drawn over a reference triangle.
struct GamutDiagram: View {
    let gamut: Gamut?
    var reference: Gamut = .displayP3

    /// Spectral locus, 380–700 nm (CIE 1931 2° observer), as the outline of all visible colours.
    static let locus: [Chroma] = [
        (0.1741, 0.0050), (0.1714, 0.0051), (0.1644, 0.0109), (0.1440, 0.0297), (0.1241, 0.0578),
        (0.1096, 0.0868), (0.0913, 0.1327), (0.0687, 0.2007), (0.0454, 0.2950), (0.0235, 0.4127),
        (0.0082, 0.5384), (0.0039, 0.6548), (0.0139, 0.7502), (0.0389, 0.8120), (0.0743, 0.8338),
        (0.1142, 0.8262), (0.1547, 0.8059), (0.2296, 0.7543), (0.3016, 0.6923), (0.3731, 0.6245),
        (0.4441, 0.5547), (0.5125, 0.4866), (0.5752, 0.4242), (0.6270, 0.3725), (0.6658, 0.3340),
        (0.6915, 0.3083), (0.7190, 0.2809), (0.7347, 0.2653),
    ].map { Chroma(x: $0.0, y: $0.1) }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let map = { (c: Chroma) -> CGPoint in
                CGPoint(x: 4 + c.x / 0.75 * (size.width - 8), y: size.height - 4 - c.y / 0.85 * (size.height - 8))
            }
            let horseshoe = Path { p in
                p.addLines(Self.locus.map(map))
                p.closeSubpath()
            }
            let white = map(Gamut.sRGB.white)
            ZStack {
                // All visible colours, faintly.
                horseshoe.fill(AngularGradient(
                    gradient: Gradient(stops: [
                        .init(color: Color(red: 1, green: 0.25, blue: 0.2), location: 0),
                        .init(color: Color(red: 0.95, green: 0.2, blue: 0.75), location: 0.17),
                        .init(color: Color(red: 0.3, green: 0.3, blue: 1), location: 0.33),
                        .init(color: Color(red: 0.1, green: 0.75, blue: 1), location: 0.48),
                        .init(color: Color(red: 0.15, green: 0.95, blue: 0.35), location: 0.70),
                        .init(color: Color(red: 0.85, green: 0.95, blue: 0.2), location: 0.82),
                        .init(color: Color(red: 1, green: 0.7, blue: 0.15), location: 0.91),
                        .init(color: Color(red: 1, green: 0.25, blue: 0.2), location: 1),
                    ]),
                    center: UnitPoint(x: white.x / size.width, y: white.y / size.height)))
                    .opacity(0.55)
                horseshoe.fill(RadialGradient(colors: [.white.opacity(0.55), .white.opacity(0)],
                                              center: UnitPoint(x: white.x / size.width, y: white.y / size.height),
                                              startRadius: 0, endRadius: size.width * 0.32))
                horseshoe.stroke(Color.primary.opacity(0.25), lineWidth: 0.75)

                triangle(reference, map)
                    .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 1.2, dash: [3, 2.5]))
                if let gamut {
                    triangle(gamut, map).fill(Color.white.opacity(0.10))
                    triangle(gamut, map).stroke(Color.white, lineWidth: 1.8)
                        .shadow(color: .black.opacity(0.5), radius: 1.5)
                }
            }
        }
    }

    private func triangle(_ g: Gamut, _ map: (Chroma) -> CGPoint) -> Path {
        Path { p in
            p.addLines(g.triangle.map(map))
            p.closeSubpath()
        }
    }
}

// MARK: - Cards

/// One label/value line in a spec list.
struct SpecLine: View {
    let label: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}

/// "Know your screen": what the monitor says about itself, with its colour triangle against the Mac's.
struct ScreenCard: View {
    let details: ScreenDetails
    var reference: Gamut = .displayP3
    var referenceName = "Your Mac (P3)"

    private var kelvin: String? {
        guard let k = details.gamut?.whiteKelvin else { return nil }
        return Self.kelvinText(k)
    }

    static func kelvinText(_ k: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        // EDID white points are nominal, so don't claim more precision than 50 K.
        return (f.string(from: NSNumber(value: Int((k / 50).rounded() * 50))) ?? "\(Int(k))") + " K"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text([details.maker, details.model].compactMap { $0 }.joined(separator: " "))
                    .font(.system(size: 15, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                if !details.summary.isEmpty {
                    Text(details.summary).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    GamutDiagram(gamut: details.gamut, reference: reference)
                        .frame(width: 112, height: 118)
                    HStack(spacing: 4) {
                        Capsule().fill(Color.white).frame(width: 10, height: 2)
                        Text("This screen").font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 4) {
                        Capsule().stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 1, dash: [2, 1.5]))
                            .frame(width: 10, height: 2)
                        Text(referenceName).font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                }
                VStack(alignment: .leading, spacing: 7) {
                    if let c = details.coverageText { SpecLine(label: "Colour gamut", value: c) }
                    if let k = kelvin { SpecLine(label: "White point", value: k) }
                    if let hdr = details.hdr { SpecLine(label: "HDR", value: hdr) }
                    if let made = details.made { SpecLine(label: "Manufactured", value: made) }
                    if let depth = details.bitDepth {
                        SpecLine(label: "Signal", value: "\(depth)-bit" + (details.connection.map { " · \($0)" } ?? ""))
                    }
                    if details.gamut == nil {
                        Text("This monitor doesn't report its colours.").font(.system(size: 11)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.primary.opacity(0.07)))
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }
}

/// "Match to Your Mac": brightness that follows the built-in screen, and a white-balance slider.
struct MatchSection: View {
    @ObservedObject var model: Model
    let id: CGDirectDisplayID

    private let coolest = 7500.0, warmest = 3500.0

    var body: some View {
        let native = model.nativeWarmth[id] ?? 6500
        let kelvin = model.warmth[id] ?? native
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "Match to Your Mac")
            if model.builtIn != nil {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Follow built-in brightness").font(.system(size: 13))
                    Text("Moves with your Mac's screen, keeping today's difference")
                        .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                PanelSwitch(isOn: model.following.contains(id)) { model.setFollow(id, $0) }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            }

            HStack {
                Text("Warmth").font(.system(size: 13))
                Spacer()
                Text(model.warmth[id] == nil ? "Native · \(ScreenCard.kelvinText(native))" : ScreenCard.kelvinText(kelvin))
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16).padding(.top, 4)
            PanelSlider(value: (coolest - kelvin) / (coolest - warmest),
                        onChange: { v in
                            var k = coolest - v * (coolest - warmest)
                            if abs(k - native) < 60 { k = native }   // a gentle detent at the screen's own white
                            model.setDisplayWarmth(id, abs(k - native) < 1 ? nil : k)
                        },
                        tint: .orange, leading: "thermometer.snowflake", trailing: "thermometer.sun.fill")
                .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 4)
            Text("Line the whites up by eye. Prism shifts this monitor's white using its own red, green and blue.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.bottom, 4)
            if model.warmth[id] != nil {
                CheckRow(title: "Reset to the monitor's own white", checked: false) { model.setDisplayWarmth(id, nil) }
            }
        }
    }
}

/// The Mac itself: its name and chip from the device tree, and its built-in screen.
struct MacCard: View {
    @ObservedObject var model: Model

    var body: some View {
        let screen = model.builtIn.flatMap { model.screenDetails[$0.id] }
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9).fill(LinearGradient(colors: [Color(red: 0.36, green: 0.42, blue: 1), Color(red: 0.62, green: 0.35, blue: 0.95)],
                                                                    startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "laptopcomputer").font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.macName).font(.system(size: 13, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                let parts = [model.macChip, screen?.pixels, screen?.refresh.map { "\($0) Hz" },
                             screen?.gamut == .displayP3 ? "P3" : nil].compactMap { $0 }
                Text(parts.joined(separator: " · ")).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.primary.opacity(0.07)))
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }
}
