import AppKit
import ApplicationServices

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
        self = KeyControl(rawValue: (try? decoder.singleValueContainer().decode(String.self)) ?? "") ?? .lidClosed
    }
}

/// The brightness keys on any keyboard (F1 and F2 on Apple keyboards) for monitors macOS can't dim itself.
///
/// The keys reach apps in one of two forms, depending on the keyboard and macOS version: as key presses with
/// their own key codes (144 up, 145 down; a Magic Keyboard on macOS 27 sends these) or as "system-defined"
/// events (NX_KEYTYPE_BRIGHTNESS_UP / _DOWN). Prism watches for both with an event tap, which needs
/// Accessibility permission. The tap looks only at each key's code: when a press is a brightness key for a
/// monitor Prism dims, Prism takes it (so macOS doesn't act on it as well), changes that monitor's brightness
/// and shows its own brightness bar. Every other key goes on to macOS untouched, and nothing is recorded.
final class BrightnessKeys {
    static let shared = BrightnessKeys()

    /// The displays a press should change, or nil to leave the press to macOS. Called for every brightness key.
    var decide: (() -> [CGDirectDisplayID]?)?
    /// A key went down (or repeated) for these displays.
    var onPress: ((_ up: Bool, _ fine: Bool, _ targets: [CGDirectDisplayID]) -> Void)?
    var onStateChange: (() -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var retry: Timer?
    /// Presses Prism has taken (for the self-test).
    private(set) var taken = 0

    var isRunning: Bool { tap != nil }

    // NX_KEYTYPE_BRIGHTNESS_UP / _DOWN from IOKit's ev_keymap.h; NX_SYSDEFINED; NX_SUBTYPE_AUX_CONTROL_BUTTONS.
    static let upCode = 2, downCode = 3
    /// Virtual key codes of the brightness keys when they arrive as key presses.
    static let upKey: Int64 = 144, downKey: Int64 = 145
    static let systemDefined: UInt32 = 14
    static let auxControlButtons: Int16 = 8

    func setEnabled(_ on: Bool) {
        if on {
            guard !start() else { return }
            // Not allowed yet: try again quietly until Accessibility is turned on.
            if retry == nil {
                retry = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
                    guard let self, self.start() else { return }
                    self.retry?.invalidate(); self.retry = nil
                }
            }
        } else {
            retry?.invalidate(); retry = nil
            stop()
        }
    }

    @discardableResult
    private func start() -> Bool {
        if tap != nil { return true }
        guard AXIsProcessTrusted() else { return false }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: Self.eventMask,
                                           callback: brightnessKeyTap, userInfo: nil) else { return false }
        tap = port
        source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        onStateChange?()
        return true
    }

    private func stop() {
        guard let port = tap else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        CFMachPortInvalidate(port)
        tap = nil; source = nil
        onStateChange?()
    }

    /// System-defined events, key presses and key releases.
    static let eventMask = (CGEventMask(1) << CGEventMask(systemDefined))
        | (CGEventMask(1) << CGEventMask(CGEventType.keyDown.rawValue)) | (CGEventMask(1) << CGEventMask(CGEventType.keyUp.rawValue))

    /// Whether an event is a brightness key, and if so which way and whether it's the key going down.
    static func brightnessKey(_ type: CGEventType, _ event: CGEvent) -> (up: Bool, keyDown: Bool)? {
        if type == .keyDown || type == .keyUp {
            let key = event.getIntegerValueField(.keyboardEventKeycode)
            guard key == upKey || key == downKey else { return nil }
            return (key == upKey, type == .keyDown)
        }
        guard type.rawValue == systemDefined, let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == auxControlButtons else { return nil }
        let code = (ns.data1 & 0xFFFF_0000) >> 16
        guard code == upCode || code == downCode else { return nil }
        return (code == upCode, (ns.data1 & 0xFF00) >> 8 == 0xA)
    }

    fileprivate func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        }
        guard let key = Self.brightnessKey(type, event) else { return pass }
        // ⌥ alone opens Displays settings, as it always has. ⌥⇧ moves a quarter step, as on the built-in screen.
        let option = event.flags.contains(.maskAlternate), shift = event.flags.contains(.maskShift)
        if option && !shift { return pass }
        guard let targets = decide?(), !targets.isEmpty else { return pass }
        if key.keyDown {
            taken += 1
            let up = key.up, fine = option && shift
            DispatchQueue.main.async { [weak self] in self?.onPress?(up, fine, targets) }
        }
        return nil   // Take the key-up as well, so macOS never sees half a press.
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

    /// The decision for the screens connected right now.
    static func targets(model: Model, settings: PrismSettings) -> [CGDirectDisplayID]? {
        guard settings.brightnessKeys != .off else { return nil }
        let controllable = model.externals.filter { $0.mirrors == 0 }.map(\.id).filter {
            let m = ExternalBrightness.shared.method($0)
            return m == .ddc || m == .software
        }
        let native = Set(model.displays.map(\.id).filter { BuiltInBrightness.get($0) != nil })
        return decide(Context(mode: settings.brightnessKeys, builtInActive: builtInActive(), pointer: displayUnderPointer(),
                              controllable: controllable, native: native, allScreens: settings.keysAllScreens))
    }

    /// What a brightness key does: each monitor glides one step, and the bar follows the level as it moves.
    /// Quick presses (or a held key) step on from where the glide is heading, so none is lost.
    static func respond(up: Bool, fine: Bool, targets: [CGDirectDisplayID], model: Model, settings: PrismSettings) {
        guard let firstTarget = targets.first else { return }
        let glide = BrightnessGlide.shared
        let pointer = displayUnderPointer()
        let shown = targets.first { $0 == pointer } ?? firstTarget
        let showBar = settings.showBrightnessHUD
        for id in targets {
            let current = ExternalBrightness.shared.value(id)
            let level = step(from: glide.target(id) ?? current, up: up, steps: settings.keySteps, fine: fine)
            glide.go(id, from: current, to: level) { v in
                model.setExternalBrightness(id, v)
                if showBar && id == shown { BrightnessHUD.shared.setLevel(v) }
            }
        }
        if showBar {
            BrightnessHUD.shared.show(level: ExternalBrightness.shared.value(shown), on: shown, position: settings.hudPosition)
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

private func brightnessKeyTap(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, info: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    BrightnessKeys.shared.handle(type, event)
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
