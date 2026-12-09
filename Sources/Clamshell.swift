import AppKit
import IOKit
import IOKit.ps
import IOKit.pwr_mgt

/// Keeps the Mac running with the lid closed on battery while an external display is connected.
///
/// macOS has no switch for that: on battery, closing the lid always sleeps unless system sleep is
/// disabled outright (`pmset -a disablesleep 1`, which needs root). Prism therefore installs, with
/// your password once, a sudoers rule that allows exactly `pmset -a disablesleep 0|1` and nothing else,
/// and only holds sleep off while it is actually needed:
///   • only while an external display is connected (unplug it and the hold is dropped; if the lid
///     is closed at that moment the Mac is put to sleep, so it can't stay awake in a bag),
///   • never at or below the battery limit (10% unless changed in Options › Advanced),
///   • and it still sleeps after the normal idle time, like macOS would (or the time chosen in Advanced).
final class ClamshellKeeper {
    static let shared = ClamshellKeeper()
    static let sudoersPath = "/etc/sudoers.d/prism-clamshell"
    /// Set from Prism's settings, a few seconds after the slider stops moving (see AppDelegate).
    var batteryLimit = PrismSettings.current.batteryLimit
    var idleSleep = PrismSettings.current.idleSleep

    enum Status: Equatable { case off, needsSetup, waitingForDisplay, lowBattery, active, heldByOther, sleeping, refused }

    private let defaults = UserDefaults.standard
    private(set) var status: Status = .off
    private var idleSleepPending = false
    private var timer: Timer?
    private var cachedSleepMinutes: (value: Int, at: Date)?
    var onChange: (() -> Void)?

    var enabled: Bool {
        get { defaults.bool(forKey: "clamshell.enabled") }
        set { defaults.set(newValue, forKey: "clamshell.enabled"); evaluate() }
    }

    /// True while the current `SleepDisabled` hold is one Prism set.
    private(set) var weEngaged: Bool {
        get { defaults.bool(forKey: "clamshell.engaged") }
        set { defaults.set(newValue, forKey: "clamshell.engaged") }
    }

    var helperInstalled: Bool { FileManager.default.fileExists(atPath: Self.sudoersPath) }

    // MARK: System readings

    private static func rootDomainBool(_ key: String) -> Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        let value = IORegistryEntryCreateCFProperty(root, key as CFString, nil, 0)?.takeRetainedValue()
        return (value as? Bool) ?? ((value as? NSNumber)?.boolValue ?? false)
    }

    static var sleepDisabled: Bool { rootDomainBool("SleepDisabled") }
    static var lidClosed: Bool { rootDomainBool("AppleClamshellState") }

    static func power() -> (onAC: Bool, percent: Int?) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return (true, nil) }
        let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?
        let onAC = type == kIOPMACPowerKey
        var percent: Int?
        if let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] {
            for source in list {
                guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                      (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType,
                      let cur = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0
                else { continue }
                percent = Int((Double(cur) / Double(max) * 100).rounded())
            }
        }
        return (onAC, percent)
    }

    static func externalDisplayConnected() -> Bool {
        DisplayCatalog.shared.onlineDisplays().contains { $0.isPhysicalExternal }
    }

    // MARK: Evaluation

    func start() {
        // A hold left over from a crash is re-evaluated (and dropped if no longer wanted).
        evaluate()
        let source = IOPSNotificationCreateRunLoopSource({ _ in
            DispatchQueue.main.async { ClamshellKeeper.shared.evaluate() }
        }, nil).takeRetainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.idleSleepPending = false
            self?.evaluate()
        }
    }

    /// On battery at or below the limit. An unknown charge counts as full, as before.
    static func isLow(onAC: Bool, percent: Int?, limit: Int) -> Bool { !onAC && (percent ?? 100) <= limit }

    /// Whether Prism should be holding sleep off right now.
    static func shouldHold(enabled: Bool, helper: Bool, external: Bool, onAC: Bool, percent: Int?, limit: Int, idlePending: Bool) -> Bool {
        enabled && helper && external && !isLow(onAC: onAC, percent: percent, limit: limit) && !idlePending
    }

    /// Minutes without input before Prism sleeps the Mac: the chosen value, or macOS's own (-1). 0 = never.
    static func idleMinutes(choice: Int, system: Int) -> Int { choice < 0 ? system : choice }

    func evaluate() {
        let external = Self.externalDisplayConnected()
        let (onAC, percent) = Self.power()
        let low = Self.isLow(onAC: onAC, percent: percent, limit: batteryLimit)
        let want = Self.shouldHold(enabled: enabled, helper: helperInstalled, external: external, onAC: onAC,
                                   percent: percent, limit: batteryLimit, idlePending: idleSleepPending)
        let held = Self.sleepDisabled

        if want && !held {
            if setSleepDisabled(true) { weEngaged = true }
        } else if want && held && !weEngaged {
            // Someone else (e.g. `sudo pmset -a disablesleep 1` by hand) already holds it: leave it alone.
        } else if !want && weEngaged {
            setSleepDisabled(false)
            weEngaged = false
            if Self.lidClosed && (!external || low) { sleepNow() }
        }

        let newStatus: Status
        if idleSleepPending { newStatus = .sleeping }
        else if !enabled { newStatus = .off }
        else if !helperInstalled { newStatus = .needsSetup }
        else if !external { newStatus = .waitingForDisplay }
        else if low { newStatus = .lowBattery }
        else if Self.sleepDisabled { newStatus = weEngaged ? .active : .heldByOther }
        else { newStatus = .refused }   // the rule exists but sudo refused it
        if newStatus != status { status = newStatus; onChange?() }

        if weEngaged && timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.tick() }
        } else if !weEngaged, let t = timer {
            t.invalidate(); timer = nil
        }
    }

    /// While the hold is on, macOS can't idle-sleep, so Prism does it the way macOS would:
    /// after the "Turn display off / sleep" time with no input and no app asking to stay awake.
    private func tick() {
        evaluate()
        guard weEngaged, !idleSleepPending else { return }
        let minutes = Self.idleMinutes(choice: idleSleep, system: idleSleep < 0 ? systemSleepMinutes() : 0)
        guard minutes > 0 else { return }   // 0 = never (the battery limit still applies)
        let anyInput = CGEventType(rawValue: ~0)!
        let idle = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: anyInput)
        guard idle >= Double(minutes * 60) else { return }
        var status: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsStatus(&status) == kIOReturnSuccess,
              let dict = status?.takeRetainedValue() as? [String: Int] else { return }
        if (dict["PreventUserIdleSystemSleep"] ?? 0) > 0 || (dict["PreventSystemSleep"] ?? 0) > 0 { return }
        idleSleepPending = true
        setSleepDisabled(false)
        weEngaged = false
        sleepNow()
        // If something stops the sleep, try again later rather than staying unprotected.
        DispatchQueue.main.asyncAfter(deadline: .now() + 90) { [weak self] in
            guard let self, self.idleSleepPending else { return }
            self.idleSleepPending = false
            self.evaluate()
        }
    }

    /// The system sleep timer for the current power source, from `pmset -g`.
    func systemSleepMinutes() -> Int {
        if let c = cachedSleepMinutes, Date().timeIntervalSince(c.at) < 300 { return c.value }
        let out = Self.run("/usr/bin/pmset", ["-g"]).output
        var minutes = 0
        for line in out.split(separator: "\n") {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            if parts.count >= 2, parts[0] == "sleep", let m = Int(parts[1]) { minutes = m; break }
        }
        cachedSleepMinutes = (minutes, Date())
        return minutes
    }

    // MARK: Actions

    @discardableResult
    private func setSleepDisabled(_ on: Bool) -> Bool {
        let result = Self.run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", on ? "1" : "0"])
        if result.status != 0 { NSLog("Prism: pmset disablesleep %d failed: %@", on ? 1 : 0, result.output) }
        return result.status == 0
    }

    func sleepNow() {
        if weEngaged { setSleepDisabled(false); weEngaged = false }
        _ = Self.run("/usr/bin/pmset", ["sleepnow"])
    }

    /// Called when Prism quits: never leave sleep disabled behind.
    func releaseForQuit() {
        if weEngaged { setSleepDisabled(false); weEngaged = false }
    }

    /// Installs the one-line sudoers rule (asks for an administrator password).
    func installHelper(completion: @escaping (String?) -> Void) {
        let user = NSUserName()
        guard user.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else {
            completion("Your account name has characters Prism can't safely put in a sudoers rule."); return
        }
        let rule = "\(user) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1"
        let shell = "T=$(/usr/bin/mktemp /tmp/prism-sudoers.XXXXXX) && /bin/echo '\(rule)' > \"$T\""
            + " && /usr/sbin/visudo -cf \"$T\" >/dev/null && /usr/sbin/chown root:wheel \"$T\""
            + " && /bin/chmod 0440 \"$T\" && /bin/mv -f \"$T\" \(Self.sudoersPath)"
        runAsAdmin(shell, prompt: "Prism needs your password once so it can keep your Mac awake with the lid closed.") { error in
            completion(error)
            self.evaluate()
        }
    }

    func removeHelper(completion: @escaping (String?) -> Void) {
        releaseForQuit()
        runAsAdmin("/bin/rm -f \(Self.sudoersPath)", prompt: "Prism needs your password to remove its lid-closed helper.") { error in
            completion(error)
            self.evaluate()
        }
    }

    private func runAsAdmin(_ shell: String, prompt: String, completion: @escaping (String?) -> Void) {
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
        let script = "do shell script \"\(esc(shell))\" with administrator privileges with prompt \"\(esc(prompt))\""
        DispatchQueue.global(qos: .userInitiated).async {
            let r = Self.run("/usr/bin/osascript", ["-e", script])
            DispatchQueue.main.async {
                if r.status == 0 { completion(nil) }
                else if r.output.contains("-128") { completion("Cancelled.") }
                else { completion(r.output.trimmingCharacters(in: .whitespacesAndNewlines)) }
            }
        }
    }

    @discardableResult
    static func run(_ path: String, _ args: [String]) -> (status: Int32, output: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return (-1, error.localizedDescription) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }
}
