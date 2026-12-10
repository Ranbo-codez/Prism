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
    /// For "Not supported" / "Not reported": lighter, so real values stand out.
    var dim = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 12, weight: dim ? .regular : .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(dim ? Color.secondary : Color.primary)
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
                    // A monitor's card always has the same rows, so it looks the same whatever the monitor reports.
                    if let hdr = details.hdr { SpecLine(label: "HDR", value: hdr) }
                    else if details.isExternal { SpecLine(label: "HDR", value: details.hdrKnown ? "Not supported" : "Not reported", dim: true) }
                    if let made = details.made { SpecLine(label: "Manufactured", value: made) }
                    else if details.isExternal { SpecLine(label: "Manufactured", value: "Not reported", dim: true) }
                    if let signal = details.signalText { SpecLine(label: "Signal", value: signal) }
                    else if details.isExternal { SpecLine(label: "Signal", value: "Not reported", dim: true) }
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

/// A labelled slider for a value in `range`, with a gentle detent at `neutral`.
struct AdjustRow: View {
    let title: String
    let valueText: String
    let value: Double
    let range: ClosedRange<Double>
    var neutral: Double? = nil
    var tint: Color = .accentColor
    var leading = "minus"
    var trailing = "plus"
    let onChange: (Double) -> Void

    var body: some View {
        let span = range.upperBound - range.lowerBound
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.system(size: 13))
                Spacer()
                Text(valueText).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            }
            PanelSlider(value: (value - range.lowerBound) / span,
                        onChange: { v in
                            var x = range.lowerBound + v * span
                            if let n = neutral, abs(x - n) < span * 0.025 { x = n }
                            onChange(x)
                        },
                        tint: tint, leading: leading, trailing: trailing)
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
    }
}

/// "Match to Your Mac": brightness that follows the built-in screen, and a white-balance slider.
struct MatchSection: View {
    @ObservedObject var model: Model
    let id: CGDirectDisplayID

    private let coolest = 7500.0, warmest = 3500.0

    var body: some View {
        let native = model.nativeWarmth[id] ?? 6500
        let picture = model.picture(id)
        let kelvin = picture.kelvin ?? native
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
            AdjustRow(title: "Warmth",
                      valueText: picture.kelvin == nil ? "Native · \(ScreenCard.kelvinText(native))" : ScreenCard.kelvinText(kelvin),
                      value: coolest + warmest - kelvin, range: warmest...coolest, neutral: coolest + warmest - native,
                      tint: .orange, leading: "thermometer.snowflake", trailing: "thermometer.sun.fill") { v in
                let k = coolest + warmest - v
                model.adjust(id) { $0.kelvin = abs(k - native) < 1 ? nil : k }
            }
            Text("Line the whites up by eye. Prism shifts this monitor's white using its own red, green and blue.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.bottom, 4)
            if picture.kelvin != nil {
                CheckRow(title: "Reset to the monitor's own white", checked: false) { model.adjust(id) { $0.kelvin = nil } }
            }
        }
    }
}

/// Saturation, contrast, midtones, tint and channel levels for an external display.
struct PictureSection: View {
    @ObservedObject var model: Model
    let id: CGDirectDisplayID
    /// Shows the red, green and blue levels open (README art).
    var levelsOpen = false
    @StateObject private var levels = HoverState()

    var body: some View {
        let p = model.picture(id)
        var withoutWarmth = p
        withoutWarmth.kelvin = nil
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                SectionTitle(text: "Picture")
                Spacer()
                if !withoutWarmth.isNeutral {
                    Button("Reset") { model.setPicture(id, PictureSettings(kelvin: p.kelvin)) }
                        .buttonStyle(PillButtonStyle()).padding(.trailing, 14).padding(.top, 4)
                }
            }
            if model.canSaturate.contains(id) {
                AdjustRow(title: "Saturation", valueText: p.saturation == 1 ? "Natural" : "\(Int((p.saturation * 100).rounded()))%",
                          value: p.saturation, range: 0.6...1.4, neutral: 1, tint: .pink,
                          leading: "drop", trailing: "drop.fill") { v in model.adjust(id) { $0.saturation = v } }
            }
            AdjustRow(title: "Contrast", valueText: p.contrast == 1 ? "Normal" : "\(Int((p.contrast * 100).rounded()))%",
                      value: p.contrast, range: 0.75...1.25, neutral: 1,
                      leading: "circle", trailing: "circle.lefthalf.filled") { v in model.adjust(id) { $0.contrast = v } }
            AdjustRow(title: "Midtones", valueText: p.midtones == 1 ? "Normal" : signed((p.midtones - 1) * 100),
                      value: p.midtones, range: 0.7...1.3, neutral: 1,
                      leading: "circle.bottomhalf.filled", trailing: "circle.tophalf.filled") { v in model.adjust(id) { $0.midtones = v } }
            AdjustRow(title: "Tint", valueText: p.tint == 0 ? "Neutral" : (p.tint < 0 ? "Green \(Int((-p.tint * 100).rounded()))" : "Magenta \(Int((p.tint * 100).rounded()))"),
                      value: p.tint, range: -1...1, neutral: 0, tint: .purple,
                      leading: "leaf", trailing: "heart") { v in model.adjust(id) { $0.tint = v } }
            let open = levels.on || levelsOpen
            HoverRow(action: { levels.on.toggle() }) {
                HStack {
                    Text("Red, Green and Blue Levels").font(.system(size: 13))
                    Spacer()
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                }
            }
            if open {
                AdjustRow(title: "Red", valueText: "\(Int((p.red * 100).rounded()))%", value: p.red, range: 0.5...1, neutral: 1,
                          tint: .red, leading: "circle", trailing: "circle.fill") { v in model.adjust(id) { $0.red = v } }
                AdjustRow(title: "Green", valueText: "\(Int((p.green * 100).rounded()))%", value: p.green, range: 0.5...1, neutral: 1,
                          tint: .green, leading: "circle", trailing: "circle.fill") { v in model.adjust(id) { $0.green = v } }
                AdjustRow(title: "Blue", valueText: "\(Int((p.blue * 100).rounded()))%", value: p.blue, range: 0.5...1, neutral: 1,
                          tint: .blue, leading: "circle", trailing: "circle.fill") { v in model.adjust(id) { $0.blue = v } }
            }
            Text(model.canSaturate.contains(id)
                 ? "Reds too strong? Lower Saturation, or open the levels and bring Red down a little. Saturation uses a colour profile Prism makes from this monitor's own primaries; the rest adjust its picture directly. All of it is undone if Prism quits and comes back when it opens."
                 : "Reds too strong? Open the levels and bring Red down a little. These adjust the monitor's picture directly; they're undone if Prism quits and come back when it opens.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 4)
        }
    }

    private func signed(_ v: Double) -> String {
        let n = Int(v.rounded())
        return n > 0 ? "Brighter +\(n)" : "Darker \(n)"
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
