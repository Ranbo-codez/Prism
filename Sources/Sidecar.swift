import AppKit
import CoreGraphics

struct IPadInfo: Identifiable, Equatable {
    let id: String      // device identifier
    let name: String    // the name set on the iPad
    let model: String
    let connected: Bool
}

/// Sidecar (use an iPad as a display) through SidecarCore, the framework behind
/// Control Center's "Mirror or extend to". Mirroring itself uses public CoreGraphics calls.
final class Sidecar {
    static let shared = Sidecar()
    private let manager: NSObject?

    private init() {
        _ = Private.load("SidecarCore")
        manager = Private.classObject("SidecarDisplayManager", "sharedManager")
    }

    var isSupported: Bool { manager != nil }

    private func rawDevices() -> [NSObject] { (manager?.privateValue("devices") as? [NSObject]) ?? [] }
    private func rawConnected() -> [NSObject] { (manager?.privateValue("connectedDevices") as? [NSObject]) ?? [] }

    private func identifier(_ d: NSObject) -> String {
        (d.privateValue("identifier") as? NSUUID)?.uuidString ?? (d.privateValue("name") as? String) ?? "?"
    }

    func devices() -> [IPadInfo] {
        let connectedIDs = Set(rawConnected().map(identifier))
        var seen = Set<String>()
        // Connected devices first, then the rest that can be used as a display.
        return (rawConnected() + rawDevices()).compactMap { d in
            let id = identifier(d)
            guard seen.insert(id).inserted else { return nil }
            return IPadInfo(id: id,
                            name: (d.privateValue("name") as? String) ?? "iPad",
                            model: (d.privateValue("model") as? String) ?? "",
                            connected: connectedIDs.contains(id))
        }
    }

    func connect(_ deviceID: String, completion: @escaping (String?) -> Void) {
        guard let manager, let device = (rawDevices() + rawConnected()).first(where: { identifier($0) == deviceID }) else {
            completion("That iPad isn't available. Make sure it's awake, nearby and signed in to the same Apple Account.")
            return
        }
        let started = manager.privateCall("connectToDevice:completion:", with: device) { error in
            DispatchQueue.main.async { completion(error?.localizedDescription) }
        }
        if !started { completion("Sidecar isn't available on this version of macOS.") }
    }

    func disconnect(_ deviceID: String, completion: @escaping (String?) -> Void) {
        guard let manager, let device = (rawConnected() + rawDevices()).first(where: { identifier($0) == deviceID }) else {
            completion(nil); return
        }
        let started = manager.privateCall("disconnectFromDevice:completion:", with: device) { error in
            DispatchQueue.main.async { completion(error?.localizedDescription) }
        }
        if !started { completion("Sidecar isn't available on this version of macOS.") }
    }

    // MARK: Mirroring (public CoreGraphics display configuration)

    /// Makes `display` mirror `source` (or stops mirroring when source is nil).
    @discardableResult
    static func mirror(_ display: CGDirectDisplayID, of source: CGDirectDisplayID?) -> Bool {
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return false }
        let result = CGConfigureDisplayMirrorOfDisplay(config, display, source ?? kCGNullDirectDisplay)
        guard result == .success else { CGCancelDisplayConfiguration(config); return false }
        return CGCompleteDisplayConfiguration(config, .forSession) == .success
    }
}
