import SwiftUI

// MARK: - Building blocks

/// Hover state kept in an ObservableObject: @State is a compiler macro in this SDK and the
/// Command Line Tools don't ship the SwiftUI macro plugin.
final class HoverState: ObservableObject { @Published var on = false }


/// Thin track, blue fill, white capsule knob — like the macOS 26 Control Center slider.
struct PanelSlider: View {
    var value: Double
    var onChange: (Double) -> Void
    var tint: Color = .accentColor
    var leading = "sun.min.fill"
    var trailing = "sun.max.fill"

    private let knob = CGSize(width: 38, height: 24)

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: leading).font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 16)
            GeometryReader { geo in
                let travel = max(geo.size.width - knob.width, 1)
                let x = knob.width / 2 + travel * min(max(value, 0), 1)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.16)).frame(height: 6)
                    Capsule().fill(tint).frame(width: x, height: 6)
                    Capsule()
                        .fill(Color.white)
                        .frame(width: knob.width, height: knob.height)
                        .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
                        .offset(x: x - knob.width / 2)
                }
                .frame(height: knob.height)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    onChange(min(max((g.location.x - knob.width / 2) / travel, 0), 1))
                })
            }
            .frame(height: knob.height)
            Image(systemName: trailing).font(.system(size: 15)).foregroundStyle(.secondary).frame(width: 18)
        }
    }
}

/// A full-width row with a hover highlight, used for headers and list items.
struct HoverRow<Content: View>: View {
    var action: () -> Void
    @ViewBuilder var content: () -> Content
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            content()
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(hover.on ? 0.09 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.on = $0 }
        .padding(.horizontal, 6)
    }
}

struct HeaderRow: View {
    let title: String
    var subtitle: String?
    var chevron = true
    var trailing: String? = nil
    var action: () -> Void

    var body: some View {
        HoverRow(action: action) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13, weight: .bold)).lineLimit(1)
                    if let subtitle {
                        Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if let trailing {
                    Text(trailing).font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(.secondary)
                }
                if chevron {
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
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

    private var fill: Color {
        guard isOn else { return Color.primary.opacity(hover.on ? 0.16 : 0.11) }
        return style == .white ? .white : .accentColor
    }
    private var iconColor: Color {
        guard isOn else { return .primary.opacity(0.75) }
        return style == .white ? .black : .white
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    Circle().fill(fill).frame(width: 40, height: 40)
                    if busy {
                        Spinner(size: 16)
                    } else {
                        Image(systemName: symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(iconColor)
                    }
                }
                VStack(spacing: 0) {
                    Text(title).font(.system(size: 11.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                    Text(status ?? (isOn ? "On" : "Off")).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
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

/// An on/off switch drawn in SwiftUI (matches the panel, and renders in snapshots).
struct PanelSwitch: View {
    let isOn: Bool
    let action: (Bool) -> Void

    var body: some View {
        Button { action(!isOn) } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? Color.accentColor : Color.primary.opacity(0.2))
                Circle().fill(Color.white)
                    .shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5)
                    .padding(2)
            }
            .frame(width: 36, height: 21)
            .animation(.easeOut(duration: 0.15), value: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

/// A small capsule button in the panel's style.
struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: .semibold))
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(Capsule().fill(Color.primary.opacity(configuration.isPressed ? 0.22 : 0.13)))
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

struct PanelDivider: View {
    var body: some View {
        Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1).padding(.horizontal, 16).padding(.vertical, 6)
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 2)
    }
}

struct CheckRow: View {
    let title: String
    var subtitle: String?
    let checked: Bool
    var busy = false
    let action: () -> Void

    var body: some View {
        HoverRow(action: action) {
            HStack(spacing: 8) {
                Group {
                    if busy { Spinner(size: 10) }
                    else { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).opacity(checked ? 1 : 0) }
                }
                .frame(width: 14)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13)).lineLimit(1)
                    if let subtitle { Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2) }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct DetailHeader: View {
    let title: String
    let back: () -> Void
    var body: some View {
        HStack(spacing: 6) {
            Button(action: back) {
                Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.primary.opacity(0.1)))
            }
            .buttonStyle(.plain)
            Text(title).font(.system(size: 13, weight: .bold)).lineLimit(1)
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

struct RootView: View {
    @ObservedObject var model: Model
    @StateObject private var box = HeightBox()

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
                    Text("Display Settings…").font(.system(size: 13))
                }
                Button { model.page = .options } label: {
                    Image(systemName: "gearshape").font(.system(size: 13)).foregroundStyle(.secondary)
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
                    Text(msg).font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16).padding(.top, 6)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text("No iPad nearby").font(.system(size: 13, weight: .bold))
                Text("Wake your iPad and keep it close. It needs the same Apple Account, with Wi-Fi and Bluetooth on.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    Circle().fill(model.clamshellStatus == .active ? Color.accentColor : Color.primary.opacity(0.11))
                        .frame(width: 30, height: 30)
                    Image(systemName: "laptopcomputer").font(.system(size: 13, weight: .medium))
                        .foregroundStyle(model.clamshellStatus == .active ? Color.white : Color.primary.opacity(0.75))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Lid Closed on Battery").font(.system(size: 13, weight: .bold))
                    Text(statusText).font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                PanelSwitch(isOn: model.clamshellEnabled) { model.setClamshell($0) }
            }
            if let msg = model.clamshellMessage {
                Text(msg).font(.system(size: 11)).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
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
                Text("Brightness").font(.system(size: 13, weight: .semibold))
                Text(methodText).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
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
                Text(msg).font(.system(size: 11)).foregroundStyle(.secondary)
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
            HStack {
                Text("Open at Login").font(.system(size: 13))
                Spacer()
                PanelSwitch(isOn: model.launchAtLogin) { model.setLaunchAtLogin($0) }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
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
                    Text("Quit Prism").font(.system(size: 13))
                    Spacer()
                    Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
        }
    }
}
