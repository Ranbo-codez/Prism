import SwiftUI

/// A row of mutually exclusive choices, styled like the panel's buttons.
struct ChoiceChips<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    var symbols = false
    let selected: Value
    let onSelect: (Value) -> Void

    var body: some View {
        HStack(spacing: 5) {
            ForEach(options.indices, id: \.self) { i in
                let option = options[i]
                let on = option.value == selected
                Button { onSelect(option.value) } label: {
                    Group {
                        if symbols { Image(systemName: option.label).font(.system(size: 13)) }
                        else { Text(option.label).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8) }
                    }
                    .frame(maxWidth: .infinity).frame(height: 26)
                    .foregroundStyle(on ? Color.white : Color.primary)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(on ? Color.accentColor : Color.primary.opacity(0.08)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
    }
}

struct SettingSwitch: View {
    let title: String
    var subtitle: String? = nil
    let isOn: Bool
    let onChange: (Bool) -> Void

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13))
                if let subtitle {
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            PanelSwitch(isOn: isOn) { onChange($0) }
        }
        .padding(.horizontal, 16).padding(.vertical, 5)
    }
}

private struct Caption: View {
    let text: String
    var color: Color = .secondary
    init(_ text: String, color: Color = .secondary) { self.text = text; self.color = color }
    var body: some View {
        Text(text).font(.system(size: 11)).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16).padding(.bottom, 4)
    }
}

private struct Label13: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 13)).padding(.horizontal, 16).padding(.top, 6)
    }
}

/// Options › Advanced Settings.
struct AdvancedPage: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DetailHeader(title: "Advanced Settings") { model.page = .options }
            LidSettings(model: model)
            PanelDivider()
            BrightnessSettings(model: model)
            PanelDivider()
            MenuBarSettings(model: model)
            PanelDivider()
            PanelLayoutSettings(model: model)
            if model.settings != .defaults {
                PanelDivider()
                HoverRow(action: { model.updateSettings { $0 = .defaults } }) {
                    Text("Restore Default Settings").font(.system(size: 13))
                }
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
