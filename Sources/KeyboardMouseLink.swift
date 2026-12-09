import AppKit
import ApplicationServices
import notify

/// "Link keyboard and mouse to <iPad>" (Universal Control).
///
/// macOS only lets Apple-signed apps call Universal Control directly (its agent answers
/// "missing entitlement" to anyone else), so Prism presses the same switch in Control Center's
/// Display panel through Accessibility. That needs Prism to be allowed in
/// System Settings › Privacy & Security › Accessibility.
final class KeyboardMouseLink {
    static let shared = KeyboardMouseLink()

    enum Outcome: Equatable { case linked, unlinked, failed(String) }

    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func requestTrust() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Accessibility helpers

    private func attribute(_ e: AXUIElement, _ name: String) -> AnyObject? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, name as CFString, &value) == .success else { return nil }
        return value
    }

    private func children(_ e: AXUIElement) -> [AXUIElement] {
        (attribute(e, kAXChildrenAttribute) as? [AXUIElement]) ?? []
    }

    private func string(_ e: AXUIElement, _ name: String) -> String? {
        attribute(e, name) as? String
    }

    private func label(_ e: AXUIElement) -> String {
        [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXHelpAttribute, "AXIdentifier"]
            .compactMap { string(e, $0) }
            .joined(separator: " | ")
    }

    private func normalized(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: "\u{2018}", with: "'").lowercased()
    }

    @discardableResult
    private func press(_ e: AXUIElement) -> Bool {
        AXUIElementPerformAction(e, kAXPressAction as CFString) == .success
    }

    /// Processes that can own Control Center's menu-bar items and panels. On macOS 27 the items moved
    /// from ControlCenter to MenuBarAgent, and the Display module runs in its own extension.
    private func hosts() -> [AXUIElement] {
        let wanted = ["com.apple.controlcenter", "com.apple.MenuBarAgent", "com.apple.systemuiserver"]
        var pids: [pid_t] = []
        for id in wanted {
            pids += NSRunningApplication.runningApplications(withBundleIdentifier: id).map(\.processIdentifier)
        }
        pids += NSWorkspace.shared.runningApplications
            .filter { ($0.bundleIdentifier ?? "").lowercased().contains("displaycontrols") }
            .map(\.processIdentifier)
        return pids.map { pid in
            let e = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(e, 1.5)
            return e
        }
    }

    /// The menu-bar items themselves (AXMenuBarItem), wherever they sit in the host's tree.
    private func menuExtras() -> [AXUIElement] {
        hosts().flatMap { host -> [AXUIElement] in
            guard let bar = attribute(host, "AXExtrasMenuBar") else { return [] }
            var all: [(AXUIElement, Int)] = []
            flatten(bar as! AXUIElement, into: &all)
            return all.map(\.0).filter { string($0, kAXRoleAttribute) == kAXMenuBarItemRole }
        }
    }

    private func allWindows() -> [AXUIElement] {
        hosts().flatMap { (attribute($0, kAXWindowsAttribute) as? [AXUIElement]) ?? [] }
    }

    /// Depth-first list of every element under `root`, in on-screen reading order.
    private func flatten(_ root: AXUIElement, depth: Int = 0, into list: inout [(AXUIElement, Int)]) {
        guard depth < 40, list.count < 4000 else { return }
        list.append((root, depth))
        for c in children(root) { flatten(c, depth: depth + 1, into: &list) }
    }

    /// Control Center fills its panels in over a few hundred milliseconds: read the tree until it stops changing.
    private func settledTree(_ window: AXUIElement, timeout: TimeInterval = 3) -> [(AXUIElement, Int)] {
        var last: [(AXUIElement, Int)] = []
        var stable = 0
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            var now: [(AXUIElement, Int)] = []
            flatten(window, into: &now)
            if now.count == last.count && now.count > 0 { stable += 1; if stable >= 2 { return now } } else { stable = 0 }
            last = now
            usleep(250_000)
        }
        return last
    }

    /// Presses a menu-bar item and waits for a window that wasn't there before.
    private func pressAndWaitForPanel(_ item: AXUIElement, timeout: TimeInterval = 2.5) -> AXUIElement? {
        let before = allWindows()
        press(item)
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            usleep(120_000)
            let now = allWindows()
            if let fresh = now.last(where: { w in !before.contains(where: { CFEqual($0, w) }) }) { return fresh }
            // Control Center may reuse its window object, so also accept its system-dialog window once it has content.
            if Date().timeIntervalSince(end) > -timeout + 0.5,
               let dialog = now.last(where: { string($0, kAXSubroleAttribute) == "AXSystemDialog" && !children($0).isEmpty }) {
                return dialog
            }
        }
        return nil
    }

    /// Opens Control Center's Display panel. Returns the window and the menu-bar item to close it with.
    private func openDisplayPanel(module moduleID: String = "module-display") -> (window: AXUIElement, closer: AXUIElement)? {
        let extras = menuExtras()
        let ids = extras.map { (string($0, "AXIdentifier") ?? "").lowercased() }
        if let i = ids.firstIndex(where: { $0.contains("menuextra.display") || $0.hasSuffix(".display") }),
           let w = pressAndWaitForPanel(extras[i]) {
            return (w, extras[i])
        }
        guard let i = ids.firstIndex(where: { $0.contains("controlcenter") }),
              let window = pressAndWaitForPanel(extras[i]) else { return nil }
        // Find the Display module (identifier "module-Display") and open its details. Only that group is
        // ever pressed here: toggles inside Control Center (e.g. Dark Mode) also carry "display" in their IDs.
        let all = settledTree(window, timeout: 2)
        let module = all.map(\.0).first { e in
            string(e, kAXRoleAttribute) == kAXGroupRole
                && (string(e, "AXIdentifier") ?? "").lowercased() == moduleID.lowercased()
        }
        guard let module else { press(extras[i]); return nil }
        let before = allWindows()
        press(module)
        usleep(600_000)
        let fresh = allWindows().last(where: { w in !before.contains(where: { CFEqual($0, w) }) })
        return (fresh ?? window, extras[i])
    }

    // MARK: Public

    /// Presses "Link keyboard and mouse to <deviceName>" in Control Center.
    func toggle(deviceName: String, completion: @escaping (Outcome) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let outcome = self.performToggle(deviceName: deviceName)
            DispatchQueue.main.async { completion(outcome) }
        }
    }

    private func performToggle(deviceName: String) -> Outcome {
        guard Self.isTrusted else { return .failed("Allow Prism in Privacy & Security › Accessibility first.") }
        let name = normalized(deviceName)
        // macOS has moved this switch between Control Center modules over the years: look in both.
        for module in ["module-display", "module-screenmirroring"] {
            guard let (window, closer) = openDisplayPanel(module: module) else { continue }
            let all = settledTree(window)
            let texts = all.map { normalized(label($0.0)) }
            guard let heading = texts.firstIndex(where: { $0.contains("keyboard") && ($0.contains("link") || $0.contains("mouse")) }) else {
                press(closer)
                usleep(400_000)
                continue
            }
            // The device's own switch under that heading. The search stops at the next heading, so a
            // "Mirror or Extend to" switch can never be pressed by mistake.
            var target: AXUIElement?
            for i in (heading + 1)..<all.count {
                let role = string(all[i].0, kAXRoleAttribute)
                if role == "AXHeading" { break }
                if texts[i].contains(name), role == kAXCheckBoxRole || role == kAXButtonRole {
                    target = all[i].0
                    break
                }
            }
            guard let target else {
                press(closer)
                return .failed("\(deviceName) isn't offered under “Link keyboard and mouse” right now. Wake and unlock it and keep it near your Mac.")
            }
            guard press(target) else {
                press(closer)
                return .failed("Control Center didn't accept the click.")
            }
            usleep(900_000)
            let value = (attribute(target, kAXValueAttribute) as? NSNumber)?.boolValue
            press(closer)
            if let value { return value ? .linked : .unlinked }
            UniversalControlStatus.shared.read()
            return UniversalControlStatus.shared.connected ? .linked : .unlinked
        }
        return .failed("\(deviceName) isn't offered for keyboard and mouse right now. Wake and unlock it, keep it near your Mac, and check Universal Control is on (iPad: Settings › General › AirPlay & Continuity › Cursor and Keyboard).")
    }

    /// Text dump of Control Center's Display panel, for diagnosing layout changes (`Prism --ax-dump`).
    func dump(module: String = "module-display") -> String {
        guard Self.isTrusted else { return "Not trusted for Accessibility.\n" }
        var out = "Menu extras:\n"
        for e in menuExtras() {
            var names: CFArray?
            AXUIElementCopyAttributeNames(e, &names)
            let parts = ((names as? [String]) ?? []).compactMap { n -> String? in
                guard let v = attribute(e, n) else { return nil }
                if let s = v as? String { return "\(n)=\(s)" }
                if let num = v as? NSNumber { return "\(n)=\(num)" }
                return n
            }
            var actions: CFArray?
            AXUIElementCopyActionNames(e, &actions)
            out += "  \(parts.joined(separator: "; ")) actions=\((actions as? [String]) ?? [])\n"
            var sub: [(AXUIElement, Int)] = []
            flatten(e, into: &sub)
            for (c, d) in sub.dropFirst() {
                var acts: CFArray?
                AXUIElementCopyActionNames(c, &acts)
                out += String(repeating: "  ", count: d + 2) + "\(string(c, kAXRoleAttribute) ?? "?")/\(string(c, kAXSubroleAttribute) ?? "") [\(((acts as? [String]) ?? []).joined(separator: ","))] \(label(c))\n"
            }
        }
        guard let (window, closer) = openDisplayPanel(module: module) else { return out + "Could not open \(module).\n" }
        defer { press(closer) }
        let all = settledTree(window)
        out += "Display panel (\(all.count) elements):\n"
        for (e, depth) in all {
            let role = string(e, kAXRoleAttribute) ?? "?"
            let sub = string(e, kAXSubroleAttribute).map { "/\($0)" } ?? ""
            var actions: CFArray?
            AXUIElementCopyActionNames(e, &actions)
            let acts = ((actions as? [String]) ?? []).joined(separator: ",")
            let value = (attribute(e, kAXValueAttribute) as? NSNumber).map { " value=\($0)" } ?? ""
            out += String(repeating: "  ", count: depth) + "\(role)\(sub) [\(acts)]\(value) \(label(e))\n"
        }
        return out
    }
}

/// Whether Universal Control is linked right now, from the system notifications its agent publishes
/// (`com.apple.universalcontrol.connected` / `.available`). This follows links made anywhere —
/// Prism, Control Center, or pushing the pointer past the edge of the screen.
final class UniversalControlStatus {
    static let shared = UniversalControlStatus()
    private var connectedToken: Int32 = NOTIFY_TOKEN_INVALID
    private var availableToken: Int32 = NOTIFY_TOKEN_INVALID
    private(set) var connected = false
    private(set) var available = false
    var onChange: (() -> Void)?
    /// True once the signal has been seen non-zero on this Mac, so it can be trusted to mean "not linked" too.
    private(set) var verified: Bool {
        get { UserDefaults.standard.bool(forKey: "universalControl.signalVerified") }
        set { UserDefaults.standard.set(newValue, forKey: "universalControl.signalVerified") }
    }

    func start() {
        notify_register_dispatch("com.apple.universalcontrol.connected", &connectedToken, .main) { [weak self] _ in self?.read() }
        notify_register_dispatch("com.apple.universalcontrol.available", &availableToken, .main) { [weak self] _ in self?.read() }
        read()
    }

    private func state(_ token: Int32) -> UInt64 {
        var value: UInt64 = 0
        if token == NOTIFY_TOKEN_INVALID { return 0 }
        notify_get_state(token, &value)
        return value
    }

    func read() {
        if connectedToken == NOTIFY_TOKEN_INVALID { notify_register_check("com.apple.universalcontrol.connected", &connectedToken) }
        if availableToken == NOTIFY_TOKEN_INVALID { notify_register_check("com.apple.universalcontrol.available", &availableToken) }
        let c = state(connectedToken) > 0, a = state(availableToken) > 0
        // Only rely on this signal once it has been seen working on this Mac (it is undocumented).
        if (c || a) && !verified { verified = true }
        guard c != connected || a != available else { return }
        connected = c
        available = a
        if Thread.isMainThread { onChange?() } else { DispatchQueue.main.async { self.onChange?() } }
    }
}
