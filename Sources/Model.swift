import AppKit
import ServiceManagement
import SwiftUI

enum Page: Equatable {
    case main, builtIn, external(CGDirectDisplayID), iPad, options, advanced, updates, panelLook, barLook
}

enum IPadMode: Equatable { case off, extended, mirrored, connecting }
enum LinkState: Equatable { case unknown, linked, unlinked, working }

/// Everything the panel shows. Reads come from the system; writes go straight back to it.
final class Model: ObservableObject {
    @Published var page: Page = .main
    @Published var displays: [DisplayInfo] = []
    @Published var builtInBrightness: Double = 0.5
    @Published var externalBrightness: [CGDirectDisplayID: Double] = [:]
    @Published var externalMethod: [CGDirectDisplayID: ExternalBrightness.Method] = [:]
    @Published var darkMode = false
    @Published var nightShift = false
    @Published var nightShiftWarmth = 0.5
    @Published var nightShiftSupported = true
    @Published var trueTone = false
    @Published var trueToneAvailable = false
    @Published var activePreset: PresetInfo?
    @Published var presets: [PresetInfo] = []
    @Published var profiles: [ProfileInfo] = []
    @Published var currentProfile: [CGDirectDisplayID: String] = [:]
    @Published var customProfile: [CGDirectDisplayID: URL] = [:]
    @Published var iPads: [IPadInfo] = []
    @Published var selectedIPadID: String? = UserDefaults.standard.string(forKey: "ipad.selected") {
        didSet { if !isDemo { UserDefaults.standard.set(selectedIPadID, forKey: "ipad.selected") } }
    }
    @Published var mirrorSourceID: CGDirectDisplayID = CGDirectDisplayID(UserDefaults.standard.integer(forKey: "ipad.mirrorSource")) {
        didSet { if !isDemo { UserDefaults.standard.set(Int(mirrorSourceID), forKey: "ipad.mirrorSource") } }
    }
    @Published var iPadBusy = false
    @Published var iPadMessage: String?
    @Published var linkState: LinkState = .unknown
    @Published var linkMessage: String?
    @Published var keyboardMouseAvailable = false
    @Published var accessibilityTrusted = false
    // Updates
    @Published var releases: [Release] = []
    @Published var updatePhase: Updater.Phase = .idle
    /// The release being downloaded or installed.
    @Published var updateWorking: Version?
    @Published var lastUpdateCheck: Date?
    @Published var ignoredUpdate: String? = UserDefaults.standard.string(forKey: "update.ignored") {
        didSet { if !isDemo { UserDefaults.standard.set(ignoredUpdate, forKey: "update.ignored") } }
    }
    var currentVersion = Version.current

    /// Prism is watching the brightness keys (Options › Advanced › Brightness Keys).
    /// Prism holds the brightness keys right now (the pointer is on a monitor it dims, or the lid is closed).
    @Published var keysArmed = false
    /// The keys picked in Settings are already used by another app.
    @Published var keyConflict = false
    @Published var clamshellEnabled = false
    @Published var clamshellStatus: ClamshellKeeper.Status = .off
    @Published var clamshellMessage: String?
    @Published var launchAtLogin = false
    @Published var busyPreset: Int?
    @Published var clamshellHelperInstalled = false
    @Published var screenDetails: [CGDirectDisplayID: ScreenDetails] = [:]
    @Published var macName = "Mac"
    @Published var macChip: String?
    /// White point set for an external display, in kelvin (absent = the display's own white).
    @Published var pictures: [CGDirectDisplayID: PictureSettings] = [:]
    @Published var settings = PrismSettings.current
    @Published var batteryPercent: Int?
    @Published var onBattery = false
    @Published var shortcutAvailable = true
    @Published var systemSleepMinutes = 0
    var onSettingsChange: ((PrismSettings, PrismSettings) -> Void)?
    /// Shows the brightness bar where it's set to appear (after its position changes).
    var onPreviewHUD: (() -> Void)?
    @Published var canSaturate: Set<CGDirectDisplayID> = []
    @Published var nativeWarmth: [CGDirectDisplayID: Double] = [:]
    @Published var following: Set<CGDirectDisplayID> = []
    /// Lays pages out without a scroll view, for ImageRenderer (README art and snapshots).
    var staticLayout = false
    /// The home page's height: every page uses it, so the panel keeps one size and longer pages scroll.
    @Published var homeHeight: CGFloat = 0
    /// How tall the panel may be on the screen it opens on; taller pages scroll.
    @Published var maxPanelHeight: CGFloat = 10_000
    /// Set for README/marketing renders: the model then holds made-up data and never touches the system.
    var isDemo = false

    var onSizeChange: ((CGSize) -> Void)?
    private var lastBrightnessWrite = Date.distantPast
    private var lastWarmthWrite = Date.distantPast
    private var lastPictureWrite = Date.distantPast
    private var macLoaded = false

    var builtIn: DisplayInfo? { displays.first { $0.isBuiltIn } }
    var externals: [DisplayInfo] { displays.filter { $0.isPhysicalExternal } }
    var sidecarDisplay: DisplayInfo? { displays.first { $0.isSidecar } }
    var mirrorSources: [DisplayInfo] { displays.filter { !$0.isSidecar && !$0.isAirPlay && $0.mirrors == 0 } }

    var selectedIPad: IPadInfo? {
        iPads.first { $0.id == selectedIPadID } ?? iPads.first(where: \.connected) ?? iPads.first
    }

    var iPadMode: IPadMode {
        if iPadBusy { return .connecting }
        guard selectedIPad?.connected == true else { return .off }
        guard let sc = sidecarDisplay else { return .extended }
        return (sc.mirrors != 0 || CGDisplayIsInMirrorSet(sc.id) != 0) ? .mirrored : .extended
    }

    // MARK: Refresh

    func refreshDisplays() {
        guard !isDemo else { return }
        DisplayCatalog.shared.reload()
        displays = DisplayCatalog.shared.onlineDisplays()
        ExternalBrightness.shared.sync(with: displays)
        if !mirrorSources.contains(where: { $0.id == mirrorSourceID }) {
            mirrorSourceID = mirrorSources.first(where: \.isMain)?.id ?? mirrorSources.first?.id ?? 0
        }
        refresh()
    }

    func refresh() {
        guard !isDemo else { return }
        if let b = builtIn {
            if Date().timeIntervalSince(lastBrightnessWrite) > 1.2, let v = BuiltInBrightness.get(b.id) {
                setIfChanged(\.builtInBrightness, v)
            }
            let preset = DisplayCatalog.shared.activePreset(for: b.id)
            if preset != activePreset { activePreset = preset }
        }
        let eb = Dictionary(uniqueKeysWithValues: externals.map { ($0.id, ExternalBrightness.shared.value($0.id)) })
        if eb != externalBrightness && Date().timeIntervalSince(lastBrightnessWrite) > 1.2 { externalBrightness = eb }
        let em = Dictionary(uniqueKeysWithValues: externals.map { ($0.id, ExternalBrightness.shared.method($0.id)) })
        if em != externalMethod { externalMethod = em }
        if Date().timeIntervalSince(lastPictureWrite) > 1.2 { setIfChanged(\.pictures, ExternalBrightness.shared.pictures) }
        let power = ClamshellKeeper.power()
        setIfChanged(\.onBattery, !power.onAC)
        setIfChanged(\.batteryPercent, power.percent)
        setIfChanged(\.shortcutAvailable, HotKey.shared.available)
        if page == .advanced { setIfChanged(\.systemSleepMinutes, ClamshellKeeper.shared.systemSleepMinutes()) }
        setIfChanged(\.canSaturate, Set(externals.map(\.id).filter { ExternalBrightness.shared.canAdjustSaturation($0) }))
        setIfChanged(\.nativeWarmth, Dictionary(uniqueKeysWithValues: externals.map { ($0.id, ExternalBrightness.shared.native($0.id)) }))
        setIfChanged(\.following, Set(ExternalBrightness.shared.followRatio.keys))

        setIfChanged(\.darkMode, DarkMode.isOn)
        setIfChanged(\.nightShiftSupported, NightShift.shared.isSupported)
        setIfChanged(\.nightShift, NightShift.shared.isOn)
        if Date().timeIntervalSince(lastWarmthWrite) > 1.2 { setIfChanged(\.nightShiftWarmth, NightShift.shared.strength) }
        setIfChanged(\.trueToneAvailable, TrueTone.shared.isAvailable)
        setIfChanged(\.trueTone, TrueTone.shared.isOn)

        let uc = UniversalControlStatus.shared
        uc.read()
        if linkState != .working {
            if uc.connected { setIfChanged(\.linkState, .linked) }
            else if uc.verified { setIfChanged(\.linkState, .unlinked) }
            // Not verified yet: keep what Control Center reported after Prism's last press.
        }
        setIfChanged(\.keyboardMouseAvailable, uc.available || uc.connected)
        if uc.connected, linkMessage != nil { linkMessage = nil }

        let pads = Sidecar.shared.devices()
        if pads != iPads { iPads = pads }
        setIfChanged(\.accessibilityTrusted, KeyboardMouseLink.isTrusted)
        setIfChanged(\.keysArmed, BrightnessKeys.shared.isArmed)
        setIfChanged(\.keyConflict, BrightnessKeys.shared.conflict)

        setIfChanged(\.clamshellEnabled, ClamshellKeeper.shared.enabled)
        setIfChanged(\.clamshellStatus, ClamshellKeeper.shared.status)
        setIfChanged(\.clamshellHelperInstalled, ClamshellKeeper.shared.helperInstalled)
        setIfChanged(\.launchAtLogin, SMAppService.mainApp.status == .enabled)
    }

    private func setIfChanged<T: Equatable>(_ key: ReferenceWritableKeyPath<Model, T>, _ value: T) {
        if self[keyPath: key] != value { self[keyPath: key] = value }
    }

    /// Loads the slower lists (presets, colour profiles) when a detail page opens.
    func loadDetails(for id: CGDirectDisplayID) {
        if let d = displays.first(where: { $0.id == id }) {
            screenDetails[id] = d.isBuiltIn ? Identity.builtIn(id, name: d.name) : Identity.monitor(id, fallbackName: d.name)
        }
        if macLoaded == false {
            let mac = Identity.mac()
            macName = mac.name; macChip = mac.chip; macLoaded = true
        }
        presets = DisplayCatalog.shared.presets(for: id)
        if profiles.isEmpty { profiles = ColorProfiles.installedDisplayProfiles() }
        currentProfile[id] = ColorProfiles.currentProfileName(for: id)
        customProfile[id] = ColorProfiles.customProfileURL(for: id)
    }

    // MARK: Updates

    /// The newest release newer than this copy that Prism can check before installing.
    var availableUpdate: Release? { releases.first { $0.version > currentVersion && $0.isCheckable } }

    /// The "Update available" box: shown for a new version unless it was ignored or the box is turned off,
    /// and always while an install is under way or has just failed.
    var showUpdateCard: Bool {
        guard settings.checkForUpdates else { return false }
        if updateWorking != nil { return true }
        guard settings.showUpdateNotice, let update = availableUpdate else { return false }
        return update.version.description != ignoredUpdate
    }

    func syncUpdates() {
        let u = Updater.shared
        setIfChanged(\.releases, u.releases)
        setIfChanged(\.updatePhase, u.phase)
        setIfChanged(\.lastUpdateCheck, u.lastCheck)
        if let w = u.working { setIfChanged(\.updateWorking, w) }
        else if case .failed = u.phase {}   // keep the failed install's box up until it's dismissed
        else { setIfChanged(\.updateWorking, nil) }
    }

    func checkForUpdates() {
        guard !isDemo else { return }
        Updater.shared.check()
    }

    func installUpdate(_ release: Release) {
        guard !isDemo else { return }
        updateWorking = release.version
        Updater.shared.install(release)
    }

    func ignoreUpdate() {
        ignoredUpdate = availableUpdate?.version.description
        if case .failed = updatePhase { updateWorking = nil }
    }

    /// Clears a failed install from the panel.
    func dismissUpdateError() { updateWorking = nil }

    // MARK: Brightness

    func setBuiltInBrightness(_ v: Double) {
        builtInBrightness = v
        lastBrightnessWrite = Date()
        if let b = builtIn { BuiltInBrightness.set(b.id, v) }
    }

    func setExternalBrightness(_ id: CGDirectDisplayID, _ v: Double) {
        externalBrightness[id] = v
        lastBrightnessWrite = Date()
        ExternalBrightness.shared.set(id, v)
        ExternalBrightness.shared.rebaseFollow(id)
    }

    // MARK: Match to the Mac

    func picture(_ id: CGDirectDisplayID) -> PictureSettings { pictures[id] ?? .neutral }

    /// Changes Prism's own settings (Options › Advanced) and applies them.
    func updateSettings(_ change: (inout PrismSettings) -> Void) {
        var s = settings
        change(&s)
        guard s != settings else { return }
        let old = settings
        settings = s
        guard !isDemo else { return }
        PrismSettings.current = s
        s.save()
        onSettingsChange?(old, s)
    }

    func setPicture(_ id: CGDirectDisplayID, _ p: PictureSettings) {
        lastPictureWrite = Date()
        pictures[id] = p.isNeutral ? nil : p
        guard !isDemo else { return }
        ExternalBrightness.shared.setPicture(id, p)
    }

    /// Changes one value of a display's picture settings.
    func adjust(_ id: CGDirectDisplayID, _ change: (inout PictureSettings) -> Void) {
        var p = picture(id)
        change(&p)
        setPicture(id, p)
    }

    func setFollow(_ id: CGDirectDisplayID, _ on: Bool) {
        if on { following.insert(id) } else { following.remove(id) }
        guard !isDemo else { return }
        ExternalBrightness.shared.setFollow(id, on)
    }

    // MARK: Toggles

    func toggleDarkMode() { DarkMode.set(!darkMode); darkMode.toggle() }
    func toggleNightShift() { NightShift.shared.set(!nightShift); nightShift.toggle() }
    func toggleTrueTone() { TrueTone.shared.set(!trueTone); trueTone.toggle() }
    func setWarmth(_ v: Double) { nightShiftWarmth = v; lastWarmthWrite = Date(); NightShift.shared.setStrength(v) }

    // MARK: Presets and profiles

    func choosePreset(_ preset: PresetInfo) {
        guard let b = builtIn, busyPreset == nil else { return }
        busyPreset = preset.id
        DispatchQueue.main.async {
            DisplayCatalog.shared.setPreset(preset.id, for: b.id)
            self.busyPreset = nil
            ExternalBrightness.shared.rebaseSoftwareDimming()
            self.loadDetails(for: b.id)
            self.refresh()
        }
    }

    func chooseProfile(_ url: URL?, for id: CGDirectDisplayID) {
        ExternalBrightness.shared.userChoseProfile(id)
        if var p = pictures[id] { p.saturation = 1; pictures[id] = p.isNeutral ? nil : p }
        ColorProfiles.setProfile(url, for: id)
        // ColorSync applies the change asynchronously; re-read shortly after.
        for delay in [0.3, 1.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                ExternalBrightness.shared.rebaseSoftwareDimming()
                self.loadDetails(for: id)
            }
        }
    }

    // MARK: iPad (Sidecar)

    func setIPadMode(_ target: IPadMode) {
        guard let pad = selectedIPad, !iPadBusy else { return }
        iPadMessage = nil
        let current = iPadMode
        if target == current || target == .off {
            // Pressing the active mode again turns Sidecar off.
            iPadBusy = true
            Sidecar.shared.disconnect(pad.id) { error in
                self.iPadBusy = false
                self.iPadMessage = error
                self.afterSidecarChange()
            }
            return
        }
        if current == .off {
            iPadBusy = true
            Sidecar.shared.connect(pad.id) { error in
                if let error {
                    self.iPadBusy = false
                    self.iPadMessage = error
                    self.refresh()
                    return
                }
                self.waitForSidecarDisplay(attempts: 40) { display in
                    self.iPadBusy = false
                    if let display { self.applyMirror(target == .mirrored, display) }
                    else { self.iPadMessage = "Sidecar started, but its display hasn't appeared yet." }
                    self.afterSidecarChange()
                }
            }
        } else if let sc = sidecarDisplay {
            applyMirror(target == .mirrored, sc)
            afterSidecarChange()
        }
    }

    private func applyMirror(_ mirror: Bool, _ display: DisplayInfo) {
        let source = mirrorSources.first { $0.id == mirrorSourceID }?.id ?? mirrorSources.first?.id
        if !Sidecar.mirror(display.id, of: mirror ? source : nil) {
            iPadMessage = mirror ? "macOS refused to mirror to the iPad." : "macOS refused to stop mirroring."
        }
    }

    private func waitForSidecarDisplay(attempts: Int, _ done: @escaping (DisplayInfo?) -> Void) {
        DisplayCatalog.shared.reload()
        if let d = DisplayCatalog.shared.onlineDisplays().first(where: \.isSidecar) { done(d); return }
        guard attempts > 0 else { done(nil); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.waitForSidecarDisplay(attempts: attempts - 1, done) }
    }

    private func afterSidecarChange() {
        refreshDisplays()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.refreshDisplays() }
    }

    func toggleKeyboardMouseLink() {
        guard let pad = selectedIPad else { return }
        guard KeyboardMouseLink.isTrusted else {
            KeyboardMouseLink.requestTrust()
            linkMessage = "Allow Prism in Privacy & Security › Accessibility, then try again."
            return
        }
        linkState = .working
        linkMessage = nil
        KeyboardMouseLink.shared.toggle(deviceName: pad.name) { outcome in
            switch outcome {
            case .linked: self.linkState = .linked
            case .unlinked: self.linkState = .unlinked
            case .failed(let why): self.linkState = .unknown; self.linkMessage = why
            }
            // The system's own signal is the source of truth; re-read it once the link settles.
            for delay in [0.5, 2.0] { DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self.refresh() } }
        }
    }

    // MARK: Clamshell

    func setClamshell(_ on: Bool) {
        clamshellMessage = nil
        let keeper = ClamshellKeeper.shared
        if on && !keeper.helperInstalled {
            keeper.installHelper { error in
                if let error { self.clamshellMessage = error; keeper.enabled = false }
                else { keeper.enabled = true }
                self.refresh()
            }
            return
        }
        keeper.enabled = on
        refresh()
    }

    func removeClamshellHelper() {
        ClamshellKeeper.shared.enabled = false
        ClamshellKeeper.shared.removeHelper { error in
            self.clamshellMessage = error
            self.refresh()
        }
    }

    func sleepNow() { ClamshellKeeper.shared.sleepNow() }

    // MARK: Options

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Prism: launch at login: %@", error.localizedDescription)
        }
        refresh()
    }

    func openDisplaySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
