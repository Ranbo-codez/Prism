import AppKit

/// Light/Dark through SkyLight, the same switch Control Center flips.
enum DarkMode {
    private typealias Get = @convention(c) () -> Bool
    private typealias Set = @convention(c) (Bool) -> Void
    private static let handle = Private.load("SkyLight")
    private static let getFn = Private.symbol(handle, "SLSGetAppearanceThemeLegacy", as: Get.self)
    private static let setFn = Private.symbol(handle, "SLSSetAppearanceThemeLegacy", as: Set.self)

    static var isOn: Bool {
        if let getFn { return getFn() }
        return (CFPreferencesCopyAppValue("AppleInterfaceStyle" as CFString, kCFPreferencesAnyApplication) as? String) == "Dark"
    }

    static func set(_ on: Bool) {
        if let setFn { setFn(on); return }
        // Fallback: System Events (asks once for Automation permission).
        let script = "tell application \"System Events\" to tell appearance preferences to set dark mode to \(on)"
        NSAppleScript(source: script)?.executeAndReturnError(nil)
    }
}

/// Night Shift through CoreBrightness' CBBlueLightClient.
final class NightShift {
    static let shared = NightShift()
    private let client: NSObject?

    /// Layout of the status struct `{BBBi{{ii}{ii}}QB}` filled by -getBlueLightStatus:.
    private struct Status {
        var active: Bool = false
        var enabled: Bool = false
        var sunSchedulePermitted: Bool = false
        var mode: Int32 = 0
        var fromHour: Int32 = 0, fromMinute: Int32 = 0, toHour: Int32 = 0, toMinute: Int32 = 0
        var disableFlags: UInt64 = 0
        var available: Bool = false
        var spare: (UInt64, UInt64, UInt64, UInt64) = (0, 0, 0, 0)   // headroom in case the struct grows
    }

    private init() {
        _ = Private.load("CoreBrightness")
        client = Private.classNamed("CBBlueLightClient")?.init()
    }

    var isSupported: Bool {
        guard client != nil, let cls = NSClassFromString("CBBlueLightClient") as AnyObject? else { return false }
        let sel = NSSelectorFromString("supportsBlueLightReduction")
        guard cls.responds(to: sel) else { return true }
        typealias Fn = @convention(c) (AnyObject, Selector) -> Bool
        return unsafeBitCast(cls.method(for: sel), to: Fn.self)(cls, sel)
    }

    var isOn: Bool {
        guard let client else { return false }
        let sel = NSSelectorFromString("getBlueLightStatus:")
        guard client.responds(to: sel) else { return false }
        typealias Fn = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> Bool
        var status = Status()
        let ok = withUnsafeMutablePointer(to: &status) {
            unsafeBitCast(client.method(for: sel), to: Fn.self)(client, sel, UnsafeMutableRawPointer($0))
        }
        return ok && status.enabled
    }

    func set(_ on: Bool) { client?.privateSetBool("setEnabled:", on) }

    /// Warmth 0...1 (Night Shift's "More Warm" slider).
    var strength: Double {
        guard let client else { return 0.5 }
        let sel = NSSelectorFromString("getStrength:")
        guard client.responds(to: sel) else { return 0.5 }
        typealias Fn = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<Float>) -> Bool
        var value: Float = 0.5
        _ = unsafeBitCast(client.method(for: sel), to: Fn.self)(client, sel, &value)
        return Double(value)
    }

    func setStrength(_ value: Double) {
        guard let client else { return }
        let sel = NSSelectorFromString("setStrength:commit:")
        guard client.responds(to: sel) else { return }
        typealias Fn = @convention(c) (AnyObject, Selector, Float, Bool) -> Bool
        _ = unsafeBitCast(client.method(for: sel), to: Fn.self)(client, sel, Float(min(max(value, 0), 1)), true)
    }
}

/// True Tone through CoreBrightness' CBTrueToneClient.
final class TrueTone {
    static let shared = TrueTone()
    private let client: NSObject?

    private init() {
        _ = Private.load("CoreBrightness")
        client = Private.classNamed("CBTrueToneClient")?.init()
    }

    var isAvailable: Bool {
        guard let client else { return false }
        return (client.privateBool("supported") ?? false) && (client.privateBool("available") ?? false)
    }

    var isOn: Bool { client?.privateBool("enabled") ?? false }
    func set(_ on: Bool) { client?.privateSetBool("setEnabled:", on) }
}
