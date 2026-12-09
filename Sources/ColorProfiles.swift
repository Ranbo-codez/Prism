import AppKit
import ColorSync
import CoreGraphics

struct ProfileInfo: Identifiable, Hashable {
    var id: String { url.path }
    let name: String
    let url: URL
}

/// Display colour profiles through ColorSync (the same store System Settings › Displays › Color profile uses).
enum ColorProfiles {
    private final class Collector { var items: [ProfileInfo] = [] }

    /// Installed RGB display profiles, sorted by name, duplicates removed.
    static func installedDisplayProfiles() -> [ProfileInfo] {
        let collector = Collector()
        let context = Unmanaged.passUnretained(collector).toOpaque()
        ColorSyncIterateInstalledProfiles({ dict, ctx in
            guard let dict = dict as? [String: Any], let ctx else { return true }
            let collector = Unmanaged<Collector>.fromOpaque(ctx).takeUnretainedValue()
            let profileClass = dict[kColorSyncProfileClass.takeUnretainedValue() as String] as? String
            let space = dict[kColorSyncProfileColorSpace.takeUnretainedValue() as String] as? String
            guard profileClass == (kColorSyncSigDisplayClass.takeUnretainedValue() as String),
                  space == nil || space == (kColorSyncSigRgbData.takeUnretainedValue() as String),
                  let name = dict[kColorSyncProfileDescription.takeUnretainedValue() as String] as? String,
                  let url = dict[kColorSyncProfileURL.takeUnretainedValue() as String] as? URL
            else { return true }
            // Prism's own saturation profiles are an implementation detail: don't list them.
            if url.lastPathComponent.hasPrefix(SaturationProfiles.prefix) { return true }
            collector.items.append(ProfileInfo(name: name, url: url))
            return true
        }, nil, context, nil)
        var seen = Set<String>()
        return collector.items
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .filter { seen.insert($0.name).inserted }
    }

    /// The name of the profile the display is using right now.
    static func currentProfileName(for id: CGDirectDisplayID) -> String? {
        let space = CGDisplayCopyColorSpace(id)
        guard let data = space.copyICCData(),
              let profile = ColorSyncProfileCreate(data as CFData, nil)?.takeRetainedValue(),
              let name = ColorSyncProfileCopyDescriptionString(profile)?.takeRetainedValue()
        else { return nil }
        return name as String
    }

    /// The user-chosen (custom) profile URL, or nil when the display uses its factory profile.
    static func customProfileURL(for id: CGDirectDisplayID) -> URL? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
              let info = ColorSyncDeviceCopyDeviceInfo(kColorSyncDisplayDeviceClass.takeUnretainedValue(), uuid)?
                .takeRetainedValue() as? [String: Any],
              let custom = info[kColorSyncCustomProfiles.takeUnretainedValue() as String] as? [String: Any]
        else { return nil }
        let defaultID = kColorSyncDeviceDefaultProfileID.takeUnretainedValue() as String
        if let url = custom[defaultID] as? URL { return url }
        if let factory = info[kColorSyncFactoryProfiles.takeUnretainedValue() as String] as? [String: Any],
           let defID = factory[defaultID] as? String, let url = custom[defID] as? URL { return url }
        return custom.values.compactMap { $0 as? URL }.first
    }

    /// Sets a profile for the display; nil goes back to the factory profile.
    @discardableResult
    static func setProfile(_ url: URL?, for id: CGDirectDisplayID) -> Bool {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return false }
        let profileID = factoryDefaultProfileID(uuid) ?? (kColorSyncDeviceDefaultProfileID.takeUnretainedValue() as String)
        let info: [String: Any] = [
            profileID: url.map { $0 as Any } ?? kCFNull as Any,
            kColorSyncProfileUserScope.takeUnretainedValue() as String: kCFPreferencesCurrentUser as String,
        ]
        return ColorSyncDeviceSetCustomProfiles(kColorSyncDisplayDeviceClass.takeUnretainedValue(), uuid, info as CFDictionary)
    }

    private static func factoryDefaultProfileID(_ uuid: CFUUID) -> String? {
        guard let info = ColorSyncDeviceCopyDeviceInfo(kColorSyncDisplayDeviceClass.takeUnretainedValue(), uuid)?
                .takeRetainedValue() as? [String: Any],
              let factory = info[kColorSyncFactoryProfiles.takeUnretainedValue() as String] as? [String: Any]
        else { return nil }
        return factory[kColorSyncDeviceDefaultProfileID.takeUnretainedValue() as String] as? String
    }
}
