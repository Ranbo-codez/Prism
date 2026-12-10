import AppKit
import Carbon

/// When Prism takes over the brightness keys (Options › Advanced).
enum KeyControl: String, Codable, CaseIterable {
    case off, lidClosed, always

    var label: String {
        switch self {
        case .off: return "Off"
        case .lidClosed: return "Lid closed"
        case .always: return "Always"
        }
    }

    init(from decoder: Decoder) throws {
        self = KeyControl(rawValue: (try? decoder.singleValueContainer().decode(String.self)) ?? "") ?? .always
    }
}

/// Which two keys change a monitor's brightness.
enum KeySource: String, Codable, CaseIterable {
    /// The keyboard's own brightness keys (F1 and F2 on Apple keyboards).
    case brightness
    /// Two keys the person picks.
    case custom

    var label: String { self == .brightness ? "Brightness keys" : "Your own keys" }

    init(from decoder: Decoder) throws {
        self = KeySource(rawValue: (try? decoder.singleValueContainer().decode(String.self)) ?? "") ?? .brightness
    }
}

/// A key and its modifiers, as macOS's hot-key API takes them, with how to show it.
struct KeyCombo: Codable, Equatable, Hashable {
    var key: UInt32
    /// Carbon modifier bits: cmdKey, shiftKey, optionKey, controlKey.
    var modifiers: UInt32
    var label: String

    static let functionKeys: [UInt16: String] = [
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10",
        103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]
    static let named: [UInt16: String] = [
        126: "↑", 125: "↓", 123: "←", 124: "→", 36: "↩", 76: "⌤", 49: "Space", 48: "⇥", 51: "⌫", 117: "⌦",
        116: "Page Up", 121: "Page Down", 115: "Home", 119: "End", 27: "-", 24: "=", 33: "[", 30: "]",
    ]
    static let escape: UInt16 = 53

    /// The combination a key press makes.
    init(event: NSEvent) {
        let f = event.modifierFlags
        var mods: UInt32 = 0, symbols = ""
        if f.contains(.control) { mods |= UInt32(controlKey); symbols += "⌃" }
        if f.contains(.option) { mods |= UInt32(optionKey); symbols += "⌥" }
        if f.contains(.shift) { mods |= UInt32(shiftKey); symbols += "⇧" }
        if f.contains(.command) { mods |= UInt32(cmdKey); symbols += "⌘" }
        let code = event.keyCode
        let name = Self.functionKeys[code] ?? Self.named[code]
            ?? event.charactersIgnoringModifiers?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().nilIfEmpty
            ?? "Key \(code)"
        self.init(key: UInt32(code), modifiers: mods, label: symbols + name)
    }

    init(key: UInt32, modifiers: UInt32, label: String) {
        self.key = key; self.modifiers = modifiers; self.label = label
    }

    var isFunctionKey: Bool { Self.functionKeys[UInt16(key)] != nil }

    /// A key on its own would stop working everywhere else while Prism has it, so ordinary keys need ⌃, ⌥ or ⌘.
    /// Function keys (F1 to F20) can be used alone.
    var isAllowed: Bool {
        isFunctionKey || modifiers & UInt32(controlKey | optionKey | cmdKey) != 0
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// macOS's own shortcuts for the brightness keys. While Prism has the keys for a monitor, it switches these off,
/// so the Mac's own screen doesn't dim at the same time, and it switches them back on the moment it lets go.
/// This is the same switch as System Settings › Keyboard › Keyboard Shortcuts, made for this login only:
/// nothing is written to your settings. Prism notes what it switched off, so a crash is put right at next launch.
enum SystemBrightnessShortcuts {
    private typealias GetValue = @convention(c) (Int32, UnsafeMutablePointer<UInt16>?, UnsafeMutablePointer<UInt16>?, UnsafeMutablePointer<UInt64>?) -> Int32
    private typealias IsEnabled = @convention(c) (Int32) -> Bool
    private typealias SetEnabled = @convention(c) (Int32, Bool) -> Int32
    private static let sky = Private.load("SkyLight")
    private static let getValue = Private.symbol(sky, "CGSGetSymbolicHotKeyValue", as: GetValue.self)
    private static let isEnabled = Private.symbol(sky, "CGSIsSymbolicHotKeyEnabled", as: IsEnabled.self)
    private static let setEnabled = Private.symbol(sky, "CGSSetSymbolicHotKeyEnabled", as: SetEnabled.self)
    static let pausedKey = "keys.pausedShortcuts"

    /// The keys macOS dims and brightens screens with, as (dimmer, brighter): key codes 145 / 144 (the brightness
    /// keys of a Magic Keyboard on macOS 27), and F14 / F15 (Scroll Lock and Pause on many PC keyboards).
    static let keyPairs: [(down: UInt32, up: UInt32)] = [(145, 144), (107, 113)]

    /// macOS's shortcuts for those keys with fn, alone or with ⌥⇧ (quarter steps). ⌥ alone (Displays settings)
    /// and the others are left alone.
    private static let shortcuts: [(id: Int32, key: UInt32, plain: Bool)] = {
        guard let getValue else { return [] }
        let keys = Set(keyPairs.flatMap { [$0.down, $0.up] })
        let fn: UInt64 = 0x80_0000, optionShift: UInt64 = 0x8_0000 | 0x2_0000
        return (Int32(0)..<Int32(512)).compactMap { id in
            var ch: UInt16 = 0, key: UInt16 = 0, mods: UInt64 = 0
            guard getValue(id, &ch, &key, &mods) == 0, keys.contains(UInt32(key)), mods & fn != 0 else { return nil }
            let rest = mods & ~fn
            return rest == 0 || rest == optionShift ? (id, UInt32(key), rest == 0) : nil
        }
    }()

    static var ids: [Int32] { shortcuts.map(\.id) }
    static func ids(for keys: Set<UInt32>) -> [Int32] { shortcuts.filter { keys.contains($0.key) }.map(\.id) }

    static var available: Bool { isEnabled != nil && setEnabled != nil && !shortcuts.isEmpty }

    static func enabled(_ id: Int32) -> Bool { isEnabled?(id) ?? true }

    /// Whether macOS itself changes brightness with this key: its shortcut is on (or Prism has paused it).
    /// If someone switched it off to use the key for something else, Prism leaves the key alone too.
    static func macOSUses(_ key: UInt32) -> Bool {
        let paused = Set(UserDefaults.standard.array(forKey: pausedKey) as? [Int] ?? [])
        return shortcuts.contains { $0.key == key && $0.plain && (enabled($0.id) || paused.contains(Int($0.id))) }
    }

    /// Pauses macOS's shortcuts for these keys, for as long as Prism holds them.
    static func pause(keys: Set<UInt32>) {
        guard available, let isEnabled, let setEnabled else { return }
        var paused = Set(UserDefaults.standard.array(forKey: pausedKey) as? [Int] ?? [])
        for id in ids(for: keys) where isEnabled(id) {
            _ = setEnabled(id, false)
            paused.insert(Int(id))
        }
        UserDefaults.standard.set(paused.sorted(), forKey: pausedKey)
    }

    /// Switches back on what Prism switched off (and nothing else).
    static func resume() {
        guard let list = UserDefaults.standard.array(forKey: pausedKey) as? [Int] else { return }
        for id in list { _ = setEnabled?(Int32(id), true) }
        UserDefaults.standard.removeObject(forKey: pausedKey)
    }
}

/// Brightness keys for monitors macOS can't dim itself.
///
/// Keyboards send the brightness keys in one of two ways. Some send them as key codes 144 / 145 (a Magic Keyboard
/// with the lid closed); for those, Prism uses macOS's hot-key API, which hands it exactly those keys. Others send
/// them as "special key" events, the way volume and media keys arrive. Only an event tap
/// can take those from macOS, and it needs Accessibility. Prism's tap asks for special-key events only, never key
/// presses, so it never sees typing, and it exists only while Prism holds the keys.
///
/// Prism uses macOS's hot-key API, the one apps use for global shortcuts: it tells macOS the two keys it wants
/// (the brightness keys, or two keys you choose), and macOS hands Prism those keys and nothing else. Prism never
/// sees any other key, so it needs no permission for this.
///
/// It only asks for the keys when a press is for a monitor it dims: the pointer is on one, or the lid is closed.
/// Then (for the brightness keys) it also pauses macOS's own brightness shortcuts so the Mac's screen doesn't dim
/// too. When the pointer moves to the Mac's own screen or an Apple display, Prism lets go of the keys and macOS
/// handles them as usual.
final class BrightnessKeys {
    static let shared = BrightnessKeys()

    /// The displays a press should change, or nil to leave the press to macOS.
    var decide: (() -> [CGDirectDisplayID]?)?
    /// Every screen, for a press with ⇧ held, or nil when there's no monitor for Prism to change.
    var everyScreen: (() -> [CGDirectDisplayID]?)?
    /// A key went down (or repeated while held) for these displays.
    var onPress: ((_ up: Bool, _ fine: Bool, _ targets: [CGDirectDisplayID]) -> Void)?
    var onStateChange: (() -> Void)?

    static let upKey: UInt32 = 144, downKey: UInt32 = 145
    /// "PrKy": marks Prism's brightness hot keys apart from its panel shortcut.
    static let signature: OSType = 0x5072_4B79

    /// `every`: the key with ⇧ held, which changes every screen at once.
    struct Binding: Equatable { let key: UInt32; let modifiers: UInt32; let up: Bool; let fine: Bool; var every = false }

    /// How much of the keys Prism holds: none, only ⇧ + the keys (the pointer is on a screen macOS dims), or all.
    private enum Hold { case none, everyScreen, all }
    private var hold = Hold.none

    private(set) var isEnabled = false
    /// Prism holds the keys right now.
    var isArmed: Bool { hold == .all }
    /// Prism holds ⇧ + the keys, for every screen at once (it does whenever it holds the keys at all).
    var holdsEveryScreenKeys: Bool { hold != .none }
    /// The chosen keys are already used by another app.
    private(set) var conflict = false
    /// Presses Prism has taken (for the self-test).
    private(set) var taken = 0
    /// While a key is being recorded in Settings, Prism lets go of its keys.
    var isSuspended = false { didSet { update() } }

    // NX_SYSDEFINED, NX_SUBTYPE_AUX_CONTROL_BUTTONS and NX_KEYTYPE_BRIGHTNESS_UP / _DOWN (IOKit's ev_keymap.h).
    static let systemDefined: UInt32 = 14
    static let auxControlButtons: Int16 = 8
    static let upCode = 2, downCode = 3
    /// What Prism's tap asks macOS for: special-key events and nothing else (no key presses).
    static let specialKeysMask = CGEventMask(1) << CGEventMask(systemDefined)
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    /// Prism is watching special keys right now.
    var isWatchingSpecialKeys: Bool { tap != nil }

    private var source = KeySource.brightness
    private var custom: (up: KeyCombo, down: KeyCombo)?
    private var refs: [EventHotKeyRef] = []
    /// The keys as they were when Prism took them; a hot key's number is its place in this list.
    private var armedBindings: [Binding] = []
    private var handler: EventHandlerRef?
    private var globalMonitor: Any?, localMonitor: Any?
    private var safetyTimer: Timer?
    private var lastPointer: CGDirectDisplayID?
    private var repeatTimer: Timer?

    var bindings: [Binding] {
        switch source {
        case .brightness:
            // Key codes 144 / 145 always; F14 / F15 when macOS itself uses them for brightness.
            let fine = UInt32(optionKey | shiftKey), shift = UInt32(shiftKey)
            return SystemBrightnessShortcuts.keyPairs.filter { pair in
                pair.up == Self.upKey || SystemBrightnessShortcuts.macOSUses(pair.down) || SystemBrightnessShortcuts.macOSUses(pair.up)
            }.flatMap { pair in
                [Binding(key: pair.up, modifiers: 0, up: true, fine: false),
                 Binding(key: pair.down, modifiers: 0, up: false, fine: false),
                 Binding(key: pair.up, modifiers: fine, up: true, fine: true),
                 Binding(key: pair.down, modifiers: fine, up: false, fine: true),
                 Binding(key: pair.up, modifiers: shift, up: true, fine: false, every: true),
                 Binding(key: pair.down, modifiers: shift, up: false, fine: false, every: true)]
            }
        case .custom:
            guard let custom else { return [] }
            var list = [Binding(key: custom.up.key, modifiers: custom.up.modifiers, up: true, fine: false),
                        Binding(key: custom.down.key, modifiers: custom.down.modifiers, up: false, fine: false)]
            // With ⇧ added, unless a key already has ⇧ in it.
            for (combo, up) in [(custom.up, true), (custom.down, false)] where combo.modifiers & UInt32(shiftKey) == 0 {
                list.append(Binding(key: combo.key, modifiers: combo.modifiers | UInt32(shiftKey), up: up, fine: false, every: true))
            }
            return list
        }
    }

    /// Applies the settings: whether the keys are used at all, and which two keys.
    func configure(enabled: Bool, source: KeySource, up: KeyCombo?, down: KeyCombo?) {
        let newCustom: (up: KeyCombo, down: KeyCombo)? = (up != nil && down != nil) ? (up!, down!) : nil
        if source != self.source || newCustom?.up != custom?.up || newCustom?.down != custom?.down { disarm() }
        self.source = source
        custom = newCustom
        conflict = false
        isEnabled = enabled
        if enabled { watchPointer() } else { stopWatchingPointer(); disarm() }
        update()
        onStateChange?()
    }

    /// Takes or lets go of the keys for where the pointer is now, the lid, and the screens connected.
    func update() {
        guard isEnabled, !isSuspended, !bindings.isEmpty else { disarm(); return }
        var want = Hold.none
        if let targets = decide?(), !targets.isEmpty,
           // If macOS's own shortcuts can't be paused, its screen would dim along with the monitor: leave the keys to it.
           !(source == .brightness && !SystemBrightnessShortcuts.available && Self.builtInActive()) {
            want = .all
        } else if let every = everyScreen?(), !every.isEmpty {
            want = .everyScreen
        }
        if want != hold {
            disarm()
            if want != .none { arm(want) }
        }
        // Accessibility may have been allowed since the keys were taken.
        if hold != .none && source == .brightness && tap == nil { startTap() }
    }

    private func arm(_ level: Hold) {
        installHandler()
        var failed = false
        // With the pointer on a screen macOS dims, only ⇧ + the keys: a plain press stays with macOS.
        armedBindings = level == .all ? bindings : bindings.filter(\.every)
        var held = Set<UInt32>()
        for (i, b) in armedBindings.enumerated() {
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(b.key, b.modifiers, EventHotKeyID(signature: Self.signature, id: UInt32(i)),
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                refs.append(ref)
                if !b.every { held.insert(b.key) }
            } else if !b.every {
                failed = true   // a ⇧ version another app uses is simply left to it
            }
        }
        if failed && source == .custom {
            unregister()
            if !conflict { conflict = true; onStateChange?() }
            return
        }
        // Only for keys Prism actually got: if another app holds F14, macOS keeps its F14 shortcut.
        // macOS has no ⇧-only brightness shortcut, so holding just ⇧ + the keys pauses nothing.
        if level == .all && source == .brightness { SystemBrightnessShortcuts.pause(keys: held) }
        hold = level
        if source == .brightness { startTap() }
        onStateChange?()
    }

    /// Lets go of the keys and switches macOS's own brightness shortcuts back on.
    func disarm() {
        stopRepeat()
        unregister()
        stopTap()
        SystemBrightnessShortcuts.resume()
        guard hold != .none else { return }
        hold = .none
        onStateChange?()
    }

    private func targets(every: Bool) -> [CGDirectDisplayID]? { every ? everyScreen?() : decide?() }

    private func unregister() {
        for r in refs { UnregisterEventHotKey(r) }
        refs.removeAll()
    }

    private func installHandler() {
        guard handler == nil else { return }
        var specs = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard id.signature == BrightnessKeys.signature else { return OSStatus(eventNotHandledErr) }
            let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            BrightnessKeys.shared.hotKey(Int(id.id), pressed: pressed)
            return noErr
        }, 2, &specs, nil, &handler)
    }

    private func hotKey(_ index: Int, pressed: Bool) {
        let all = armedBindings
        guard index < all.count else { return }
        let b = all[index]
        guard pressed else { stopRepeat(); return }
        guard let targets = targets(every: b.every), !targets.isEmpty else { update(); return }
        taken += 1
        onPress?(b.up, b.fine, targets)
        startRepeat(b)
    }

    /// macOS doesn't repeat hot keys, so a held key repeats here, at the keyboard's own repeat speed.
    private func startRepeat(_ b: Binding) {
        stopRepeat()
        let delay = min(max(NSEvent.keyRepeatDelay, 0.15), 1)
        let interval = min(max(NSEvent.keyRepeatInterval, 0.03), 0.2)
        let first = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            guard let self else { return }
            let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
                guard let self else { return }
                // Stop if the key isn't down any more (in case its release went astray).
                guard CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(b.key)),
                      let targets = self.targets(every: b.every), !targets.isEmpty else { self.stopRepeat(); return }
                self.onPress?(b.up, b.fine, targets)
            }
            RunLoop.main.add(t, forMode: .common)
            self.repeatTimer = t
        }
        RunLoop.main.add(first, forMode: .common)
        repeatTimer = first
    }

    private func stopRepeat() {
        repeatTimer?.invalidate()
        repeatTimer = nil
    }

    // MARK: Special keys

    private func startTap() {
        guard tap == nil, AXIsProcessTrusted() else { return }
        // At the HID level, the earliest point an app can see an event, so macOS doesn't act on it first.
        guard let port = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: Self.specialKeysMask, callback: specialKeyTap, userInfo: nil) else { return }
        tap = port
        tapSource = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), tapSource, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    private func stopTap() {
        guard let port = tap else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        CFMachPortInvalidate(port)
        tap = nil; tapSource = nil
    }

    /// Whether a special-key event is a brightness key, which way, and whether it's the key going down.
    static func specialBrightnessKey(_ event: CGEvent) -> (up: Bool, keyDown: Bool)? {
        guard let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == auxControlButtons else { return nil }
        let code = (ns.data1 & 0xFFFF_0000) >> 16
        guard code == upCode || code == downCode else { return nil }
        return (code == upCode, (ns.data1 & 0xFF00) >> 8 == 0xA)
    }

    fileprivate func handleSpecial(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        }
        // Volume, media and every other special key go straight on.
        guard type.rawValue == Self.systemDefined, hold != .none, let key = Self.specialBrightnessKey(event) else { return pass }
        // ⌥ alone opens Displays settings, as it always has. ⌥⇧ moves a quarter step. ⇧ alone changes every screen.
        let flags = event.flags
        let option = flags.contains(.maskAlternate), shift = flags.contains(.maskShift)
        let every = shift && !option && !flags.contains(.maskControl) && !flags.contains(.maskCommand)
        if option && !shift { return pass }
        // With the pointer on a screen macOS dims, Prism takes only ⇧ presses.
        if !every && hold != .all { return pass }
        if key.keyDown {   // macOS repeats these itself while the key is held
            taken += 1
            let up = key.up, fine = option && shift
            DispatchQueue.main.async { [weak self] in
                guard let self, let targets = self.targets(every: every), !targets.isEmpty else { return }
                self.onPress?(up, fine, targets)
            }
        }
        return nil   // the key-up too, so macOS never sees half a press
    }

    // MARK: Following the pointer

    /// Moving the pointer onto another screen re-decides at once; a slow timer catches anything else (a monitor
    /// that finished its brightness check, the lid, a screen going to sleep).
    private func watchPointer() {
        if globalMonitor == nil {
            let kinds: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: kinds) { [weak self] _ in self?.pointerMoved() }
            localMonitor = NSEvent.addLocalMonitorForEvents(matching: kinds) { [weak self] e in self?.pointerMoved(); return e }
        }
        if safetyTimer == nil {
            let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.update() }
            t.tolerance = 0.5
            RunLoop.main.add(t, forMode: .common)
            safetyTimer = t
        }
    }

    private func stopWatchingPointer() {
        if let m = globalMonitor { NSEvent.removeMonitor(m) }
        if let m = localMonitor { NSEvent.removeMonitor(m) }
        globalMonitor = nil; localMonitor = nil
        safetyTimer?.invalidate(); safetyTimer = nil
    }

    private func pointerMoved() {
        let p = Self.displayUnderPointer()
        guard p != lastPointer else { return }
        lastPointer = p
        update()
    }

    // MARK: Which monitor a press is for

    struct Context {
        var mode: KeyControl
        /// The Mac's own screen is lit (the lid is open and it isn't mirrored away or asleep).
        var builtInActive: Bool
        var pointer: CGDirectDisplayID?
        /// Monitors Prism dims, in display order.
        var controllable: [CGDirectDisplayID]
        /// Screens macOS dims by itself: the built-in screen and Apple displays.
        var native: Set<CGDirectDisplayID>
        var allScreens: Bool
    }

    static func decide(_ c: Context) -> [CGDirectDisplayID]? {
        guard c.mode != .off, let first = c.controllable.first else { return nil }
        if c.mode == .lidClosed && c.builtInActive { return nil }
        if let p = c.pointer, c.native.contains(p) { return nil }
        if c.allScreens { return c.controllable }
        if let p = c.pointer, c.controllable.contains(p) { return [p] }
        // The pointer is on a screen nobody dims here (an iPad, AirPlay, a monitor still being checked).
        if c.builtInActive { return nil }
        return [first]
    }

    /// ⇧ + a key: every screen at once, the Mac's own and Apple displays included, wherever the pointer is.
    /// Only when there's a monitor for Prism to change; otherwise the press is macOS's as usual.
    static func everyScreen(_ c: Context) -> [CGDirectDisplayID]? {
        guard c.mode != .off, !c.controllable.isEmpty else { return nil }
        return c.controllable + c.native.sorted()
    }

    /// Monitors Prism dims, in display order.
    static func controllable(model: Model) -> [CGDirectDisplayID] {
        model.externals.filter { $0.mirrors == 0 }.map(\.id).filter {
            let m = ExternalBrightness.shared.method($0)
            return m == .ddc || m == .software
        }
    }

    static func context(model: Model, settings: PrismSettings) -> Context {
        let controllable = controllable(model: model)
        let native = Set(model.displays.map(\.id).filter { !controllable.contains($0) && BuiltInBrightness.get($0) != nil })
        return Context(mode: settings.brightnessKeys, builtInActive: builtInActive(), pointer: displayUnderPointer(),
                       controllable: controllable, native: native, allScreens: settings.keysAllScreens)
    }

    /// The decision for the screens connected right now.
    static func targets(model: Model, settings: PrismSettings) -> [CGDirectDisplayID]? {
        guard settings.brightnessKeys != .off else { return nil }
        return decide(context(model: model, settings: settings))
    }

    static func everyScreen(model: Model, settings: PrismSettings) -> [CGDirectDisplayID]? {
        guard settings.brightnessKeys != .off else { return nil }
        return everyScreen(context(model: model, settings: settings))
    }

    /// What a brightness key does: each monitor glides one step, and the bar follows the level as it moves.
    /// Quick presses (or a held key) step on from where the glide is heading, so none is lost.
    static func respond(up: Bool, fine: Bool, targets: [CGDirectDisplayID], model: Model, settings: PrismSettings) {
        guard let firstTarget = targets.first else { return }
        let glide = BrightnessGlide.shared
        let pointer = displayUnderPointer()
        let shown = targets.first { $0 == pointer } ?? firstTarget
        let showBar = settings.showBrightnessHUD
        let monitors = Set(controllable(model: model))
        // With ⇧, the Mac's own screen and Apple displays are in the list too: macOS's own brightness control sets them.
        let native = targets.filter { !monitors.contains($0) && BuiltInBrightness.get($0) != nil }
        for id in targets {
            if monitors.contains(id) {
                // A monitor set to follow the Mac's screen follows it, rather than stepping as well.
                if !native.isEmpty && ExternalBrightness.shared.followRatio[id] != nil { continue }
                let current = ExternalBrightness.shared.value(id)
                let level = step(from: glide.target(id) ?? current, up: up, steps: settings.keySteps, fine: fine)
                glide.go(id, from: current, to: level) { v in
                    model.setExternalBrightness(id, v)
                    if showBar && id == shown { BrightnessHUD.shared.setLevel(v) }
                }
            } else if native.contains(id), let current = BuiltInBrightness.get(id) {
                let level = step(from: glide.target(id) ?? current, up: up, steps: settings.keySteps, fine: fine)
                glide.go(id, from: current, to: level) { v in
                    BuiltInBrightness.set(id, v)
                    if showBar && id == shown { BrightnessHUD.shared.setLevel(v) }
                }
            }
        }
        if showBar {
            let level = monitors.contains(shown) ? ExternalBrightness.shared.value(shown) : (BuiltInBrightness.get(shown) ?? 0)
            BrightnessHUD.shared.show(level: level, on: shown, position: settings.hudPosition)
        }
    }

    /// The next level for one press: `steps` presses go from off to full; ⌥⇧ moves a quarter of a step.
    /// Like macOS, a level between steps moves to the next step in the direction pressed.
    static func step(from value: Double, up: Bool, steps: Int, fine: Bool) -> Double {
        let unit = 1 / Double(max(steps, 1) * (fine ? 4 : 1))
        let index = value / unit
        let next = up ? (index + 0.001).rounded(.down) + 1 : (index - 0.001).rounded(.up) - 1
        return min(max(next * unit, 0), 1)
    }

    static func builtInActive() -> Bool {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &ids, &count) == .success else { return false }
        return ids.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) != 0 && CGDisplayIsAsleep($0) == 0 }
    }

    static func displayUnderPointer() -> CGDirectDisplayID? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }.flatMap(screenID)
    }

    static func screenID(_ screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

private func specialKeyTap(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, info: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    BrightnessKeys.shared.handleSpecial(type, event)
}

/// Glides a monitor's brightness to each new level instead of jumping, as macOS does with its own screens.
/// A new target while a glide is running just redirects it, so fast presses and held keys stay one fluid change.
final class BrightnessGlide {
    static let shared = BrightnessGlide()
    /// How quickly a glide closes on its target: about 95% of the way after three of these (one step ≈ 0.17 s).
    static let timeConstant = 0.05

    private var levels: [CGDirectDisplayID: Double] = [:]
    private var targets: [CGDirectDisplayID: Double] = [:]
    private var appliers: [CGDirectDisplayID: (Double) -> Void] = [:]
    private var timer: Timer?
    private var last = Date()

    var isGliding: Bool { !targets.isEmpty }
    func target(_ id: CGDirectDisplayID) -> Double? { targets[id] }

    func go(_ id: CGDirectDisplayID, from current: Double, to target: Double, apply: @escaping (Double) -> Void) {
        if targets[id] == nil { levels[id] = current }
        targets[id] = target
        appliers[id] = apply
        guard timer == nil else { return }
        last = Date()
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = Date()
        let dt = min(now.timeIntervalSince(last), 0.05)
        last = now
        let k = 1 - exp(-dt / Self.timeConstant)
        for (id, target) in targets {
            var v = levels[id] ?? target
            v += (target - v) * k
            if abs(target - v) < 0.0015 { v = target }
            levels[id] = v
            appliers[id]?(v)
            if v == target { targets[id] = nil; levels[id] = nil; appliers[id] = nil }
        }
        if targets.isEmpty { timer?.invalidate(); timer = nil }
    }
}
