import AppKit
import ApplicationServices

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

    private func controlCenter() -> AXUIElement? {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.controlcenter").first
        else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 1.5)
        return element
    }

    private func menuExtras(_ cc: AXUIElement) -> [AXUIElement] {
        guard let bar = attribute(cc, "AXExtrasMenuBar") else { return [] }
        return children(bar as! AXUIElement)
    }

    private func windows(_ cc: AXUIElement) -> [AXUIElement] {
        (attribute(cc, kAXWindowsAttribute) as? [AXUIElement]) ?? []
    }

    /// Depth-first list of every element under `root`, in on-screen reading order.
    private func flatten(_ root: AXUIElement, depth: Int = 0, into list: inout [(AXUIElement, Int)]) {
        guard depth < 40, list.count < 4000 else { return }
        list.append((root, depth))
        for c in children(root) { flatten(c, depth: depth + 1, into: &list) }
    }

    private func waitForWindow(_ cc: AXUIElement, timeout: TimeInterval = 2) -> AXUIElement? {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if let w = windows(cc).last { return w }
            usleep(100_000)
        }
        return nil
    }

    /// Opens Control Center's Display panel. Returns the window and the menu-bar item to close it with.
    private func openDisplayPanel(_ cc: AXUIElement) -> (window: AXUIElement, closer: AXUIElement)? {
        let extras = menuExtras(cc)
        let ids = extras.map { string($0, "AXIdentifier") ?? "" }
        if let i = ids.firstIndex(where: { $0.lowercased().contains("menuextra.display") }) {
            press(extras[i])
            if let w = waitForWindow(cc) { return (w, extras[i]) }
        }
        guard let i = ids.firstIndex(where: { $0.lowercased().contains("controlcenter") }) else { return nil }
        press(extras[i])
        guard let window = waitForWindow(cc) else { return nil }
        // Find the Display module inside Control Center and open its details.
        var all: [(AXUIElement, Int)] = []
        flatten(window, into: &all)
        let module = all.map(\.0).first { e in
            let id = (string(e, "AXIdentifier") ?? "").lowercased()
            let text = normalized(label(e))
            return id.contains("display") || text == "display" || text.hasPrefix("display |") || text.hasSuffix("| display")
        }
        guard let module else { return (window, extras[i]) }
        press(module)
        usleep(500_000)
        return (waitForWindow(cc) ?? window, extras[i])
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
        guard let cc = controlCenter() else { return .failed("Control Center isn't running.") }
        guard let (window, closer) = openDisplayPanel(cc) else {
            return .failed("Couldn't open Control Center's Display panel.")
        }
        defer { press(closer) }

        var all: [(AXUIElement, Int)] = []
        flatten(window, into: &all)
        let texts = all.map { normalized(label($0.0)) }
        let name = normalized(deviceName)
        let heading = texts.firstIndex { $0.contains("keyboard") && ($0.contains("link") || $0.contains("mouse")) }
        let candidates = texts.indices.filter { texts[$0].contains(name) }
        let target: Int?
        if let heading {
            target = candidates.first { $0 > heading }
        } else {
            target = candidates.count >= 2 ? candidates.last : nil
        }
        guard let target else {
            return .failed(candidates.isEmpty
                ? "\(deviceName) isn't listed under “Link keyboard and mouse” in Control Center. Check the iPad is awake, nearby and has Universal Control on."
                : "Control Center's layout wasn't recognised, so nothing was pressed.")
        }
        // Press the element itself, or the closest pressable parent/child around it.
        var element = all[target].0
        if !press(element) {
            let actionable = all[target...].prefix(4).map(\.0) + [attribute(element, kAXParentAttribute) as! AXUIElement?].compactMap { $0 }
            guard let alt = actionable.first(where: { press($0) }) else {
                return .failed("Control Center didn't accept the click.")
            }
            element = alt
        }
        usleep(700_000)
        if let value = attribute(element, kAXValueAttribute) as? NSNumber {
            return value.boolValue ? .linked : .unlinked
        }
        return .linked
    }

    /// Text dump of Control Center's Display panel, for diagnosing layout changes (`Prism --ax-dump`).
    func dump() -> String {
        guard Self.isTrusted else { return "Not trusted for Accessibility.\n" }
        guard let cc = controlCenter() else { return "Control Center not running.\n" }
        var out = "Menu extras:\n"
        for e in menuExtras(cc) { out += "  \(label(e))\n" }
        guard let (window, closer) = openDisplayPanel(cc) else { return out + "Could not open the Display panel.\n" }
        defer { press(closer) }
        var all: [(AXUIElement, Int)] = []
        flatten(window, into: &all)
        out += "Display panel (\(all.count) elements):\n"
        for (e, depth) in all {
            let role = string(e, kAXRoleAttribute) ?? "?"
            let sub = string(e, kAXSubroleAttribute).map { "/\($0)" } ?? ""
            var actions: CFArray?
            AXUIElementCopyActionNames(e, &actions)
            let acts = ((actions as? [String]) ?? []).joined(separator: ",")
            out += String(repeating: "  ", count: depth) + "\(role)\(sub) [\(acts)] \(label(e))\n"
        }
        return out
    }
}
