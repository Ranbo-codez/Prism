import AppKit
import Carbon.HIToolbox

/// Prism's own preferences (Prism › Options › Advanced). Stored as one JSON value in Prism's defaults;
/// a setting missing from the stored value (for example, one added in a later version) takes its default.
struct PrismSettings: Codable, Equatable {
    // Lid closed on battery
    /// At or below this battery percentage Prism stops holding the Mac awake and lets it sleep.
    var batteryLimit = 10
    /// -1 = follow macOS's own sleep timer, 0 = never, otherwise minutes without input.
    var idleSleep = -1
    /// Marks the menu bar icon while Prism is holding the Mac awake.
    var markLidHold = true

    // Brightness
    /// Skip the monitor's own brightness control (DDC) and always dim in software.
    var softwareOnly = false
    /// The darkest software dimming goes, as a fraction of full brightness.
    var dimFloor = 0.10

    // Brightness keys
    /// When the brightness keys dim monitors Prism controls.
    var brightnessKeys = KeyControl.always
    /// The keyboard's brightness keys, or two keys of your own.
    var keySource = KeySource.brightness
    var upKeyCombo: KeyCombo? = nil
    var downKeyCombo: KeyCombo? = nil
    /// Presses from off to full brightness.
    var keySteps = 16
    /// Change every monitor at once, rather than the one the pointer is on.
    var keysAllScreens = false
    var showBrightnessHUD = true
    var hudPosition = HUDPosition.topCenter

    // Look
    /// How the panel is drawn: today's look, or a past Mac's.
    var panelStyle = PanelStyle.automatic
    /// How the brightness bar is drawn.
    var barStyle = BarStyle.automatic
    /// Choosing one look moves the other to the same years.
    var matchStyles = true

    // Updates
    /// Ask GitHub for new versions now and then. Off: Prism never connects to the internet.
    var checkForUpdates = true
    /// The "Update available" box at the top of the panel.
    var showUpdateNotice = true
    /// Install new versions by themselves, while the Mac isn't being used.
    var autoInstallUpdates = false

    // Menu bar
    var icon = "sun.max"
    var showLevelInMenuBar = false
    var shortcut = Shortcut.off

    // Panel
    var showAppearance = true
    var showIPad = true
    var showLidClosed = true
    var showMonitorDetails = true
    var showPercentages = false
    var openOnClickedScreen = true

    static let defaults = PrismSettings()
    static let key = "settings"
    static let batteryRange = 5...80
    static let floorRange = 0.02...0.40
    static let stepChoices = [8, 16, 32]

    /// Picks a panel look; with the looks matched, the bar moves to the same years.
    mutating func choosePanel(_ style: PanelStyle) {
        panelStyle = style
        if matchStyles { barStyle = style.matchingBar }
    }

    /// Picks a bar look; with the looks matched, the panel moves to the same years unless it's already there.
    mutating func chooseBar(_ style: BarStyle) {
        barStyle = style
        let fits = style.matchingPanels.contains(panelStyle) || (style != .automatic && style.matchingPanels.contains(panelStyle.resolved))
        if matchStyles && !fits { panelStyle = style.matchingPanels[0] }
    }

    /// The settings in force; Model keeps this in step with what the panel shows.
    static var current = load()

    static func load() -> PrismSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let s = try? JSONDecoder().decode(PrismSettings.self, from: data) else { return .defaults }
        return s
    }

    func save() {
        if self == .defaults { UserDefaults.standard.removeObject(forKey: Self.key) }
        else { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key) }
    }

    static let icons: [(symbol: String, name: String)] = [
        ("sun.max", "Sun"), ("sun.max.fill", "Filled sun"), ("display", "Display"),
        ("circle.lefthalf.filled", "Contrast"), ("triangle", "Prism"), ("rainbow", "Rainbow"),
    ]
}

extension PrismSettings {
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) {
            if let v = try? c.decodeIfPresent(T.self, forKey: key) { value = v }
        }
        read(.batteryLimit, &batteryLimit); read(.idleSleep, &idleSleep); read(.markLidHold, &markLidHold)
        read(.softwareOnly, &softwareOnly); read(.dimFloor, &dimFloor)
        read(.brightnessKeys, &brightnessKeys); read(.keySteps, &keySteps); read(.keysAllScreens, &keysAllScreens)
        read(.keySource, &keySource); read(.upKeyCombo, &upKeyCombo); read(.downKeyCombo, &downKeyCombo)
        // Up to 1.3.0 the keys defaulted to "Lid closed", so the monitor under the pointer didn't respond while the lid
        // was open. Settings saved before 1.3.1 (they have no keySource) that still hold that old default move to Always.
        if !c.contains(.keySource) && brightnessKeys == .lidClosed { brightnessKeys = .always }
        if upKeyCombo?.isAllowed == false { upKeyCombo = nil }
        if downKeyCombo?.isAllowed == false { downKeyCombo = nil }
        read(.showBrightnessHUD, &showBrightnessHUD); read(.hudPosition, &hudPosition)
        read(.panelStyle, &panelStyle); read(.barStyle, &barStyle); read(.matchStyles, &matchStyles)
        read(.checkForUpdates, &checkForUpdates); read(.showUpdateNotice, &showUpdateNotice); read(.autoInstallUpdates, &autoInstallUpdates)
        read(.icon, &icon); read(.showLevelInMenuBar, &showLevelInMenuBar); read(.shortcut, &shortcut)
        read(.showAppearance, &showAppearance); read(.showIPad, &showIPad); read(.showLidClosed, &showLidClosed)
        read(.showMonitorDetails, &showMonitorDetails); read(.showPercentages, &showPercentages)
        read(.openOnClickedScreen, &openOnClickedScreen)
        // Keep stored values inside the ranges the controls allow.
        batteryLimit = min(max(batteryLimit, Self.batteryRange.lowerBound), Self.batteryRange.upperBound)
        dimFloor = min(max(dimFloor, Self.floorRange.lowerBound), Self.floorRange.upperBound)
        if idleSleep < -1 { idleSleep = -1 }
        if !Self.stepChoices.contains(keySteps) { keySteps = Self.defaults.keySteps }
        if !Self.icons.contains(where: { $0.symbol == icon }) { icon = Self.defaults.icon }
    }
}

// MARK: - Keyboard shortcut

enum Shortcut: String, Codable, CaseIterable {
    case off, ctrlOptP, ctrlOptCmdP, ctrlOptD

    var label: String {
        switch self {
        case .off: return "Off"
        case .ctrlOptP: return "⌃⌥P"
        case .ctrlOptCmdP: return "⌃⌥⌘P"
        case .ctrlOptD: return "⌃⌥D"
        }
    }

    var combo: (key: Int, modifiers: Int)? {
        switch self {
        case .off: return nil
        case .ctrlOptP: return (kVK_ANSI_P, controlKey | optionKey)
        case .ctrlOptCmdP: return (kVK_ANSI_P, controlKey | optionKey | cmdKey)
        case .ctrlOptD: return (kVK_ANSI_D, controlKey | optionKey)
        }
    }

    init(from decoder: Decoder) throws {
        self = Shortcut(rawValue: (try? decoder.singleValueContainer().decode(String.self)) ?? "") ?? .off
    }
}

/// A system-wide shortcut that opens the panel. Uses the Carbon hot-key API, which needs no permission.
final class HotKey {
    static let shared = HotKey()
    var action: (() -> Void)?
    private var ref: EventHotKeyRef?
    private var handlerInstalled = false
    static let signature: OSType = 0x5072_736D   // "Prsm"
    /// False when another app already uses the combination.
    private(set) var available = true

    func register(_ shortcut: Shortcut) {
        if let ref { UnregisterEventHotKey(ref); self.ref = nil }
        available = true
        guard let combo = shortcut.combo else { return }
        if !handlerInstalled {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                // Only Prism's panel shortcut; the brightness keys have their own handler.
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                  MemoryLayout<EventHotKeyID>.size, nil, &id)
                guard id.signature == HotKey.signature else { return OSStatus(eventNotHandledErr) }
                DispatchQueue.main.async { HotKey.shared.action?() }
                return noErr
            }, 1, &spec, nil, nil)
            handlerInstalled = true
        }
        let id = EventHotKeyID(signature: Self.signature, id: 1)
        let status = RegisterEventHotKey(UInt32(combo.key), UInt32(combo.modifiers), id, GetApplicationEventTarget(), 0, &ref)
        available = status == noErr
    }
}

// MARK: - Menu bar icon

enum MenuBarIcon {
    /// The chosen symbol, with a small dot in the corner when `marked`.
    static func image(symbol: String, marked: Bool) -> NSImage {
        let base = NSImage(systemSymbolName: symbol, accessibilityDescription: "Prism display controls")
            ?? NSImage(systemSymbolName: "sun.max", accessibilityDescription: "Prism display controls")!
        guard marked else { base.isTemplate = true; return base }
        let s = base.size
        let size = NSSize(width: s.width + 3, height: max(s.height, 16))
        let image = NSImage(size: size, flipped: false) { _ in
            base.draw(in: NSRect(x: 0, y: size.height - s.height, width: s.width, height: s.height))
            let dot = NSRect(x: size.width - 7, y: 0, width: 7, height: 7)
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(ovalIn: dot.insetBy(dx: -1.5, dy: -1.5)).fill()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            NSColor.black.setFill()
            NSBezierPath(ovalIn: dot).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Prism display controls — keeping the Mac awake with the lid closed"
        return image
    }
}
