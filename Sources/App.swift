import AppKit
import SwiftUI

final class PanelWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    private var statusItem: NSStatusItem!
    private var panel: PanelWindow!
    private var hosting: NSHostingView<RootView>!
    private var refreshTimer: Timer?
    private var gammaTimer: Timer?
    private var clickMonitor: Any?
    private var keyMonitor: Any?
    private var pendingReconfigure: DispatchWorkItem?
    private var contentSize = CGSize(width: 320, height: 520)

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = MenuBarIcon.image(symbol: PrismSettings.current.icon, marked: false)
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        buildPanel()

        model.onSizeChange = { [weak self] size in self?.fit(size) }
        model.onSettingsChange = { [weak self] old, new in self?.settingsChanged(old, new) }
        HotKey.shared.action = { [weak self] in
            guard let self else { return }
            self.panel.isVisible ? self.closePanel() : self.showPanel(atPointer: self.model.settings.openOnClickedScreen)
        }
        HotKey.shared.register(PrismSettings.current.shortcut)
        BrightnessKeys.shared.decide = { [weak self] in
            guard let self else { return nil }
            return BrightnessKeys.targets(model: self.model, settings: self.model.settings)
        }
        BrightnessKeys.shared.everyScreen = { [weak self] in
            guard let self else { return nil }
            return BrightnessKeys.everyScreen(model: self.model, settings: self.model.settings)
        }
        BrightnessKeys.shared.onPress = { [weak self] up, fine, targets in self?.brightnessKey(up: up, fine: fine, targets: targets) }
        BrightnessKeys.shared.onStateChange = { [weak self] in self?.model.refresh() }
        model.onPreviewHUD = { [weak self] in self?.previewHUD() }
        Updater.shared.useTestFeedIfSet()
        Updater.shared.onChange = { [weak self] in self?.model.syncUpdates() }
        model.syncUpdates()
        ExternalBrightness.shared.setDimFloor(PrismSettings.current.dimFloor)
        ExternalBrightness.shared.onChange = { [weak self] in self?.model.refresh() }
        ClamshellKeeper.shared.onChange = { [weak self] in self?.model.refresh(); self?.applyMenuBar() }
        UniversalControlStatus.shared.onChange = { [weak self] in self?.model.refresh() }
        // A new colour profile reloads the display's gamma table: put dimming and tone back on top of it.
        SaturationProfiles.shared.onApplied = { [weak self] id in
            for delay in [0.3, 1.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    ExternalBrightness.shared.rebaseSoftwareDimming()
                    if self?.model.page == .external(id) { self?.model.loadDetails(for: id) }
                }
            }
        }
        UniversalControlStatus.shared.start()
        model.refreshDisplays()
        ClamshellKeeper.shared.start()
        // Put back any of macOS's brightness shortcuts a previous run paused and couldn't switch on again.
        SystemBrightnessShortcuts.resume()
        configureKeys()
        // build.sh --install and the updater end Prism with SIGTERM / exit(): let go of the keys first.
        signal(SIGTERM, SIG_IGN)
        let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        term.setEventHandler { BrightnessKeys.shared.disarm(); exit(0) }
        term.resume()
        termSource = term
        applyMenuBar()

        CGDisplayRegisterReconfigurationCallback({ _, flags, info in
            guard !flags.contains(.beginConfigurationFlag), let info else { return }
            let me = Unmanaged<AppDelegate>.fromOpaque(info).takeUnretainedValue()
            DispatchQueue.main.async { me.displaysChanged() }
        }, Unmanaged.passUnretained(self).toOpaque())

        // Lets scripts and Shortcuts open the panel:
        //   swift -e 'import Foundation; DistributedNotificationCenter.default().postNotificationName(.init("com.ranbirdhall.prism.toggle"), object: nil, deliverImmediately: true)'
        DistributedNotificationCenter.default().addObserver(forName: .init("com.ranbirdhall.prism.toggle"), object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.panel.isVisible ? self.closePanel() : self.showPanel()
        }

        // Updates: a first check shortly after launch, then every six hours; auto-install when it's quiet.
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in self?.checkForUpdatesIfDue(force: true) }
        updateTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.checkForUpdatesIfDue(force: false)
            self?.autoInstallIfQuiet()
        }

        // Software dimming can be undone by ColorSync/Night Shift; check and re-apply cheaply.
        gammaTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
            ExternalBrightness.shared.verifySoftwareDimming()
        }
    }

    // MARK: Updates

    private var updateTimer: Timer?
    private var autoInstallFailed: [Version: Date] = [:]
    static let updateInterval: TimeInterval = 6 * 3600

    private func checkForUpdatesIfDue(force: Bool) {
        guard model.settings.checkForUpdates, !Updater.shared.phase.isBusy else { return }
        let due = Updater.shared.lastCheck.map { Date().timeIntervalSince($0) > Self.updateInterval } ?? true
        if force || due { Updater.shared.check() }
    }

    /// With "Install updates automatically" on: install a new version once the panel is closed and the Mac
    /// has had no keyboard or mouse input for two minutes. A version that failed waits six hours before a retry.
    private func autoInstallIfQuiet() {
        let s = model.settings
        guard s.checkForUpdates, s.autoInstallUpdates, !panel.isVisible, !Updater.shared.phase.isBusy,
              let update = model.availableUpdate, update.version.description != model.ignoredUpdate else { return }
        if let failed = autoInstallFailed[update.version], Date().timeIntervalSince(failed) < Self.updateInterval { return }
        let idle = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)
        guard idle >= 120 else { return }
        model.updateWorking = update.version
        Updater.shared.install(update) { [weak self] result in
            if case .failure = result { self?.autoInstallFailed[update.version] = Date() }
        }
    }

    private var termSource: DispatchSourceSignal?

    private func configureKeys() {
        let s = model.settings
        BrightnessKeys.shared.configure(enabled: s.brightnessKeys != .off, source: s.keySource, up: s.upKeyCombo, down: s.downKeyCombo)
    }

    func applicationWillTerminate(_ notification: Notification) {
        BrightnessKeys.shared.disarm()
        ClamshellKeeper.shared.releaseForQuit()
        ExternalBrightness.shared.restoreProfilesForQuit()
        CGDisplayRestoreColorSyncSettings()
    }

    private func displaysChanged() {
        pendingReconfigure?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.model.refreshDisplays()
            ClamshellKeeper.shared.evaluate()
            BrightnessKeys.shared.update()
        }
        pendingReconfigure = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    // MARK: Panel

    static let cornerRadius: CGFloat = 22

    /// A borderless window's shadow is drawn from its shape when it was last computed: redo it after the
    /// panel changes size, or the old outline shows as pointy corners against dark backgrounds.
    private func refreshShadow() {
        // Once on the next pass and once after SwiftUI and the glass have drawn at the new size.
        for delay in [0.0, 0.12] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let panel = self?.panel, panel.isVisible else { return }
                panel.display()
                panel.invalidateShadow()
            }
        }
    }

    private func buildPanel() {
        panel = PanelWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 420),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .utilityWindow

        hosting = NSHostingView(rootView: RootView(model: model))
        hosting.sizingOptions = []
        hosting.autoresizingMask = [.width, .height]
        hosting.wantsLayer = true
        applyPanelLook()
    }

    private var panelLook: PanelStyle?

    /// The panel window for the chosen look: Liquid Glass today, frosted for Yosemite and Big Sur, and for the
    /// older looks a see-through window whose surface, edges and shadow the content draws itself.
    private func applyPanelLook() {
        let look = model.settings.panelStyle.resolved
        guard look != panelLook, let panel, let hosting else { return }
        panelLook = look
        hosting.removeFromSuperview()
        let radius: CGFloat
        switch look {
        case .glass: radius = Self.cornerRadius
        case .bigSur: radius = 12
        case .yosemite: radius = 5
        default: radius = 0
        }
        // Clip everything (scroll view, scroll bar) to the panel's rounded shape, so no square corner pokes out.
        hosting.layer?.cornerRadius = radius
        hosting.layer?.cornerCurve = .continuous
        hosting.layer?.masksToBounds = radius > 0
        panel.hasShadow = look != .macintosh && look != .platinum      // those draw a one-point shadow of their own
        panel.appearance = look.forcesLight ? NSAppearance(named: .aqua) : nil
        switch look {
        case .glass: panel.contentView = roundedGlass(around: hosting, cornerRadius: radius, fallback: .popover)
        case .bigSur, .yosemite:
            let fx = roundedFrost(around: hosting, cornerRadius: radius)
            (fx as? NSVisualEffectView)?.material = look == .yosemite ? .menu : .popover
            panel.contentView = fx
        default: panel.contentView = clearBacking(around: hosting)
        }
        if panel.isVisible { refreshShadow() }
    }

    @objc private func statusItemClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            closePanel()
            let menu = NSMenu()
            menu.addItem(withTitle: "Prism Options…", action: #selector(openOptions), keyEquivalent: "").target = self
            menu.addItem(withTitle: "Display Settings…", action: #selector(openDisplaySettings), keyEquivalent: "").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "Quit Prism", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
            return
        }
        panel.isVisible ? closePanel() : showPanel(atPointer: model.settings.openOnClickedScreen)
    }

    // MARK: Settings

    private var pendingClamshell: DispatchWorkItem?
    private var levelTimer: Timer?

    private func settingsChanged(_ old: PrismSettings, _ new: PrismSettings) {
        if old.shortcut != new.shortcut {
            HotKey.shared.register(new.shortcut)
            model.shortcutAvailable = HotKey.shared.available
        }
        if old.dimFloor != new.dimFloor { ExternalBrightness.shared.setDimFloor(new.dimFloor) }
        if new.checkForUpdates && !old.checkForUpdates { Updater.shared.check() }
        if old.brightnessKeys != new.brightnessKeys || old.keySource != new.keySource
            || old.upKeyCombo != new.upKeyCombo || old.downKeyCombo != new.downKeyCombo { configureKeys() }
        else if old.keysAllScreens != new.keysAllScreens { BrightnessKeys.shared.update() }
        if !new.showBrightnessHUD { BrightnessHUD.shared.hide() }
        if old.panelStyle != new.panelStyle { applyPanelLook() }
        if old.softwareOnly != new.softwareOnly {
            ExternalBrightness.shared.reprobe()
            model.refreshDisplays()
        }
        if old.batteryLimit != new.batteryLimit || old.idleSleep != new.idleSleep {
            // Wait until the slider settles: dragging past today's charge mustn't sleep the Mac mid-drag.
            pendingClamshell?.cancel()
            let work = DispatchWorkItem {
                ClamshellKeeper.shared.batteryLimit = PrismSettings.current.batteryLimit
                ClamshellKeeper.shared.idleSleep = PrismSettings.current.idleSleep
                ClamshellKeeper.shared.evaluate()
            }
            pendingClamshell = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
        }
        applyMenuBar()
    }

    /// A brightness key for monitors Prism dims: glide each one a step and show the bar on the screen being changed.
    private func brightnessKey(up: Bool, fine: Bool, targets: [CGDirectDisplayID]) {
        BrightnessKeys.respond(up: up, fine: fine, targets: targets, model: model, settings: model.settings)
        if model.settings.showLevelInMenuBar {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.applyMenuBar() }
        }
    }

    /// Shows the bar where it's now set to appear, at the current level, after its position or look changes in settings.
    private func previewHUD() {
        let s = model.settings
        guard s.showBrightnessHUD else { return }
        let pointer = BrightnessKeys.displayUnderPointer()
        let ids = model.externals.map(\.id)
        if let id = ids.first(where: { $0 == pointer }) ?? ids.first {
            BrightnessHUD.shared.show(level: ExternalBrightness.shared.value(id), on: pointer ?? id, position: s.hudPosition)
        } else if let b = model.builtIn, let level = BuiltInBrightness.get(b.id) {
            BrightnessHUD.shared.show(level: level, on: pointer ?? b.id, position: s.hudPosition)   // no monitor: show it on the Mac
        }
    }

    /// The menu bar icon: the chosen symbol, a dot while the lid hold is on, and optionally the brightness.
    func applyMenuBar() {
        guard let button = statusItem?.button else { return }
        let s = model.settings
        let marked = s.markLidHold && ClamshellKeeper.shared.status == .active
        button.image = MenuBarIcon.image(symbol: s.icon, marked: marked)
        if s.showLevelInMenuBar, let level = menuBarLevel() {
            statusItem.length = NSStatusItem.variableLength
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            button.title = " \(Int((level * 100).rounded()))%"
        } else {
            button.title = ""
            button.imagePosition = .imageOnly
            statusItem.length = marked ? NSStatusItem.variableLength : NSStatusItem.squareLength
        }
        if s.showLevelInMenuBar, levelTimer == nil {
            levelTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.applyMenuBar() }
        } else if !s.showLevelInMenuBar, let t = levelTimer {
            t.invalidate(); levelTimer = nil
        }
    }

    private func menuBarLevel() -> Double? {
        if let b = model.builtIn, let v = BuiltInBrightness.get(b.id) { return v }
        if let e = model.externals.first { return ExternalBrightness.shared.value(e.id) }
        return nil
    }

    @objc private func openOptions() { showPanel(); model.page = .options }
    @objc private func openDisplaySettings() { model.openDisplaySettings() }

    private var anchorToPointer = false

    func showPanel(atPointer: Bool = false) {
        anchorToPointer = atPointer
        model.page = .main
        model.refreshDisplays()
        hosting.layoutSubtreeIfNeeded()
        let fitting = hosting.fittingSize
        place(fitting.height > 100 ? fitting : contentSize)
        panel.orderFrontRegardless()
        panel.makeKey()
        refreshShadow()
        statusItem.button?.highlight(true)

        checkForUpdatesIfDue(force: false)
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.model.refresh() }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.closePanel()
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.keyCode == 53 else { return event }   // Escape
            if self.model.page != .main { self.model.page = .main } else { self.closePanel() }
            return nil
        }
    }

    func closePanel() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        statusItem.button?.highlight(false)
        refreshTimer?.invalidate(); refreshTimer = nil
        if let m = clickMonitor { NSEvent.removeMonitor(m); clickMonitor = nil }
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
        model.page = .main
    }

    private func place(_ size: CGSize) {
        guard let button = statusItem.button, let window = button.window else { return }
        var item = window.convertToScreen(button.convert(button.bounds, to: nil))
        var screen = window.screen ?? NSScreen.main ?? NSScreen.screens[0]
        // With several displays each menu bar shows the icon; open under the one that was clicked.
        let mouse = NSEvent.mouseLocation
        if anchorToPointer, let clicked = NSScreen.screens.first(where: { $0.frame.contains(mouse) }), clicked != screen {
            screen = clicked
            item = NSRect(x: mouse.x - item.width / 2, y: clicked.visibleFrame.maxY, width: item.width, height: 0)
        }
        let visible = screen.visibleFrame
        let top = min(item.minY - 6, visible.maxY)
        let available = max(top - visible.minY - 8, 200)
        if abs(model.maxPanelHeight - available) > 0.5 { model.maxPanelHeight = available }
        let width = max(size.width, 320), height = min(max(size.height, 60), available)
        var x = item.minX - 10
        x = min(max(x, visible.minX + 8), visible.maxX - width - 8)
        panel.setFrame(NSRect(x: x, y: top - height, width: width, height: height), display: true)
        refreshShadow()
    }

    private func fit(_ size: CGSize) {
        guard size.height > 0 else { return }
        contentSize = size
        if panel.isVisible {
            let f = panel.frame
            let height = min(size.height, model.maxPanelHeight)
            guard abs(f.height - height) > 0.5 else { return }
            panel.setFrame(NSRect(x: f.minX, y: f.maxY - height, width: f.width, height: height), display: true)
            refreshShadow()
        }
    }
}

