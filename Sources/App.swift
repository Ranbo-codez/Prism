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
            let image = NSImage(systemSymbolName: "sun.max", accessibilityDescription: "Prism display controls")
            image?.isTemplate = true
            button.image = image
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        buildPanel()

        model.onSizeChange = { [weak self] size in self?.fit(size) }
        ExternalBrightness.shared.onChange = { [weak self] in self?.model.refresh() }
        ClamshellKeeper.shared.onChange = { [weak self] in self?.model.refresh() }
        model.refreshDisplays()
        ClamshellKeeper.shared.start()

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

        // Development aid: writes what the open panel's content looks like (without the glass) to a PNG.
        DistributedNotificationCenter.default().addObserver(forName: .init("com.ranbirdhall.prism.debugsnap"), object: nil, queue: .main) { [weak self] note in
            guard let self, let path = note.object as? String, let view = self.panel.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            NSLog("Prism debugsnap panel=%@ hosting=%@ content=%@", NSStringFromRect(self.panel.frame),
                  NSStringFromRect(self.hosting.frame), NSStringFromSize(self.contentSize))
        }

        // Software dimming can be undone by ColorSync/Night Shift; check and re-apply cheaply.
        gammaTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
            ExternalBrightness.shared.verifySoftwareDimming()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        ClamshellKeeper.shared.releaseForQuit()
        CGDisplayRestoreColorSyncSettings()
    }

    private func displaysChanged() {
        pendingReconfigure?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.model.refreshDisplays()
            ClamshellKeeper.shared.evaluate()
        }
        pendingReconfigure = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    // MARK: Panel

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

        let container: NSView
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = 22
            glass.contentView = hosting
            container = glass
        } else {
            let fx = NSVisualEffectView()
            fx.material = .popover
            fx.blendingMode = .behindWindow
            fx.state = .active
            fx.wantsLayer = true
            fx.layer?.cornerRadius = 16
            fx.layer?.masksToBounds = true
            hosting.frame = fx.bounds
            fx.addSubview(hosting)
            container = fx
        }
        panel.contentView = container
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
        panel.isVisible ? closePanel() : showPanel(atPointer: true)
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
        statusItem.button?.highlight(true)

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
        let width = max(size.width, 320), height = max(size.height, 60)
        var x = item.minX - 10
        x = min(max(x, visible.minX + 8), visible.maxX - width - 8)
        let top = min(item.minY - 6, visible.maxY)
        panel.setFrame(NSRect(x: x, y: top - height, width: width, height: height), display: true)
    }

    private func fit(_ size: CGSize) {
        guard size.height > 0 else { return }
        contentSize = size
        if panel.isVisible {
            let f = panel.frame
            guard abs(f.height - size.height) > 0.5 else { return }
            panel.setFrame(NSRect(x: f.minX, y: f.maxY - size.height, width: f.width, height: size.height), display: true)
        }
    }
}
