import SwiftUI

// MARK: - Building blocks

/// Hover state kept in an ObservableObject: @State is a compiler macro in this SDK and the
/// Command Line Tools don't ship the SwiftUI macro plugin.
final class HoverState: ObservableObject { @Published var on = false }


/// The panel's slider. Today's look is the macOS 26 Control Center slider (thin track, blue fill, white capsule
/// knob); the other looks draw their own era's track and knob.
struct PanelSlider: View {
    var value: Double
    var onChange: (Double) -> Void
    var tint: Color = .accentColor
    var leading = "sun.min.fill"
    var trailing = "sun.max.fill"
    @Environment(\.theme) private var theme

    private var knob: CGSize {
        switch theme.style {
        case .macintosh: return CGSize(width: 9, height: 14)
        case .platinum: return CGSize(width: 11, height: 16)
        case .aqua: return CGSize(width: 17, height: 17)
        case .leopard: return CGSize(width: 16, height: 16)
        case .yosemite: return CGSize(width: 19, height: 19)
        case .bigSur: return CGSize(width: 22, height: 22)
        default: return CGSize(width: 38, height: 24)
        }
    }

    var body: some View {
        if theme.style == .bigSur { bigSur } else { standard }
    }

    private func drag(travel: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0).onChanged { g in
            onChange(min(max((g.location.x - knob.width / 2) / travel, 0), 1))
        }
    }

    private var standard: some View {
        HStack(spacing: 10) {
            Image(systemName: leading).tfont(12).foregroundStyle(.secondary).frame(width: 16)
            GeometryReader { geo in
                let travel = max(geo.size.width - knob.width, 1)
                let x = knob.width / 2 + travel * min(max(value, 0), 1)
                ZStack(alignment: .leading) {
                    track(fillTo: x)
                    knobView.offset(x: x - knob.width / 2)
                }
                .frame(height: 24)
                .contentShape(Rectangle())
                .gesture(drag(travel: travel))
            }
            .frame(height: 24)
            Image(systemName: trailing).tfont(15).foregroundStyle(.secondary).frame(width: 18)
        }
    }

    @ViewBuilder private func track(fillTo x: CGFloat) -> some View {
        switch theme.style {
        case .macintosh:
            // A framed scale filled with the black-and-white Mac's grey up to the knob.
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.white)
                Dither().frame(width: max(x - 1, 0)).padding(.vertical, 1).padding(.leading, 1)
                Rectangle().strokeBorder(Color.black, lineWidth: 1)
            }
            .frame(height: 8)
        case .platinum:
            // A groove pressed into the platinum.
            ZStack {
                Rectangle().fill(Color(hex: 0xBBBBBB))
                Bevel(raised: false, light: .white, dark: Color(hex: 0x666666))
            }
            .frame(height: 6)
        case .aqua:
            Capsule().fill(LinearGradient(colors: [Color(hex: 0x9C9C9C), Color(hex: 0xD6D6D6), Color(hex: 0xF2F2F2)],
                                          startPoint: .top, endPoint: .bottom))
                .overlay(Capsule().stroke(Color(hex: 0x7C7C7C), lineWidth: 1))
                .frame(height: 6)
        case .leopard:
            Capsule().fill(LinearGradient(colors: [Color(hex: 0xA6A6A6), Color(hex: 0xD8D8D8)], startPoint: .top, endPoint: .bottom))
                .overlay(Capsule().stroke(Color(hex: 0x8A8A8A), lineWidth: 0.5))
                .frame(height: 5)
        case .yosemite:
            Capsule().fill(theme.dark ? Color.white.opacity(0.25) : Color(white: 0.78)).frame(height: 3)
        default:
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.16)).frame(height: 6)
                Capsule().fill(tint).frame(width: x, height: 6)
            }
        }
    }

    @ViewBuilder private var knobView: some View {
        let size = knob
        switch theme.style {
        case .macintosh:
            Rectangle().fill(Color.white).overlay(Rectangle().strokeBorder(Color.black, lineWidth: 1))
                .frame(width: size.width, height: size.height)
        case .platinum:
            ZStack {
                PlatinumThumb().fill(Palette.platinum)
                PlatinumThumb().stroke(Color.white, lineWidth: 1).padding(1.5)
                PlatinumThumb().stroke(Color.black, lineWidth: 1)
            }
            .frame(width: size.width, height: size.height)
        case .aqua:
            Gel(shape: Circle(), tint: .blue).frame(width: size.width, height: size.height)
                .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
        case .leopard:
            Circle().fill(LinearGradient(colors: [Color.white, Color(hex: 0xDADADA)], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().stroke(Color(hex: 0x8A8A8A), lineWidth: 1))
                .frame(width: size.width, height: size.height)
                .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
        case .yosemite:
            Circle().fill(theme.dark ? Color(white: 0.8) : .white)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.18), lineWidth: 0.5))
                .frame(width: size.width, height: size.height)
                .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
        default:
            Capsule().fill(Color.white).frame(width: size.width, height: size.height)
                .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
        }
    }

    /// Big Sur's Control Center slider: a tall track with the symbol inside it, filled white up to a round knob.
    private var bigSur: some View {
        GeometryReader { geo in
            let h: CGFloat = 22
            let travel = max(geo.size.width - h, 1)
            let x = h / 2 + travel * min(max(value, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(theme.dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08))
                Capsule().fill(Color.white).frame(width: x + h / 2)
                Image(systemName: leading).tfont(11, .semibold).foregroundStyle(Color(white: 0.45)).frame(width: h)
                Circle().fill(Color.white).frame(width: h, height: h)
                    .shadow(color: .black.opacity(0.3), radius: 1.5, y: 0.5)
                    .offset(x: x - h / 2)
            }
            .frame(height: h)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                onChange(min(max((g.location.x - h / 2) / travel, 0), 1))
            })
        }
        .frame(height: 24)
    }
}

/// Mac OS 8–9's slider thumb: a block with a point at the bottom.
struct PlatinumThumb: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - r.width / 2)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY - r.width / 2)); p.closeSubpath()
        }
    }
}

/// White text on a highlighted menu row.
private struct HighlightInk: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on { content.foregroundStyle(Color.white, Color.white.opacity(0.85)) } else { content }
    }
}

/// A full-width row with a hover highlight, used for headers and list items. Older looks highlight it the way
/// their menus did: the whole width in the selection colour, with white text.
struct HoverRow<Content: View>: View {
    var action: () -> Void
    @ViewBuilder var content: () -> Content
    @StateObject private var hover = HoverState()
    @Environment(\.theme) private var theme

    var body: some View {
        let menu = theme.menuSelection
        let outer: CGFloat = menu ? 0 : (theme.style == .bigSur ? 5 : 6)
        Button(action: action) {
            content()
                .padding(.horizontal, 16 - outer)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(HighlightInk(on: hover.on && (menu || theme.style == .bigSur)))
                .background { if hover.on { HoverHighlight(theme: theme).padding(.horizontal, theme.isClassic ? 1 : 0) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.on = $0 }
        .padding(.horizontal, outer)
    }
}

struct HeaderRow: View {
    let title: String
    var subtitle: String?
    var chevron = true
    var trailing: String? = nil
    var action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        HoverRow(action: action) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).tfont(13, .bold).lineLimit(1)
                    if let subtitle {
                        Text(subtitle).tfont(11).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if let trailing {
                    Text(trailing).tfont(11, .medium, mono: true).foregroundStyle(.secondary)
                }
                if chevron {
                    if [.macintosh, .platinum, .aqua, .leopard].contains(theme.style) {
                        // The submenu triangle of the time.
                        Image(systemName: "arrowtriangle.right.fill").font(.system(size: 8)).foregroundStyle(.primary)
                    } else {
                        Image(systemName: "chevron.right").tfont(12, .semibold).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

enum ToggleStyleKind { case accent, white }

/// The round buttons under the sliders (Dark Mode, Night Shift, True Tone, …).
struct RoundToggle: View {
    let title: String
    let symbol: String
    let isOn: Bool
    var style: ToggleStyleKind = .accent
    var status: String?
    var enabled = true
    var busy = false
    let action: () -> Void
    @StateObject private var hover = HoverState()
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    ToggleFace(theme: theme, isOn: isOn, white: style == .white, hovered: hover.on)
                    if busy {
                        Spinner(size: 16)
                    } else {
                        Image(systemName: symbol).tfont(16, .medium)
                            .foregroundStyle(ToggleFace.iconColor(theme, isOn: isOn, white: style == .white))
                    }
                }
                VStack(spacing: 0) {
                    Text(title).tfont(11.5, .semibold).lineLimit(1).minimumScaleFactor(0.75)
                    Text(status ?? (isOn ? "On" : "Off")).tfont(11).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .disabled(!enabled || busy)
        .onHover { hover.on = $0 }
    }
}

/// An on/off control drawn in SwiftUI (matches the panel, and renders in snapshots): a switch in today's look,
/// a check box in the looks from before switches.
struct PanelSwitch: View {
    let isOn: Bool
    let action: (Bool) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button { action(!isOn) } label: {
            if theme.usesCheckboxes {
                Checkbox(theme: theme, isOn: isOn).frame(width: 20, height: 20).contentShape(Rectangle())
            } else {
                ZStack(alignment: isOn ? .trailing : .leading) {
                    Capsule().fill(isOn ? Color.accentColor : Color.primary.opacity(0.2))
                    Circle().fill(Color.white)
                        .shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5)
                        .padding(2)
                }
                .frame(width: 36, height: 21)
                .animation(.easeOut(duration: 0.15), value: isOn)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

/// A small button in the panel's style (a capsule today; the era's push button otherwise).
struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { PillButtonBody(configuration: configuration) }
}

private struct PillButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.theme) private var theme
    var body: some View {
        let pressed = configuration.isPressed
        configuration.label
            .tfont(11.5, .semibold)
            .foregroundStyle(theme.style == .glass ? Color.primary : ButtonFace.ink(theme, prominent: false, pressed: pressed))
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background {
                if theme.style == .glass { Capsule().fill(Color.primary.opacity(pressed ? 0.22 : 0.13)) }
                else { ButtonFace(theme: theme, pressed: pressed) }
            }
    }
}

/// A small activity indicator drawn in SwiftUI.
struct Spinner: View {
    var size: CGFloat = 14
    @StateObject private var clock = SpinnerClock()
    var body: some View {
        Circle()
            .trim(from: 0.12, to: 0.88)
            .stroke(Color.primary.opacity(0.7), style: StrokeStyle(lineWidth: size / 7, lineCap: .round))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(clock.angle))
    }
}

final class SpinnerClock: ObservableObject {
    @Published var angle = 0.0
    private var timer: Timer?
    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.angle += 12 }
    }
    deinit { timer?.invalidate() }
}

/// A line between groups, drawn as the era's menu separator.
struct PanelDivider: View {
    @Environment(\.theme) private var theme
    var body: some View {
        switch theme.style {
        case .macintosh:
            Dither().frame(height: 1).padding(.horizontal, 1).padding(.vertical, 6)
        case .platinum:
            VStack(spacing: 0) {
                Rectangle().fill(Palette.platinumEngrave).frame(height: 1)
                Rectangle().fill(Color.white).frame(height: 1)
            }
            .padding(.horizontal, 2).padding(.vertical, 5)
        case .aqua, .leopard:
            Rectangle().fill(Color(hex: 0xDADADA)).frame(height: 1).padding(.vertical, 6)
        case .yosemite:
            Rectangle().fill(Color.primary.opacity(0.1)).frame(height: 1).padding(.vertical, 6)
        default:
            Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1).padding(.horizontal, 16).padding(.vertical, 6)
        }
    }
}

struct SectionTitle: View {
    let text: String
    @Environment(\.theme) private var theme
    var body: some View {
        Text(text).tfont(11, .semibold).foregroundStyle(theme.isClassic ? theme.ink : .secondary)
            .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 2)
    }
}

struct CheckRow: View {
    let title: String
    var subtitle: String?
    let checked: Bool
    var busy = false
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        HoverRow(action: action) {
            HStack(spacing: 8) {
                Group {
                    if busy { Spinner(size: 10) }
                    else if [.macintosh, .platinum, .aqua, .leopard].contains(theme.style) {
                        Text("✓").tfont(13).opacity(checked ? 1 : 0)        // the menu check of the time, in its font
                    } else {
                        Image(systemName: "checkmark").tfont(11, .bold).opacity(checked ? 1 : 0)
                    }
                }
                .frame(width: 14)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).tfont(13).lineLimit(1)
                    if let subtitle { Text(subtitle).tfont(11).foregroundStyle(.secondary).lineLimit(2) }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct DetailHeader: View {
    let title: String
    let back: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 6) {
            Button(action: back) {
                if theme.style == .glass || theme.style == .bigSur {
                    Image(systemName: "chevron.left").tfont(12, .bold)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.primary.opacity(0.1)))
                } else {
                    Image(systemName: "arrowtriangle.left.fill").font(.system(size: 8))
                        .foregroundStyle(ButtonFace.ink(theme, prominent: false, pressed: false))
                        .frame(width: 28, height: 20)
                        .background(ButtonFace(theme: theme))
                        .padding(.trailing, 2)
                }
            }
            .buttonStyle(.plain)
            Text(title).tfont(13, .bold).lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 4)
    }
}

/// A fixed-height scrolling list so long lists don't make the panel taller than the screen.
struct BoundedList<Content: View>: View {
    let rows: Int
    var rowHeight: CGFloat = 30
    var maxHeight: CGFloat = 300
    var scrolls = true
    @ViewBuilder var content: () -> Content
    var body: some View {
        let h = min(CGFloat(rows) * rowHeight, maxHeight)
        if scrolls && CGFloat(rows) * rowHeight > maxHeight {
            ScrollView { VStack(alignment: .leading, spacing: 0) { content() } }.frame(height: h)
        } else {
            VStack(alignment: .leading, spacing: 0) { content() }
        }
    }
}

// MARK: - Root

final class HeightBox: ObservableObject { @Published var natural: CGFloat = 0 }

/// Gives the panel its look: the theme for every control, the era's surface behind the content, and for the
/// eras before Dark Mode, light colours (and black and white for the first Mac).
struct ThemeRoot: ViewModifier {
    let theme: Theme
    func body(content: Content) -> some View {
        let styled = content
            .environment(\.theme, theme)
            .background(PanelBackdrop(theme: theme))
        if theme.style.forcesLight {
            styled.foregroundStyle(theme.ink, theme.secondaryInk)
                .environment(\.colorScheme, .light)
                .grayscale(theme.style == .macintosh ? 1 : 0)
        } else {
            styled
        }
    }
}

struct RootView: View {
    @ObservedObject var model: Model
    @StateObject private var box = HeightBox()
    @Environment(\.colorScheme) private var systemScheme

    private var theme: Theme {
        let style = model.settings.panelStyle.resolved
        return Theme(style: style, dark: !style.forcesLight && systemScheme == .dark)
    }

    private var page: some View {
        Group {
            switch model.page {
            case .main: MainPage(model: model)
            case .builtIn: BuiltInPage(model: model)
            case .external(let id): ExternalPage(model: model, id: id)
            case .iPad: IPadPage(model: model)
            case .options: OptionsPage(model: model)
            case .advanced: AdvancedPage(model: model)
            case .updates: UpdatesPage(model: model)
            case .panelLook: PanelLookPage(model: model)
            case .barLook: BarLookPage(model: model)
            }
        }
        .padding(.vertical, 10)
        .frame(width: 320, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The panel's one height: the home page's, or the current page's until home has been measured.
    private var panelHeight: CGFloat? {
        let base = model.homeHeight > 0 ? model.homeHeight : box.natural
        guard base > 0 else { return nil }
        return min(max(base, 320), model.maxPanelHeight)
    }

    var body: some View {
        // Sizes come from onGeometryChange: with this toolchain onPreferenceChange only ever reports 0×0,
        // which left the panel stuck at its first size and cut off long pages.
        Group {
            if model.staticLayout {
                page   // ImageRenderer (README art, snapshots) can't draw a ScrollView
            } else {
                // Always a scroll view, as tall as the home page (never taller than the screen): every page keeps
                // that size and scrolls, and a page that grows (say, opening the colour levels) doesn't change layout.
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(spacing: 0) {
                            Color.clear.frame(height: 0).id("top")
                            page.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
                                if abs(box.natural - h) > 0.5 { box.natural = h }
                                if model.page == .main, abs(model.homeHeight - h) > 0.5 { model.homeHeight = h }
                            }
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(width: 320, height: panelHeight)
                    .onChange(of: model.page) { proxy.scrollTo("top", anchor: .top) }
                }
            }
        }
        .modifier(ThemeRoot(theme: theme))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { model.onSizeChange?($0) }
    }
}

// MARK: - Main page

struct MainPage: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.showUpdateCard { UpdateCard(model: model) }
            if let b = model.builtIn {
                HeaderRow(title: b.name, subtitle: model.activePreset?.name, trailing: percent(model.builtInBrightness)) { model.page = .builtIn }
                PanelSlider(value: model.builtInBrightness) { model.setBuiltInBrightness($0) }
                    .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 10)
            }
            ForEach(model.externals) { d in
                HeaderRow(title: d.name, subtitle: externalSubtitle(d), trailing: percent(model.externalBrightness[d.id] ?? 1)) { model.page = .external(d.id) }
                PanelSlider(value: model.externalBrightness[d.id] ?? 1) { model.setExternalBrightness(d.id, $0) }
                    .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 10)
                    .disabled(model.externalMethod[d.id] == .probing)
            }

            if model.settings.showAppearance {
            HStack(spacing: 0) {
                RoundToggle(title: "Dark Mode", symbol: "circle.righthalf.filled", isOn: model.darkMode, style: .white) {
                    model.toggleDarkMode()
                }
                RoundToggle(title: "Night Shift", symbol: "moon.stars.fill", isOn: model.nightShift,
                            enabled: model.nightShiftSupported) { model.toggleNightShift() }
                RoundToggle(title: "True Tone", symbol: "sun.max.fill", isOn: model.trueTone && model.trueToneAvailable,
                            status: model.trueToneAvailable ? nil : "Unavailable",
                            enabled: model.trueToneAvailable) { model.toggleTrueTone() }
            }
            .padding(.horizontal, 10).padding(.top, 2)

            if model.nightShift {
                PanelSlider(value: model.nightShiftWarmth, onChange: { model.setWarmth($0) }, tint: .orange,
                            leading: "thermometer.snowflake", trailing: "thermometer.sun.fill")
                    .padding(.horizontal, 16).padding(.top, 10)
            }
            }

            PanelDivider().padding(.top, 6)
            if model.settings.showIPad {
                IPadSection(model: model)
                PanelDivider()
            }
            if model.settings.showLidClosed {
                ClamshellSection(model: model)
                PanelDivider()
            }

            HStack(spacing: 0) {
                HoverRow(action: { model.openDisplaySettings() }) {
                    Text("Display Settings…").tfont(13)
                }
                Button { model.page = .options } label: {
                    Image(systemName: "gearshape").tfont(13).foregroundStyle(.secondary)
                        .frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Prism options")
                .padding(.trailing, 12)
            }
        }
    }

    private func percent(_ v: Double) -> String? {
        model.settings.showPercentages ? "\(Int((v * 100).rounded()))%" : nil
    }

    private func externalSubtitle(_ d: DisplayInfo) -> String? {
        switch model.externalMethod[d.id] {
        case .ddc: return nil
        case .software: return "Software dimming"
        case .probing, .none: return "Checking brightness control…"
        }
    }
}

struct IPadSection: View {
    @ObservedObject var model: Model

    var body: some View {
        if let pad = model.selectedIPad {
            let mode = model.iPadMode
            VStack(alignment: .leading, spacing: 0) {
                HeaderRow(title: pad.name, subtitle: subtitle(mode)) { model.page = .iPad }
                HStack(spacing: 0) {
                    RoundToggle(title: "Extend", symbol: "display.2", isOn: mode == .extended,
                                busy: mode == .connecting) { model.setIPadMode(.extended) }
                    RoundToggle(title: "Mirror", symbol: "rectangle.on.rectangle", isOn: mode == .mirrored,
                                busy: mode == .connecting) { model.setIPadMode(.mirrored) }
                    RoundToggle(title: "Keyboard & Mouse", symbol: "keyboard", isOn: model.linkState == .linked,
                                status: linkStatus, busy: model.linkState == .working) { model.toggleKeyboardMouseLink() }
                }
                .padding(.horizontal, 10).padding(.top, 4)
                if let msg = model.iPadMessage ?? model.linkMessage {
                    Text(msg).tfont(11).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16).padding(.top, 6)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text("No iPad nearby").tfont(13, .bold)
                Text("Wake your iPad and keep it close. It needs the same Apple Account, with Wi-Fi and Bluetooth on.")
                    .tfont(11).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
        }
    }

    private var linkStatus: String {
        switch model.linkState {
        case .linked: return "On"
        case .working: return "…"
        default: return model.accessibilityTrusted ? "Off" : "Set up"
        }
    }

    private func subtitle(_ mode: IPadMode) -> String {
        switch mode {
        case .off: return "Not connected"
        case .connecting: return "Connecting…"
        case .extended: return "Extended display"
        case .mirrored:
            let src = model.mirrorSources.first { $0.id == model.mirrorSourceID }?.name ?? "display"
            return "Mirroring \(src)"
        }
    }
}

struct ClamshellSection: View {
    @ObservedObject var model: Model
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    ToggleFace(theme: theme, isOn: model.clamshellStatus == .active, size: 30)
                    Image(systemName: "laptopcomputer").tfont(13, .medium)
                        .foregroundStyle(ToggleFace.iconColor(theme, isOn: model.clamshellStatus == .active, white: false))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Lid Closed on Battery").tfont(13, .bold)
                    Text(statusText).tfont(11).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                PanelSwitch(isOn: model.clamshellEnabled) { model.setClamshell($0) }
            }
            if let msg = model.clamshellMessage {
                Text(msg).tfont(11).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            if model.clamshellStatus == .active {
                Button("Sleep Now") { model.sleepNow() }
                    .buttonStyle(PillButtonStyle())
                    .help("While Prism holds sleep off, the Apple menu's Sleep can't work. Use this instead.")
                    .padding(.leading, 40)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 2)
    }

    private var statusText: String {
        switch model.clamshellStatus {
        case .off: return "Keeps running with the lid closed while an external display is connected"
        case .needsSetup: return "Needs your admin password once to set up"
        case .waitingForDisplay: return "On — waiting for an external display"
        case .lowBattery: return "Paused — battery at \(ClamshellKeeper.shared.batteryLimit)% or less"
        case .active: return "On — you can close the lid"
        case .heldByOther: return "Sleep is already disabled by pmset"
        case .sleeping: return "Going to sleep (idle)…"
        case .refused: return "macOS refused the change — turn off and on to set up again"
        }
    }
}

// MARK: - Detail pages

struct BuiltInPage: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DetailHeader(title: model.builtIn?.name ?? "Built-in Display") { model.page = .main }
            MacCard(model: model)
            if let b = model.builtIn {
                if !model.presets.isEmpty {
                    SectionTitle(text: "Preset")
                    BoundedList(rows: model.presets.count, maxHeight: 250, scrolls: !model.isDemo) {
                        ForEach(model.presets) { p in
                            CheckRow(title: p.name, checked: model.activePreset?.id == p.id,
                                     busy: model.busyPreset == p.id) { model.choosePreset(p) }
                        }
                    }
                    PanelDivider()
                }
                ProfileList(model: model, id: b.id)
            }
        }
        .onAppear { if let b = model.builtIn, !model.isDemo { model.loadDetails(for: b.id) } }
    }
}

struct ExternalPage: View {
    @ObservedObject var model: Model
    let id: CGDirectDisplayID

    var body: some View {
        let name = model.displays.first { $0.id == id }?.name ?? "Display"
        VStack(alignment: .leading, spacing: 0) {
            DetailHeader(title: name) { model.page = .main }
            if model.settings.showMonitorDetails, let details = model.screenDetails[id] {
                ScreenCard(details: details, reference: model.builtIn.flatMap { model.screenDetails[$0.id]?.gamut } ?? .displayP3,
                           referenceName: model.builtIn == nil ? "Display P3" : "Your Mac")
            }
            MatchSection(model: model, id: id)
            PanelDivider()
            PictureSection(model: model, id: id)
            PanelDivider()
            VStack(alignment: .leading, spacing: 2) {
                Text("Brightness").tfont(13, .semibold)
                Text(methodText).tfont(11).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
            PanelDivider()
            ProfileList(model: model, id: id)
        }
        .onAppear {
            guard !model.isDemo else { return }
            model.loadDetails(for: id)
            if let b = model.builtIn, model.screenDetails[b.id] == nil { model.loadDetails(for: b.id) }
        }
    }

    private var methodText: String {
        switch model.externalMethod[id] {
        case .ddc: return "Hardware (DDC/CI) — Prism sets the monitor's own backlight."
        case .software where model.settings.softwareOnly:
            return "Software dimming — chosen in Options › Advanced. Prism darkens the picture; the monitor keeps its own backlight setting."
        case .software: return "Software dimming — this monitor (or its cable/dock) doesn't accept DDC brightness commands, so Prism darkens the picture instead. It resets if Prism quits."
        default: return "Checking whether the monitor accepts DDC commands…"
        }
    }
}

struct ProfileList: View {
    @ObservedObject var model: Model
    let id: CGDirectDisplayID

    var body: some View {
        let current = model.currentProfile[id]
        let saturating = SaturationProfiles.shared.isOurs(model.customProfile[id])
        let hasCustom = model.customProfile[id] != nil && !saturating
        SectionTitle(text: "Color Profile")
        BoundedList(rows: model.profiles.count + 1, maxHeight: 240, scrolls: !model.isDemo) {
            CheckRow(title: "Display default",
                     subtitle: saturating ? "With Prism's saturation adjustment" : (hasCustom ? nil : current),
                     checked: !hasCustom) {
                model.chooseProfile(nil, for: id)
            }
            ForEach(model.profiles) { p in
                CheckRow(title: p.name, checked: hasCustom && current == p.name) { model.chooseProfile(p.url, for: id) }
            }
        }
    }
}

struct IPadPage: View {
    @ObservedObject var model: Model

    var body: some View {
        let mode = model.iPadMode
        VStack(alignment: .leading, spacing: 0) {
            DetailHeader(title: model.selectedIPad?.name ?? "iPad") { model.page = .main }
            if model.iPads.count > 1 {
                SectionTitle(text: "Device")
                ForEach(model.iPads) { pad in
                    CheckRow(title: pad.name, subtitle: pad.connected ? "Connected" : nil,
                             checked: model.selectedIPad?.id == pad.id) { model.selectedIPadID = pad.id }
                }
                PanelDivider()
            }
            SectionTitle(text: "Use as Display (Sidecar)")
            CheckRow(title: "Extend", subtitle: "Use the iPad as a second screen", checked: mode == .extended,
                     busy: mode == .connecting) { model.setIPadMode(.extended) }
            CheckRow(title: "Mirror", subtitle: "Show the same picture as the display below", checked: mode == .mirrored,
                     busy: mode == .connecting) { model.setIPadMode(.mirrored) }
            if model.mirrorSources.count > 1 {
                SectionTitle(text: "Mirror")
                ForEach(model.mirrorSources) { d in
                    CheckRow(title: d.name, checked: model.mirrorSourceID == d.id) {
                        model.mirrorSourceID = d.id
                        if model.iPadMode == .mirrored, let sc = model.sidecarDisplay {
                            Sidecar.mirror(sc.id, of: d.id)
                            model.refreshDisplays()
                        }
                    }
                }
            }
            if mode != .off {
                CheckRow(title: "Disconnect", checked: false) { model.setIPadMode(.off) }
            }
            PanelDivider()
            SectionTitle(text: "Link Keyboard and Mouse (Universal Control)")
            CheckRow(title: model.linkState == .linked ? "Unlink keyboard and mouse" : "Link keyboard and mouse",
                     subtitle: model.accessibilityTrusted
                        ? "Your trackpad and keyboard control the iPad when the pointer moves onto it"
                        : "Needs Prism allowed in Privacy & Security › Accessibility",
                     checked: model.linkState == .linked, busy: model.linkState == .working) {
                model.toggleKeyboardMouseLink()
            }
            if !model.accessibilityTrusted {
                CheckRow(title: "Open Accessibility Settings…", checked: false) { KeyboardMouseLink.openAccessibilitySettings() }
            }
            if let msg = model.iPadMessage ?? model.linkMessage {
                Text(msg).tfont(11).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 16).padding(.top, 6)
            }
        }
    }
}

struct OptionsPage: View {
    @ObservedObject var model: Model

    private var updatesSubtitle: String {
        let v = "Version \(model.currentVersion.description)"
        if !model.settings.checkForUpdates { return v + " · checks off" }
        if let u = model.availableUpdate { return v + " · \(u.version.description) available" }
        return model.lastUpdateCheck == nil ? v : v + " · up to date"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DetailHeader(title: "Prism") { model.page = .main }
            SettingSwitch(title: "Open at Login", isOn: model.launchAtLogin) { model.setLaunchAtLogin($0) }
            HeaderRow(title: "Advanced Settings", subtitle: "Battery limit, brightness keys, menu bar, shortcut and more") {
                model.page = .advanced
            }
            HeaderRow(title: "Updates", subtitle: updatesSubtitle) { model.page = .updates }
            PanelDivider()
            SectionTitle(text: "Permissions")
            CheckRow(title: "Accessibility", subtitle: model.accessibilityTrusted
                     ? "Allowed — used only for the brightness keys and to press “Link keyboard and mouse” in Control Center"
                     : "Not allowed — needed for the brightness keys and Keyboard & Mouse", checked: model.accessibilityTrusted) {
                KeyboardMouseLink.openAccessibilitySettings()
            }
            CheckRow(title: "Lid-closed helper", subtitle: model.clamshellHelperInstalled
                     ? "Installed — lets Prism run only “pmset -a disablesleep 0/1”. Click to remove."
                     : "Not installed", checked: model.clamshellHelperInstalled) {
                if model.clamshellHelperInstalled { model.removeClamshellHelper() }
            }
            PanelDivider()
            HoverRow(action: { NSApp.terminate(nil) }) {
                HStack {
                    Text("Quit Prism").tfont(13)
                    Spacer()
                    Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")")
                        .tfont(11).foregroundStyle(.secondary)
                }
            }
        }
    }
}
