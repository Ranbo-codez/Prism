import AppKit
import CoreGraphics

/// One online display, as Prism shows it.
struct DisplayInfo: Identifiable, Equatable {
    let id: CGDirectDisplayID
    let name: String
    let isBuiltIn: Bool
    let isSidecar: Bool
    let isAirPlay: Bool
    let isMain: Bool
    /// The display this one mirrors, or 0.
    let mirrors: CGDirectDisplayID

    /// A physical external screen (not the lid panel, not an iPad, not AirPlay).
    var isPhysicalExternal: Bool { !isBuiltIn && !isSidecar && !isAirPlay }
}

struct PresetInfo: Identifiable, Equatable {
    let id: Int          // preset index
    let name: String
    let detail: String
    let group: Int       // 1 = Apple, 2 = reference modes, 3 = custom slots
}

/// Reads displays through CoreGraphics plus Apple's MonitorPanel framework
/// (the one System Settings › Displays uses) for proper names, presets and Sidecar flags.
final class DisplayCatalog {
    static let shared = DisplayCatalog()
    private var manager: NSObject?

    private init() {
        _ = Private.load("MonitorPanel")
        reload()
    }

    /// MPDisplayMgr caches its display list, so a fresh one is made after every reconfiguration.
    func reload() {
        manager = Private.classNamed("MPDisplayMgr")?.init()
            ?? Private.classObject("MPDisplayMgr", "sharedMgr")
    }

    private func mpDisplay(_ id: CGDirectDisplayID) -> NSObject? {
        let all = (manager?.privateValue("displays") as? [NSObject]) ?? []
        return all.first { ($0.privateValue("displayID") as? NSNumber)?.uint32Value == id }
    }

    func onlineDisplays() -> [DisplayInfo] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return [] }
        let screenNames = Dictionary(NSScreen.screens.compactMap { s -> (CGDirectDisplayID, String)? in
            guard let n = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            return (n.uint32Value, s.localizedName)
        }, uniquingKeysWith: { a, _ in a })

        return ids.prefix(Int(count)).map { id in
            let mp = mpDisplay(id)
            let builtIn = CGDisplayIsBuiltin(id) != 0
            let sidecar = (mp?.privateValue("isSidecarDisplay") as? Bool) ?? false
            let mpName = (mp?.privateValue("titleName") as? String) ?? (mp?.privateValue("displayName") as? String)
            // MonitorPanel names a Sidecar display oddly ("Built-in Retina Display"); NSScreen has the iPad's name.
            let name = (sidecar ? screenNames[id] : nil) ?? mpName ?? screenNames[id] ?? (builtIn ? "Built-in Display" : "Display \(id)")
            return DisplayInfo(
                id: id,
                name: name,
                isBuiltIn: builtIn,
                isSidecar: sidecar,
                isAirPlay: (mp?.privateValue("isAirPlayDisplay") as? Bool) ?? false,
                isMain: CGDisplayIsMain(id) != 0,
                mirrors: CGDisplayMirrorsDisplay(id)
            )
        }
    }

    // MARK: Presets (e.g. "Apple XDR Display (P3-1600 nits)")

    func presets(for id: CGDirectDisplayID) -> [PresetInfo] {
        guard let mp = mpDisplay(id), (mp.privateValue("hasPresets") as? Bool) == true else { return [] }
        let list = (mp.privateValue("presets") as? [NSObject]) ?? []
        return list.compactMap { p in
            guard let index = (p.privateValue("presetIndex") as? NSNumber)?.intValue,
                  let name = p.privateValue("presetName") as? String else { return nil }
            let detail = (p.privateValue("presetDescription") as? String) ?? ""
            let group = (p.privateValue("presetGroup") as? NSNumber)?.intValue ?? 0
            // Empty custom slots are called "Preset #11" etc. with no description: hide them.
            if group == 3 && detail.isEmpty && name.hasPrefix("Preset #") { return nil }
            return PresetInfo(id: index, name: name, detail: detail, group: group)
        }
    }

    func activePreset(for id: CGDirectDisplayID) -> PresetInfo? {
        guard let p = mpDisplay(id)?.privateObject("activePreset") as? NSObject,
              let index = (p.privateValue("presetIndex") as? NSNumber)?.intValue,
              let name = p.privateValue("presetName") as? String else { return nil }
        return PresetInfo(id: index, name: name, detail: (p.privateValue("presetDescription") as? String) ?? "",
                          group: (p.privateValue("presetGroup") as? NSNumber)?.intValue ?? 0)
    }

    @discardableResult
    func setPreset(_ index: Int, for id: CGDirectDisplayID) -> Bool {
        guard let mp = mpDisplay(id),
              let preset = ((mp.privateValue("presets") as? [NSObject]) ?? [])
                .first(where: { ($0.privateValue("presetIndex") as? NSNumber)?.intValue == index })
        else { return false }
        return mp.privateBool("setActivePreset:", with: preset) ?? false
    }
}

/// Built-in panel brightness through DisplayServices (what the brightness keys use).
enum BuiltInBrightness {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private static let handle = Private.load("DisplayServices")
    private static let getFn = Private.symbol(handle, "DisplayServicesGetBrightness", as: Get.self)
    private static let setFn = Private.symbol(handle, "DisplayServicesSetBrightness", as: Set.self)

    static func get(_ id: CGDirectDisplayID) -> Double? {
        var value: Float = 0
        guard let getFn, getFn(id, &value) == 0 else { return nil }
        return Double(value)
    }

    static func set(_ id: CGDirectDisplayID, _ value: Double) {
        _ = setFn?(id, Float(min(max(value, 0), 1)))
    }
}
