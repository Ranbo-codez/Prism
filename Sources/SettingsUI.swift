import SwiftUI
import Carbon

/// A row of mutually exclusive choices: separate chips today and in the classic looks, the era's segmented
/// control in Aqua, Leopard, Yosemite and Big Sur.
struct ChoiceChips<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    var symbols = false
    let selected: Value
    let onSelect: (Value) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            switch theme.style {
            case .aqua, .leopard, .yosemite, .bigSur: segmented
            default: separate
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
    }

    @ViewBuilder private func label(_ i: Int, small: Bool = false) -> some View {
        if symbols { Image(systemName: options[i].label).tfont(13) }
        else { Text(options[i].label).tfont(11, .medium).lineLimit(1).minimumScaleFactor(0.8) }
    }

    private var separate: some View {
        HStack(spacing: 5) {
            ForEach(options.indices, id: \.self) { i in
                let on = options[i].value == selected
                Button { onSelect(options[i].value) } label: {
                    label(i)
                        .frame(maxWidth: .infinity).frame(height: theme.isClassic ? 22 : 26)
                        .foregroundStyle(chipInk(on))
                        .background(chipFace(on))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func chipInk(_ on: Bool) -> Color {
        switch theme.style {
        case .macintosh: return on ? .white : .black
        case .platinum: return .black
        default: return on ? .white : .primary
        }
    }

    @ViewBuilder private func chipFace(_ on: Bool) -> some View {
        switch theme.style {
        case .macintosh, .platinum:
            ButtonFace(theme: theme, pressed: on)
        default:
            RoundedRectangle(cornerRadius: 7, style: .continuous).fill(on ? Color.accentColor : Color.primary.opacity(0.08))
        }
    }

    private var segmented: some View {
        let radius: CGFloat = theme.style == .aqua ? 11 : theme.style == .bigSur ? 6 : 4
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let height: CGFloat = theme.style == .bigSur ? 24 : 22
        return HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { i in
                let on = options[i].value == selected
                Button { onSelect(options[i].value) } label: {
                    label(i)
                        .frame(maxWidth: .infinity).frame(height: height)
                        .foregroundStyle(segmentInk(on))
                        .background(segmentFill(on))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if i < options.count - 1 && theme.style != .bigSur {
                    Rectangle().fill(segmentLine).frame(width: 1, height: height)
                }
            }
        }
        .background(segmentBase)
        .clipShape(shape)
        .overlay(shape.strokeBorder(segmentBorder, lineWidth: theme.style == .yosemite ? 0.5 : 1))
    }

    private var segmentLine: Color {
        switch theme.style {
        case .aqua: return Color(hex: 0x8C8C8C)
        case .leopard: return Color(hex: 0x9A9A9A)
        default: return Color.primary.opacity(0.15)
        }
    }

    private var segmentBorder: Color {
        switch theme.style {
        case .aqua: return Color(hex: 0x8C8C8C)
        case .leopard: return Color(hex: 0x8E8E8E)
        case .yosemite: return Color.black.opacity(theme.dark ? 0 : 0.18)
        default: return .clear
        }
    }

    private func segmentInk(_ on: Bool) -> Color {
        switch theme.style {
        case .aqua: return .black
        case .leopard: return on ? .white : .black
        case .yosemite: return on ? .white : .primary
        default: return .primary
        }
    }

    @ViewBuilder private var segmentBase: some View {
        switch theme.style {
        case .aqua: Gel(shape: Rectangle(), tint: .pearl)
        case .leopard: LinearGradient(colors: [.white, Color(hex: 0xE4E4E4)], startPoint: .top, endPoint: .bottom)
        case .yosemite: theme.dark ? Color.white.opacity(0.2) : Color.white
        default: Color.primary.opacity(0.07)
        }
    }

    @ViewBuilder private func segmentFill(_ on: Bool) -> some View {
        if on {
            switch theme.style {
            case .aqua: Gel(shape: Rectangle(), tint: .blue)
            case .leopard: LinearGradient(colors: [Color(hex: 0x8B8B8B), Color(hex: 0x5C5C5C)], startPoint: .top, endPoint: .bottom)
            case .yosemite: Palette.yosemiteBlue
            default:
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(theme.dark ? Color.white.opacity(0.28) : Color.white)
                    .shadow(color: .black.opacity(0.15), radius: 1, y: 0.5)
                    .padding(2)
            }
        }
    }
}

/// An on/off setting: a switch at the right today, a check box before the title in the older looks.
struct SettingSwitch: View {
    let title: String
    var subtitle: String? = nil
    let isOn: Bool
    let onChange: (Bool) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        if theme.usesCheckboxes {
            Button { onChange(!isOn) } label: {
                HStack(alignment: .top, spacing: 7) {
                    Checkbox(theme: theme, isOn: isOn).padding(.top, 2)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).tfont(13)
                        if let subtitle {
                            Text(subtitle).tfont(11).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isToggle)
            .accessibilityValue(isOn ? "On" : "Off")
            .padding(.horizontal, 16).padding(.vertical, 5)
        } else {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).tfont(13)
                    if let subtitle {
                        Text(subtitle).tfont(11).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 4)
                PanelSwitch(isOn: isOn) { onChange($0) }
            }
            .padding(.horizontal, 16).padding(.vertical, 5)
        }
    }
}

private struct Caption: View {
    let text: String
    var color: Color = .secondary
    init(_ text: String, color: Color = .secondary) { self.text = text; self.color = color }
    var body: some View {
        Text(text).tfont(11).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16).padding(.bottom, 4)
    }
}

private struct Label13: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).tfont(13).padding(.horizontal, 16).padding(.top, 6)
    }
}

/// Options › Advanced Settings.
struct AdvancedPage: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DetailHeader(title: "Advanced Settings") { model.page = .options }
            LookSettings(model: model)
            PanelDivider()
            LidSettings(model: model)
            PanelDivider()
            BrightnessSettings(model: model)
            PanelDivider()
            KeySettings(model: model)
            PanelDivider()
            MenuBarSettings(model: model)
            PanelDivider()
            PanelLayoutSettings(model: model)
            if model.settings != .defaults {
                PanelDivider()
                HoverRow(action: { model.updateSettings { $0 = .defaults } }) {
                    Text("Restore Default Settings").tfont(13)
                }
            }
        }
    }
}

/// Options › Advanced › Look: how the panel and the brightness bar are drawn.
struct LookSettings: View {
    @ObservedObject var model: Model

    var body: some View {
        let s = model.settings
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "Look")
            HeaderRow(title: "Panel", subtitle: s.panelStyle.summary) { model.page = .panelLook }
            HeaderRow(title: "Brightness bar", subtitle: s.barStyle.summary) { model.page = .barLook }
            SettingSwitch(title: "Keep them matched", subtitle: "Choosing one look moves the other to the same years",
                          isOn: s.matchStyles) { v in
                model.updateSettings {
                    $0.matchStyles = v
                    if v { $0.barStyle = $0.panelStyle.matchingBar }
                }
            }
        }
    }
}

/// Options › Advanced › Look › Panel.
struct PanelLookPage: View {
    @ObservedObject var model: Model

    var body: some View {
        let s = model.settings
        VStack(alignment: .leading, spacing: 0) {
            DetailHeader(title: "Panel Look") { model.page = .advanced }
            ForEach(PanelStyle.allCases) { style in
                CheckRow(title: style.name, subtitle: style.era, checked: s.panelStyle == style) {
                    model.updateSettings { $0.choosePanel(style) }
                }
            }
            PanelDivider()
            SettingSwitch(title: "Keep the brightness bar matched",
                          subtitle: s.matchStyles ? "Bar: \(s.barStyle.name)" : "The bar keeps its own look",
                          isOn: s.matchStyles) { v in
                model.updateSettings {
                    $0.matchStyles = v
                    if v { $0.barStyle = $0.panelStyle.matchingBar }
                }
            }
        }
    }
}

/// Options › Advanced › Look › Brightness bar. Choosing one shows it for a moment.
struct BarLookPage: View {
    @ObservedObject var model: Model

    var body: some View {
        let s = model.settings
        VStack(alignment: .leading, spacing: 0) {
            DetailHeader(title: "Brightness Bar Look") { model.page = .advanced }
            ForEach(BarStyle.allCases) { style in
                CheckRow(title: style.name, subtitle: style.era, checked: s.barStyle == style) {
                    model.updateSettings { $0.chooseBar(style) }
                    model.onPreviewHUD?()
                }
            }
            PanelDivider()
            SettingSwitch(title: "Keep the panel matched",
                          subtitle: s.matchStyles ? "Panel: \(s.panelStyle.name)" : "The panel keeps its own look",
                          isOn: s.matchStyles) { v in
                model.updateSettings {
                    $0.matchStyles = v
                    if v { $0.barStyle = $0.panelStyle.matchingBar }
                }
            }
            if !s.showBrightnessHUD {
                Text("The brightness bar is turned off in Brightness Keys.").tfont(11).foregroundStyle(.secondary)
                    .padding(.horizontal, 16).padding(.top, 4)
            }
        }
    }
}

struct LidSettings: View {
    @ObservedObject var model: Model

    var body: some View {
        let s = model.settings
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "Lid Closed on Battery")
            AdjustRow(title: "Battery limit", valueText: "Sleep at \(s.batteryLimit)%",
                      value: Double(s.batteryLimit),
                      range: Double(PrismSettings.batteryRange.lowerBound)...Double(PrismSettings.batteryRange.upperBound),
                      neutral: 10, tint: .green, leading: "battery.25percent", trailing: "battery.75percent") { v in
                let stepped = Int((v / 5).rounded()) * 5
                model.updateSettings { $0.batteryLimit = min(max(stepped, PrismSettings.batteryRange.lowerBound), PrismSettings.batteryRange.upperBound) }
            }
            if model.onBattery, let pct = model.batteryPercent, pct <= s.batteryLimit {
                Caption("Your battery is at \(pct)%. With this limit, a Mac whose lid is closed goes to sleep a few seconds after you let go.", color: .orange)
            } else {
                Caption("Below this, Prism stops holding the Mac awake and puts it to sleep. Raise it to keep more charge for later.")
            }

            Label13("Sleep after no activity")
            ChoiceChips(options: [(-1, "macOS"), (0, "Never"), (5, "5 min"), (15, "15 min"), (30, "30 min"), (60, "1 hr")],
                        selected: s.idleSleep) { v in model.updateSettings { $0.idleSleep = v } }
            Caption(idleText(s.idleSleep))

            SettingSwitch(title: "Mark the menu bar icon", subtitle: "Adds a dot to Prism's icon while it's keeping the Mac awake",
                          isOn: s.markLidHold) { v in model.updateSettings { $0.markLidHold = v } }
        }
    }

    private func idleText(_ v: Int) -> String {
        switch v {
        case -1:
            let m = model.systemSleepMinutes
            return m > 0 ? "Uses your Mac's own sleep timer (\(m) min on the current power source)." : "Uses your Mac's own sleep timer."
        case 0: return "Stays awake while you're away. The battery limit still applies."
        default: return "Sleeps after \(v < 60 ? "\(v) minutes" : "an hour") without keyboard, mouse or trackpad input, unless an app is keeping it awake."
        }
    }
}

struct BrightnessSettings: View {
    @ObservedObject var model: Model

    var body: some View {
        let s = model.settings
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "External Brightness")
            ChoiceChips(options: [(false, "Automatic"), (true, "Software only")], selected: s.softwareOnly) { v in
                model.updateSettings { $0.softwareOnly = v }
            }
            Caption(s.softwareOnly
                    ? "Prism always darkens the picture itself and leaves the monitor's backlight alone."
                    : "Uses the monitor's own backlight when it answers DDC commands, otherwise darkens the picture.")
            AdjustRow(title: "Darkest software dimming", valueText: "\(Int((s.dimFloor * 100).rounded()))%",
                      value: s.dimFloor, range: PrismSettings.floorRange, neutral: 0.10,
                      leading: "sun.min", trailing: "sun.max") { v in
                model.updateSettings { $0.dimFloor = (v * 100).rounded() / 100 }
            }
            Caption("How dark the picture goes with the slider all the way down.")
        }
    }
}

struct KeySettings: View {
    @ObservedObject var model: Model
    @ObservedObject private var recorder = KeyRecorder.shared

    var body: some View {
        let s = model.settings
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "Brightness Keys")
            ChoiceChips(options: KeyControl.allCases.map { ($0, $0.label) }, selected: s.brightnessKeys) { v in
                model.updateSettings { $0.brightnessKeys = v }
            }
            Caption(modeText(s.brightnessKeys))
            if s.brightnessKeys != .off {
                Label13("Keys")
                ChoiceChips(options: KeySource.allCases.map { ($0, $0.label) }, selected: s.keySource) { v in
                    recorder.stop()
                    model.updateSettings {
                        $0.keySource = v
                        if v == .custom && $0.upKeyCombo == nil && $0.downKeyCombo == nil {
                            $0.upKeyCombo = KeyRecorder.suggestedUp
                            $0.downKeyCombo = KeyRecorder.suggestedDown
                        }
                    }
                }
                if s.keySource == .brightness {
                    if model.accessibilityTrusted {
                        Caption("Your keyboard's brightness keys, or F14 and F15 on a PC keyboard. Prism receives only these, never what you type.")
                    } else {
                        Caption("Many keyboards send these keys the way they send volume and play. To take those from macOS, Prism needs Accessibility permission. It still never sees what you type.", color: .orange)
                        HoverRow(action: {
                            KeyboardMouseLink.requestTrust()
                            KeyboardMouseLink.openAccessibilitySettings()
                        }) {
                            Text("Open Accessibility Settings…").tfont(13)
                        }
                    }
                } else {
                    KeyRecorderRow(title: "Brighter", combo: s.upKeyCombo, which: .up, model: model, recorder: recorder)
                    KeyRecorderRow(title: "Dimmer", combo: s.downKeyCombo, which: .down, model: model, recorder: recorder)
                    if let message = recorder.message {
                        Caption(message, color: .orange)
                    } else if model.keyConflict {
                        Caption("Another app already uses one of these keys. Pick different ones.", color: .orange)
                    } else {
                        Caption("Click a key to change it, then press the new one (Esc cancels). Prism receives only these two keys and nothing else you type.")
                    }
                }
                Label13("Presses from dark to full")
                ChoiceChips(options: PrismSettings.stepChoices.map { ($0, "\($0)") }, selected: s.keySteps) { v in
                    model.updateSettings { $0.keySteps = v }
                }
                let sixteen = s.keySteps == 16 ? "16, as on your Mac's own screen. " : ""
                if s.keySource == .brightness {
                    Caption(sixteen + "Hold ⌥⇧ for quarter steps, or ⇧ for every screen at once.")
                } else if [s.upKeyCombo, s.downKeyCombo].allSatisfy({ ($0?.modifiers ?? 0) & UInt32(shiftKey) == 0 }) {
                    Caption(sixteen + "Add ⇧ to change every screen at once.")
                } else if !sixteen.isEmpty {
                    Caption("16, as on your Mac's own screen.")
                }
                SettingSwitch(title: "Change every monitor at once", subtitle: "Otherwise only the one the pointer is on",
                              isOn: s.keysAllScreens) { v in model.updateSettings { $0.keysAllScreens = v } }
                SettingSwitch(title: "Show the brightness bar", isOn: s.showBrightnessHUD) { v in
                    model.updateSettings { $0.showBrightnessHUD = v }
                }
                if s.showBrightnessHUD {
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Where it appears").tfont(13)
                            Text(s.hudPosition.label).tfont(11).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        PositionPicker(selected: s.hudPosition) { v in
                            model.updateSettings { $0.hudPosition = v }
                            model.onPreviewHUD?()
                        }
                    }
                    .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 8)
                }
            }
        }
        .onDisappear { recorder.stop() }
    }

    private func modeText(_ mode: KeyControl) -> String {
        switch mode {
        case .off: return "The brightness keys work as macOS sets them."
        case .lidClosed: return "Only with the lid closed. With it open, the keys dim the Mac's own screen as usual, wherever the pointer is."
        case .always: return "The keys dim the monitor the pointer is on, lid open or closed. On the Mac's own screen or an Apple display, macOS handles them as usual."
        }
    }
}

/// A small screen with nine spots: click one to put the brightness bar there.
struct PositionPicker: View {
    let selected: HUDPosition
    let onSelect: (HUDPosition) -> Void
    @Environment(\.theme) private var theme
    static let size = CGSize(width: 136, height: 84)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        VStack(spacing: 0) {
            Rectangle().fill(Color.primary.opacity(0.14)).frame(height: 7)   // the menu bar
            VStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { column in
                            spot(HUDPosition.at(row: row, column: column))
                        }
                    }
                }
            }
            .padding(4)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color.primary.opacity(0.06))
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.22), lineWidth: 1))
    }

    private func spot(_ p: HUDPosition) -> some View {
        let on = p == selected
        let align = Alignment(horizontal: [.leading, .center, .trailing][p.column], vertical: [.top, .center, .bottom][p.row])
        return Button { onSelect(p) } label: {
            Capsule()
                .fill(on ? theme.accent : Color.primary.opacity(0.28))
                .frame(width: on ? 34 : 14, height: on ? 8 : 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: align)
                .padding(3)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(p.label)
        .accessibilityLabel(p.label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct MenuBarSettings: View {
    @ObservedObject var model: Model

    var body: some View {
        let s = model.settings
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "Menu Bar")
            ChoiceChips(options: PrismSettings.icons.map { ($0.symbol, $0.symbol) }, symbols: true, selected: s.icon) { v in
                model.updateSettings { $0.icon = v }
            }
            SettingSwitch(title: "Show brightness", subtitle: "Your Mac's brightness next to the icon (or the first monitor's, with the lid closed)",
                          isOn: s.showLevelInMenuBar) { v in model.updateSettings { $0.showLevelInMenuBar = v } }
            Label13("Keyboard shortcut")
            ChoiceChips(options: Shortcut.allCases.map { ($0, $0.label) }, selected: s.shortcut) { v in
                model.updateSettings { $0.shortcut = v }
            }
            if s.shortcut != .off && !model.shortcutAvailable {
                Caption("Another app already uses \(s.shortcut.label). Pick a different one.", color: .orange)
            } else {
                Caption(s.shortcut == .off ? "Opens and closes Prism from any app." : "Press \(s.shortcut.label) in any app to open or close Prism.")
            }
        }
    }
}

struct PanelLayoutSettings: View {
    @ObservedObject var model: Model

    var body: some View {
        let s = model.settings
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: "Panel")
            SettingSwitch(title: "Dark Mode, Night Shift and True Tone", isOn: s.showAppearance) { v in
                model.updateSettings { $0.showAppearance = v }
            }
            SettingSwitch(title: "iPad", isOn: s.showIPad) { v in model.updateSettings { $0.showIPad = v } }
            SettingSwitch(title: "Lid Closed on Battery", subtitle: s.showLidClosed ? nil : "Hidden — it keeps working if it's on",
                          isOn: s.showLidClosed) { v in model.updateSettings { $0.showLidClosed = v } }
            SettingSwitch(title: "Monitor details", subtitle: "The colour diagram and specs on a monitor's page",
                          isOn: s.showMonitorDetails) { v in model.updateSettings { $0.showMonitorDetails = v } }
            SettingSwitch(title: "Brightness percentages", isOn: s.showPercentages) { v in
                model.updateSettings { $0.showPercentages = v }
            }
            SettingSwitch(title: "Open on the screen you clicked", subtitle: "Otherwise Prism opens on the main display",
                          isOn: s.openOnClickedScreen) { v in model.updateSettings { $0.openOnClickedScreen = v } }
        }
    }
}


/// Records a key for the brightness keys: while it's on, the next key pressed in Prism's panel is taken as the
/// new key. Only keys pressed into Prism's own panel are seen, and only while recording.
final class KeyRecorder: ObservableObject {
    static let shared = KeyRecorder()
    enum Which { case up, down }

    @Published private(set) var recording: Which?
    @Published private(set) var message: String?
    private var monitor: Any?

    static let suggestedUp = KeyCombo(key: 126, modifiers: UInt32(controlKey | optionKey), label: "⌃⌥↑")
    static let suggestedDown = KeyCombo(key: 125, modifiers: UInt32(controlKey | optionKey), label: "⌃⌥↓")

    func start(_ which: Which, model: Model) {
        stop()
        recording = which
        message = nil
        BrightnessKeys.shared.isSuspended = true   // so pressing the current key records it instead of dimming
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak model] event in
            guard let self, let model else { return event }
            self.take(event, model: model)
            return nil
        }
    }

    private func take(_ event: NSEvent, model: Model) {
        guard let which = recording else { return }
        if event.keyCode == KeyCombo.escape { stop(); return }
        let combo = KeyCombo(event: event)
        guard combo.isAllowed else {
            message = "\(combo.label) on its own would stop working everywhere else. Hold ⌃, ⌥ or ⌘ with it, or use a function key (F1 to F20)."
            return
        }
        let other = which == .up ? model.settings.downKeyCombo : model.settings.upKeyCombo
        if let other, other.key == combo.key, other.modifiers == combo.modifiers {
            message = "\(combo.label) is already the other key."
            return
        }
        model.updateSettings { if which == .up { $0.upKeyCombo = combo } else { $0.downKeyCombo = combo } }
        stop()
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording != nil { recording = nil }
        message = nil
        if BrightnessKeys.shared.isSuspended { BrightnessKeys.shared.isSuspended = false }
    }
}

struct KeyRecorderRow: View {
    let title: String
    let combo: KeyCombo?
    let which: KeyRecorder.Which
    @ObservedObject var model: Model
    @ObservedObject var recorder: KeyRecorder
    @Environment(\.theme) private var theme

    var body: some View {
        let active = recorder.recording == which
        HStack(spacing: 10) {
            Text(title).tfont(13)
            Spacer(minLength: 4)
            Button {
                active ? recorder.stop() : recorder.start(which, model: model)
            } label: {
                Text(active ? "Press a key…" : (combo?.label ?? "Choose…"))
                    .tfont(12, .semibold)
                    .foregroundStyle(theme.style == .glass ? (active ? Color.accentColor : Color.primary)
                                     : ButtonFace.ink(theme, prominent: false, pressed: active))
                    .padding(.horizontal, 10).frame(minWidth: 84).frame(height: theme.style == .glass ? 24 : 22)
                    .background {
                        if theme.style == .glass {
                            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(active ? 0.04 : 0.1))
                                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(active ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: active ? 1.5 : 1))
                        } else {
                            ButtonFace(theme: theme, pressed: active)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
    }
}
