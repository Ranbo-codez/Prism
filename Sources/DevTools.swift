import ColorSync
import CryptoKit
import IOKit.hid
import AppKit
import Carbon
import SwiftUI

/// Command-line helpers used while developing and testing Prism.
///   Prism --selftest          read-only report of everything Prism can see
///   Prism --selftest-write    flips each setting and puts it back, reporting PASS/FAIL
///   Prism --snapshot out.png [main|builtIn|external|iPad|options]
///   Prism --ax-dump [file]    dumps Control Center's Display panel (needs Accessibility)
///   Prism --icon dir.iconset  renders the app icon
enum DevTools {
    /// Waits while the app keeps working: timers, and events such as hot keys, which only arrive through the app's
    /// own event loop.
    static func spin(_ seconds: Double) {
        let app = NSApplication.shared
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            // Timers run at full speed here; then any waiting events (hot keys among them) are handled.
            RunLoop.main.run(mode: .default, before: min(end, Date().addingTimeInterval(0.005)))
            while let e = app.nextEvent(matching: .any, until: .distantPast, inMode: .default, dequeue: true) { app.sendEvent(e) }
        }
    }

    static func report() {
        let model = Model()
        model.refreshDisplays()
        spin(2.5)            // let the DDC probe finish
        model.refresh()
        print("Displays:")
        for d in model.displays {
            let kind = d.isBuiltIn ? "built-in" : d.isSidecar ? "Sidecar" : d.isAirPlay ? "AirPlay" : "external"
            print("  [\(d.id)] \(d.name) — \(kind)\(d.isMain ? ", main" : "")\(d.mirrors != 0 ? ", mirrors \(d.mirrors)" : "")")
            print("      colour profile: \(ColorProfiles.currentProfileName(for: d.id) ?? "?")"
                  + (ColorProfiles.customProfileURL(for: d.id).map { " (custom: \($0.lastPathComponent))" } ?? " (display default)"))
        }
        if let b = model.builtIn {
            print("Built-in brightness: \(String(format: "%.3f", model.builtInBrightness))")
            print("Active preset: \(model.activePreset?.name ?? "none")")
            print("Presets: \(DisplayCatalog.shared.presets(for: b.id).map(\.name).joined(separator: "; "))")
        }
        for d in model.externals {
            print("External \(d.name): brightness \(String(format: "%.2f", model.externalBrightness[d.id] ?? -1)) via \(model.externalMethod[d.id].map { "\($0)" } ?? "?")")
            let id = Identity.monitor(d.id, fallbackName: d.name)
            print("    identified: \([id.maker, id.model].compactMap { $0 }.joined(separator: " ")) — \(id.summary)")
            print("    gamut: \(id.coverageText ?? "not reported")  white: \(id.gamut.map { ScreenCard.kelvinText($0.whiteKelvin) } ?? "?")  made: \(id.made ?? "?")  HDR: \(id.hdr ?? "no")")
        }
        let mac = Identity.mac()
        print("Mac: \(mac.name) · \(mac.chip ?? "?")")
        print("Dark Mode: \(model.darkMode)  Night Shift: \(model.nightShift) (supported \(model.nightShiftSupported), warmth \(String(format: "%.2f", model.nightShiftWarmth)))  True Tone: \(model.trueTone) (available \(model.trueToneAvailable))")
        print("iPads: " + (model.iPads.isEmpty ? "none" : model.iPads.map { "\($0.name) [\($0.model)]\($0.connected ? " connected" : "")" }.joined(separator: ", ")))
        print("Accessibility trusted: \(KeyboardMouseLink.isTrusted)")
        let power = ClamshellKeeper.power()
        print("Clamshell: enabled=\(ClamshellKeeper.shared.enabled) helper=\(ClamshellKeeper.shared.helperInstalled) SleepDisabled=\(ClamshellKeeper.sleepDisabled) lidClosed=\(ClamshellKeeper.lidClosed) onAC=\(power.onAC) battery=\(power.percent.map(String.init) ?? "?")% status=\(ClamshellKeeper.shared.status)")
        print("Installed display profiles: \(ColorProfiles.installedDisplayProfiles().count)")
    }

    /// Applies a warm white to each external display through the per-channel gamma path, checks the
    /// table, then restores ColorSync's own table. Saved Prism settings are not touched.
    /// Drives the running Prism through Accessibility: opens the panel, goes to the first monitor's page and
    /// scrolls it, the way a person would. Needs Prism's Accessibility permission (run the installed copy).
    static func scrollTest() {
        func attr(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
            var v: CFTypeRef?
            return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
        }
        func children(_ e: AXUIElement) -> [AXUIElement] { attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
        func role(_ e: AXUIElement) -> String { attr(e, kAXRoleAttribute) as? String ?? "" }
        func text(_ e: AXUIElement) -> String {
            [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].compactMap { attr(e, $0) as? String }.joined(separator: " ")
        }
        func frame(_ e: AXUIElement) -> CGRect {
            var p = CGPoint.zero, s = CGSize.zero
            if let v = attr(e, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
            if let v = attr(e, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &s) }
            return CGRect(origin: p, size: s)
        }
        func all(_ e: AXUIElement, depth: Int = 0) -> [AXUIElement] {
            depth > 40 ? [] : [e] + children(e).flatMap { all($0, depth: depth + 1) }
        }
        func toggle() {
            DistributedNotificationCenter.default().postNotificationName(.init("com.ranbirdhall.prism.toggle"), object: nil, deliverImmediately: true)
        }
        guard AXIsProcessTrusted() else { print("FAIL  this copy of Prism isn't allowed to use Accessibility"); return }
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.ranbirdhall.prism")
            .first(where: { $0.processIdentifier != getpid() }) else { print("FAIL  Prism isn't running"); return }
        // The name from NSScreen, without starting Prism's own display handling in this test process.
        func displayID(_ s: NSScreen) -> CGDirectDisplayID { (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0 }
        guard let monitor = NSScreen.screens.first(where: { CGDisplayIsBuiltin(displayID($0)) == 0 }).map({ (name: $0.localizedName, id: displayID($0)) })
        else { print("SKIP  no external monitor"); return }
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(ax, 2)
        var windows = attr(ax, kAXWindowsAttribute) as? [AXUIElement] ?? []
        if windows.isEmpty { toggle(); spin(1); windows = attr(ax, kAXWindowsAttribute) as? [AXUIElement] ?? [] }
        guard let panel = windows.first else { print("FAIL  panel didn't open"); return }
        defer { if !CommandLine.arguments.contains("--keep-open") { toggle() } }
        guard let row = all(panel).first(where: { role($0) == kAXButtonRole as String && all($0).contains { text($0).contains(monitor.name) } })
        else { print("FAIL  no row for the monitor"); return }
        let home = frame(panel)
        AXUIElementPerformAction(row, kAXPressAction as CFString)
        spin(1.0)
        let screen = NSScreen.screens.first { $0.frame.contains(CGPoint(x: frame(panel).midX, y: NSScreen.screens[0].frame.maxY - frame(panel).midY)) } ?? NSScreen.screens[0]
        let visibleTop = NSScreen.screens[0].frame.maxY - screen.visibleFrame.maxY
        let visibleBottom = NSScreen.screens[0].frame.maxY - screen.visibleFrame.minY
        let f = frame(panel)
        print(String(format: "      panel %.0f pt tall, top %.0f → bottom %.0f; screen's usable area ends at %.0f", f.height, f.minY, f.maxY, visibleBottom))
        var failures = 0
        func check(_ ok: Bool, _ t: String) { print((ok ? "PASS  " : "FAIL  ") + t); if !ok { failures += 1 } }
        check(f.maxY <= visibleBottom + 1 && f.minY >= visibleTop - 30, "monitor page fits on the screen")
        check(abs(f.height - home.height) < 1 && abs(f.minY - home.minY) < 1,
              String(format: "monitor page is the same size as the home menu (%.0f pt → %.0f pt)", home.height, f.height))
        guard let area = all(panel).first(where: { role($0) == kAXScrollAreaRole as String }) else {
            check(false, "monitor page has a scroll area"); return
        }
        check(true, "monitor page has a scroll area")
        // The colour-profile list is the last thing on the page: is it on screen, before and after scrolling?
        func lastSectionBottom() -> CGFloat {
            all(area).filter { role($0) == kAXScrollAreaRole as String }.dropFirst().map { frame($0).maxY }.max()
                ?? all(area).filter { role($0) == kAXStaticTextRole as String }.map { frame($0).maxY }.max() ?? 0
        }
        let before = lastSectionBottom()
        check(before > frame(area).maxY + 1, String(format: "page is taller than the panel (ends %.0f pt below it)", before - frame(area).maxY))
        guard let bar = children(area).first(where: { role($0) == kAXScrollBarRole as String }) else {
            check(false, "panel has a scroll bar"); print("\(failures) FAILED"); return
        }
        AXUIElementSetAttributeValue(bar, kAXValueAttribute as CFString, NSNumber(value: 1.0))
        spin(0.6)
        let after = lastSectionBottom()
        check(after <= frame(area).maxY + 1, String(format: "scrolling to the end brings the colour profiles fully into view (%.0f → %.0f, panel ends %.0f)", before, after, frame(area).maxY))
        AXUIElementSetAttributeValue(bar, kAXValueAttribute as CFString, NSNumber(value: 0.0))
        print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
    }

    /// Renders every menu bar icon, plain and with the lid-hold dot, to check the drawing.
    static func menuBarTest(dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let cell = NSSize(width: 44, height: 24)
        let sheet = NSImage(size: NSSize(width: cell.width * CGFloat(PrismSettings.icons.count) + 80, height: cell.height * 2), flipped: true) { _ in
            for (row, marked) in [false, true].enumerated() {
                for (i, icon) in PrismSettings.icons.enumerated() {
                    let img = MenuBarIcon.image(symbol: icon.symbol, marked: marked)
                    let tinted = NSImage(size: img.size, flipped: false) { r in
                        img.draw(in: r); NSColor.white.set(); r.fill(using: .sourceAtop); return true
                    }
                    tinted.draw(in: NSRect(x: CGFloat(i) * cell.width + (cell.width - img.size.width) / 2,
                                           y: CGFloat(row) * cell.height + (cell.height - img.size.height) / 2,
                                           width: img.size.width, height: img.size.height))
                }
                let label = NSAttributedString(string: "62%", attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular), .foregroundColor: NSColor.white])
                label.draw(at: NSPoint(x: cell.width * CGFloat(PrismSettings.icons.count) + 8, y: CGFloat(row) * cell.height + 3))
            }
            return true
        }
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(sheet.size.width * 3), pixelsHigh: Int(sheet.size.height * 3),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = sheet.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor(white: 0.12, alpha: 1).setFill(); NSRect(origin: .zero, size: sheet.size).fill()
        sheet.draw(at: .zero, from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/menubar-icons.png"))
        print("Wrote \(dir)/menubar-icons.png")
    }

    /// Brightness keys: which monitor a press is for, the step sizes, the stored setting, and (when this copy of Prism
    /// may use Accessibility) a live run: synthetic brightness keys must be taken by Prism, never reach macOS, step
    /// the monitor under the pointer and show the bar on it. The monitor's brightness is put back afterwards.
    @MainActor static func keysTest(dir: String?) {
        var failures = 0
        func check(_ ok: Bool, _ text: String) { print((ok ? "PASS  " : "FAIL  ") + text); if !ok { failures += 1 } }
        typealias C = BrightnessKeys.Context
        let a: CGDirectDisplayID = 10, b: CGDirectDisplayID = 11, mac: CGDirectDisplayID = 1, xdr: CGDirectDisplayID = 5, pad: CGDirectDisplayID = 20
        func d(_ mode: KeyControl, lidOpen: Bool, pointer: CGDirectDisplayID?, _ ctl: [CGDirectDisplayID] = [10, 11], all: Bool = false) -> [CGDirectDisplayID]? {
            BrightnessKeys.decide(C(mode: mode, builtInActive: lidOpen, pointer: pointer, controllable: ctl, native: [mac, xdr], allScreens: all))
        }
        func e(_ mode: KeyControl, lidOpen: Bool, _ ctl: [CGDirectDisplayID] = [10, 11], native: Set<CGDirectDisplayID> = [mac, xdr]) -> [CGDirectDisplayID]? {
            BrightnessKeys.everyScreen(C(mode: mode, builtInActive: lidOpen, pointer: mac, controllable: ctl, native: native, allScreens: false))
        }
        check(e(.always, lidOpen: true) == [a, b, mac, xdr], "⇧: every screen at once, the Mac's own and Apple displays included")
        check(e(.lidClosed, lidOpen: true) == [a, b, mac, xdr], "⇧ works in Lid closed mode too, with the lid open")
        check(e(.always, lidOpen: false, native: []) == [a, b], "⇧ with the lid closed: every monitor")
        check(e(.always, lidOpen: true, []) == nil && e(.off, lidOpen: true) == nil, "⇧ is macOS's own with no monitor for Prism, or with the keys off")
        check(d(.off, lidOpen: false, pointer: a) == nil, "Off: every press goes to macOS")
        check(d(.lidClosed, lidOpen: true, pointer: a) == nil, "Lid closed mode, lid open: macOS keeps the keys")
        check(d(.lidClosed, lidOpen: false, pointer: a) == [a], "Lid closed: the monitor under the pointer")
        check(d(.lidClosed, lidOpen: false, pointer: b) == [b], "Lid closed: the other monitor when the pointer is there")
        check(d(.lidClosed, lidOpen: false, pointer: pad) == [a], "Lid closed, pointer on an iPad: the first monitor")
        check(d(.lidClosed, lidOpen: false, pointer: a, all: true) == [a, b], "Every monitor at once")
        check(d(.lidClosed, lidOpen: false, pointer: xdr) == nil, "An Apple display under the pointer: macOS dims it")
        check(d(.lidClosed, lidOpen: false, pointer: a, []) == nil, "No monitor Prism can dim: macOS keeps the keys")
        check(d(.always, lidOpen: true, pointer: mac) == nil, "Always, pointer on the Mac's screen: macOS dims it")
        check(d(.always, lidOpen: true, pointer: b) == [b], "Always, pointer on a monitor: that monitor")
        check(d(.always, lidOpen: true, pointer: pad) == nil, "Always, pointer on an iPad, lid open: macOS dims the Mac")
        check(d(.always, lidOpen: true, pointer: mac, all: true) == nil, "Every monitor at once still leaves the Mac's screen to macOS")

        let st = BrightnessKeys.step
        check(st(0.5, true, 16, false) == 0.5625 && st(0.5, false, 16, false) == 0.4375, "One press is a sixteenth")
        check(st(0.53, true, 16, false) == 0.5625 && st(0.53, false, 16, false) == 0.5, "Between steps, a press lands on the next step")
        check(st(1, true, 16, false) == 1 && st(0, false, 16, false) == 0, "Stops at full and at dark")
        check(st(0.5, true, 16, true) == 0.515625, "⌥⇧ moves a quarter step")
        check(st(0.5, false, 8, false) == 0.375 && st(0.5, true, 32, false) == 0.53125, "8 and 32 steps")
        var level = 0.0
        for _ in 0..<16 { level = st(level, true, 16, false) }
        check(level == 1, "16 presses go from dark to full")

        func decode(_ json: String) -> PrismSettings? { try? JSONDecoder().decode(PrismSettings.self, from: Data(json.utf8)) }
        let old = decode(#"{"batteryLimit":30}"#)
        check(old?.brightnessKeys == .always && old?.keySource == .brightness && old?.keySteps == 16 && old?.showBrightnessHUD == true
              && old?.hudPosition == .topCenter, "Settings saved by Prism 1.1 get the brightness-key defaults (Always, the brightness keys)")
        check(decode(#"{"brightnessKeys":"lidClosed"}"#)?.brightnessKeys == .always,
              "Settings from 1.2 to 1.3.0 with the old default, Lid closed, move to Always")
        check(decode(#"{"brightnessKeys":"lidClosed","keySource":"brightness"}"#)?.brightnessKeys == .lidClosed,
              "Lid closed chosen in 1.3.1 or later stays Lid closed")
        check(decode(#"{"brightnessKeys":"off"}"#)?.brightnessKeys == .off, "Off stays off")
        let odd = decode(#"{"brightnessKeys":"sometimes","keySteps":7,"hudPosition":"left","keySource":"telepathy"}"#)
        check(odd?.brightnessKeys == .always && odd?.keySteps == 16 && odd?.hudPosition == .topCenter && odd?.keySource == .brightness,
              "Unknown stored values fall back to defaults")
        let plain = decode(#"{"keySource":"custom","upKeyCombo":{"key":0,"modifiers":0,"label":"A"},"downKeyCombo":{"key":125,"modifiers":6144,"label":"⌃⌥↓"}}"#)
        check(plain?.upKeyCombo == nil && plain?.downKeyCombo == KeyRecorder.suggestedDown, "A stored key that would block typing (A on its own) is dropped")

        func combo(_ code: UInt16, _ flags: NSEvent.ModifierFlags, _ chars: String) -> KeyCombo? {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                             characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code).map(KeyCombo.init(event:))
        }
        func sys(_ code: Int, _ state: Int, subtype: Int16 = 8) -> CGEvent? {
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                               subtype: subtype, data1: (code << 16) | (state << 8), data2: -1)?.cgEvent
        }
        let bd = sys(3, 0xA).flatMap(BrightnessKeys.specialBrightnessKey), bu = sys(2, 0xB).flatMap(BrightnessKeys.specialBrightnessKey)
        check(bd?.up == false && bd?.keyDown == true && bu?.up == true && bu?.keyDown == false, "Special keys: brightness down and up are recognised, going down and coming up")
        check(sys(0, 0xA).flatMap(BrightnessKeys.specialBrightnessKey) == nil && sys(7, 0xA).flatMap(BrightnessKeys.specialBrightnessKey) == nil
              && sys(16, 0xA).flatMap(BrightnessKeys.specialBrightnessKey) == nil, "Volume, mute and play aren't (they always go straight on)")
        check(sys(3, 0xA, subtype: 7).flatMap(BrightnessKeys.specialBrightnessKey) == nil, "Nor is anything that isn't a special key")
        check(combo(126, [.control, .option], "") == KeyRecorder.suggestedUp, "⌃⌥↑ is recorded as key 126 with ⌃⌥")
        check(combo(107, [], "")?.label == "F14" && combo(107, [], "")?.isAllowed == true, "F14 on its own is allowed")
        check(combo(0, [], "a")?.isAllowed == false && combo(0, [.shift], "a")?.isAllowed == false, "A letter alone, or with only ⇧, isn't (it would stop typing)")
        check(combo(0, [.command, .shift], "a")?.label == "⇧⌘A" && combo(0, [.command, .shift], "a")?.isAllowed == true, "⇧⌘A is allowed and shown as ⇧⌘A")
        check(decode(#"{"hudPosition":"bottomRight"}"#)?.hudPosition == .bottomRight && decode(#"{"hudPosition":"center"}"#)?.hudPosition == .center,
              "Every bar position is stored by name")
        var s = PrismSettings.defaults
        s.brightnessKeys = .lidClosed; s.keySteps = 32; s.keysAllScreens = true; s.hudPosition = .bottomCenter
        s.keySource = .custom; s.upKeyCombo = KeyRecorder.suggestedUp; s.downKeyCombo = KeyRecorder.suggestedDown
        let round = (try? JSONEncoder().encode(s)).flatMap { try? JSONDecoder().decode(PrismSettings.self, from: $0) }
        check(round == s, "Brightness-key settings survive saving and loading")

        let screen = NSRect(x: 0, y: 0, width: 1920, height: 1055)
        let tr = BrightnessHUD.frame(in: screen, position: .topRight)
        check(tr.maxX <= screen.maxX - 8 && tr.maxY <= screen.maxY - 6 && tr.size == BrightnessHUDView.size, "The bar sits inside the top-right corner")
        check(abs(BrightnessHUD.frame(in: screen, position: .topCenter).midX - screen.midX) < 1, "Top centre is centred")
        let frames = HUDPosition.allCases.map { BrightnessHUD.frame(in: screen, position: $0) }
        check(frames.allSatisfy { screen.contains($0) } && Set(frames.map { "\($0.minX),\($0.minY)" }).count == 9,
              "All nine positions are on screen and in different places")
        check(HUDPosition.allCases.allSatisfy { HUDPosition.at(row: $0.row, column: $0.column) == $0 } && HUDPosition.at(row: 1, column: 1) == .center,
              "The position picker's grid maps to the right spots")

        // The glide, on a made-up display: in-between levels, no overshoot, lands exactly, and redirects smoothly.
        let glide = BrightnessGlide.shared
        var seen: [Double] = []
        glide.go(9999, from: 0.5, to: 0.4375) { seen.append($0) }
        spin(0.05)
        let early = seen.last ?? 0.5
        check(early < 0.5 && early > 0.4375, String(format: "A step glides: %.3f on the way from 0.500 to 0.438", early))
        glide.go(9999, from: early, to: 0.375) { seen.append($0) }   // a second press mid-glide
        spin(0.5)
        check(seen.last == 0.375 && !glide.isGliding, "A second press mid-glide carries on to the new level and lands on it exactly")
        check(zip(seen, seen.dropFirst()).allSatisfy { $1 <= $0 } && (seen.min() ?? 0) >= 0.375,
              "Never jumps back or overshoots on the way (\(seen.count) frames)")
        check(seen.count >= 8, "Enough frames to look smooth (\(seen.count) in the glide)")

        if let dir {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            for (name, value) in [("full", 1.0), ("half", 0.5), ("quarter-step", 0.296875), ("dark", 0.0)] {
                let state = HUDLevel(); state.level = value
                let size = BrightnessHUDView.size
                let view = ZStack {
                    Color(white: 0.11)
                    Capsule().fill(Color(red: 0.34, green: 0.35, blue: 0.38))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                        .frame(width: size.width, height: size.height)
                    BrightnessHUDView(state: state)
                }
                .frame(width: size.width + 40, height: size.height + 40)
                .environment(\.colorScheme, .dark)
                let r = ImageRenderer(content: view); r.scale = 1
                if let cg = r.cgImage, let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: "\(dir)/hud-\(name).png"))
                }
            }
            print("Wrote the bar at four levels to \(dir)")
        }

        live: do {
            let model = Model()
            model.refreshDisplays()
            spin(3)   // let the monitor's DDC check finish
            var settings = PrismSettings.defaults
            let keys = BrightnessKeys.shared
            keys.decide = { BrightnessKeys.targets(model: model, settings: settings) }
            keys.everyScreen = { BrightnessKeys.everyScreen(model: model, settings: settings) }
            var presses: [(up: Bool, fine: Bool)] = []
            var lastTargets: [CGDirectDisplayID] = []
            keys.onPress = { up, fine, targets in
                presses.append((up, fine))
                lastTargets = targets
                BrightnessKeys.respond(up: up, fine: fine, targets: targets, model: model, settings: settings)
            }
            guard let target = BrightnessKeys.targets(model: model, settings: settings)?.first else {
                print("SKIP  live keys: put the pointer on a monitor Prism dims, then run this again"); break live
            }
            let shortcuts = SystemBrightnessShortcuts.ids
            check(SystemBrightnessShortcuts.available && SystemBrightnessShortcuts.ids(for: [144, 145]).count == 4,
                  "macOS's own brightness shortcuts are found (\(shortcuts))")
            let usesF14 = SystemBrightnessShortcuts.macOSUses(107)
            print("INFO  macOS \(usesF14 ? "uses" : "doesn't use") F14 / F15 for brightness here")
            let wereOn = shortcuts.map(SystemBrightnessShortcuts.enabled)
            var ids = [CGDirectDisplayID](repeating: 0, count: 16); var n: UInt32 = 0
            CGGetOnlineDisplayList(16, &ids, &n)
            let builtIn = ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 }
            let lidOpen = BrightnessKeys.builtInActive()
            let macBefore = builtIn.flatMap { BuiltInBrightness.get($0) }
            func macLevel() -> Double? { builtIn.flatMap { BuiltInBrightness.get($0) } }
            func restoreMac() { if let builtIn, let macBefore { BuiltInBrightness.set(builtIn, macBefore); spin(0.3) } }

            keys.configure(enabled: true, source: .brightness, up: nil, down: nil)
            check(keys.isArmed, "With the pointer on a monitor, Prism takes the two brightness keys")
            check(shortcuts.allSatisfy { !SystemBrightnessShortcuts.enabled($0) }, "…and pauses macOS's own brightness shortcuts meanwhile")
            func ownTaps() -> [CGEventTapInformation] {
                var count: UInt32 = 0
                CGGetEventTapList(0, nil, &count)
                var taps = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(count))
                CGGetEventTapList(count, &taps, &count)
                return taps.prefix(Int(count)).filter { $0.tappingProcess == getpid() }
            }
            let trusted = AXIsProcessTrusted()
            if trusted {
                let mine = ownTaps()
                check(keys.isWatchingSpecialKeys && mine.count == 1 && mine.allSatisfy { $0.eventsOfInterest == BrightnessKeys.specialKeysMask },
                      "Prism's one event tap asks only for special keys (brightness, volume, media), never key presses")
            } else {
                print("SKIP  special keys: this copy of Prism doesn't have Accessibility")
            }

            let src = CGEventSource(stateID: .hidSystemState)
            func post(_ key: CGKeyCode, _ flags: CGEventFlags, down: Bool) {
                let e = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: down)
                e?.flags = flags
                e?.post(tap: .cghidEventTap)
            }
            func tap(_ key: CGKeyCode, _ flags: CGEventFlags = .maskSecondaryFn) { post(key, flags, down: true); post(key, flags, down: false) }
            func level() -> Double { ExternalBrightness.shared.value(target) }
            func next(_ v: Double, up: Bool, fine: Bool = false) -> Double { BrightnessKeys.step(from: v, up: up, steps: 16, fine: fine) }

            let before = level()
            tap(145); spin(0.6)
            let afterDown = level()
            check(presses.count == 1 && presses.first?.up == false && abs(afterDown - next(before, up: false)) < 0.0001,
                  String(format: "Brightness down (key code 145, as a Magic Keyboard sends it) steps the monitor down (%.0f%% → %.0f%%)", before * 100, afterDown * 100))
            if lidOpen, let m = macLevel(), let macBefore {
                check(abs(m - macBefore) < 0.001, "With the lid open, the Mac's own screen doesn't dim along with it")
                if abs(m - macBefore) >= 0.001 { restoreMac() }
            }
            let screen = NSScreen.screens.first { BrightnessKeys.screenID($0) == target }
            check(BrightnessHUD.shared.isVisible && screen.map { $0.frame.contains(BrightnessHUD.shared.frame ?? .zero) } == true,
                  "The brightness bar shows on that monitor")
            if let screen, let f = BrightnessHUD.shared.frame {
                check(abs(f.midX - screen.visibleFrame.midX) < 1 && f.maxY > screen.visibleFrame.midY, "…at the top centre")
            }
            check(abs(BrightnessHUD.shared.level - afterDown) < 0.0001, "The bar's fill ends at the new level")
            tap(144); spin(0.6)
            check(presses.count == 2 && presses.last?.up == true && abs(level() - next(afterDown, up: true)) < 0.0001,
                  "Brightness up (key code 144) steps it back up")
            let f0 = level()
            tap(145, [.maskSecondaryFn, .maskAlternate, .maskShift]); spin(0.6)
            check(presses.last?.fine == true && abs(level() - next(f0, up: false, fine: true)) < 0.0001, "⌥⇧ with the key moves a quarter step")
            tap(144, [.maskSecondaryFn, .maskAlternate, .maskShift]); spin(0.6)
            check(abs(level() - f0) < 0.0001, "…and back")

            // F14 / F15: how many PC keyboards change brightness on a Mac (Scroll Lock and Pause).
            if usesF14 {
                let g0 = level()
                tap(107); spin(0.6)
                let g1 = level()
                check(abs(g1 - next(g0, up: false)) < 0.0001, String(format: "F14 steps the monitor down (%.0f%% → %.0f%%)", g0 * 100, g1 * 100))
                if lidOpen, let m = macLevel(), let macBefore {
                    check(abs(m - macBefore) < 0.001, String(format: "…and the Mac's own screen doesn't dim along with it (%.3f → %.3f)", macBefore, m))
                    restoreMac()
                }
                tap(113); spin(0.6)
                check(abs(level() - g0) < 0.0001, "F15 brightens it again")
                tap(107, [.maskSecondaryFn, .maskAlternate, .maskShift]); spin(0.6)
                check(abs(level() - next(g0, up: false, fine: true)) < 0.0001, "⌥⇧ F14 moves a quarter step")
                tap(113, [.maskSecondaryFn, .maskAlternate, .maskShift]); spin(0.6)
                check(abs(level() - g0) < 0.0001, "…and back")
            }

            // ⇧: every screen at once, the Mac's own included, one step each.
            let shiftFn: CGEventFlags = [.maskSecondaryFn, .maskShift]
            func everyScreenCheck(_ what: String, down: () -> Void, up: () -> Void) {
                let m0 = level(), mac0 = macLevel(), p0 = presses.count
                down(); spin(0.7)
                let m1 = level(), mac1 = macLevel()
                let macOK = mac0 == nil || mac1 == nil || abs(mac1! - next(mac0!, up: false)) < 0.002
                check(presses.count == p0 + 1 && lastTargets.contains(target) && abs(m1 - next(m0, up: false)) < 0.0001 && macOK,
                      String(format: "\(what) dims the monitor (%.0f%% → %.0f%%)", m0 * 100, m1 * 100)
                      + (mac0 != nil ? String(format: " and the Mac's own screen (%.3f → %.3f), one step each", mac0!, mac1 ?? -1) : ""))
                up(); spin(0.7)
                let macBack = mac0 == nil || abs((macLevel() ?? -1) - mac0!) < 0.002
                check(abs(level() - m0) < 0.0001 && macBack, "…and with brightness up, both come back")
                restoreMac()
            }
            everyScreenCheck("⇧ + brightness down (key code 145)", down: { tap(145, shiftFn) }, up: { tap(144, shiftFn) })
            if trusted {
                everyScreenCheck("⇧ + brightness down as a special key", down: { specialPress(up: false, [.shift]) }, up: { specialPress(up: true, [.shift]) })
            }
            if usesF14 { everyScreenCheck("⇧ + F14", down: { tap(107, shiftFn) }, up: { tap(113, shiftFn) }) }

            // Smooth: in-between levels while it glides, and quick presses add up exactly.
            let start = level()
            tap(145); spin(0.06)
            let midway = level()
            check(midway < start && midway > next(start, up: false),
                  String(format: "The monitor glides between steps (%.1f%% partway from %.1f%% to %.1f%%)", midway * 100, start * 100, next(start, up: false) * 100))
            tap(145); tap(145); spin(0.7)
            var expected = start
            for _ in 0..<3 { expected = next(expected, up: false) }
            check(abs(level() - expected) < 0.0001, String(format: "Three quick presses land exactly three steps down (%.0f%% → %.0f%%)", start * 100, expected * 100))
            check(abs(BrightnessHUD.shared.level - expected) < 0.0001, "…and the bar follows the monitor to the same level")
            for _ in 0..<3 { tap(144) }
            spin(0.7)
            check(abs(level() - start) < 0.0001, "Three quick presses back up return it exactly")

            // Special keys: how many keyboards send brightness, like volume and media keys.
            func special(up: Bool, _ mods: NSEvent.ModifierFlags = [], down: Bool) {
                let state = down ? 0xA00 : 0xB00
                let code = up ? BrightnessKeys.upCode : BrightnessKeys.downCode
                let e = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state)).union(mods),
                                           timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: (code << 16) | state, data2: -1)
                e?.cgEvent?.post(tap: .cghidEventTap)
            }
            func specialPress(up: Bool, _ mods: NSEvent.ModifierFlags = []) { special(up: up, mods, down: true); special(up: up, mods, down: false) }
            if trusted {
                let s0 = level(), ps = presses.count
                specialPress(up: false); spin(0.6)
                let s1 = level()
                check(presses.count == ps + 1 && abs(s1 - next(s0, up: false)) < 0.0001,
                      String(format: "Brightness down as a special key (how many keyboards send it) steps the monitor down (%.0f%% → %.0f%%)", s0 * 100, s1 * 100))
                if lidOpen, let m = macLevel(), let macBefore {
                    check(abs(m - macBefore) < 0.001, String(format: "…and the Mac's own screen doesn't dim along with it (%.3f → %.3f)", macBefore, m))
                    restoreMac()
                }
                specialPress(up: true); spin(0.6)
                check(abs(level() - s0) < 0.0001, "Brightness up as a special key brightens it again")
                specialPress(up: false, [.option, .shift]); spin(0.6)
                check(abs(level() - next(s0, up: false, fine: true)) < 0.0001, "⌥⇧ with a special key moves a quarter step")
                specialPress(up: true, [.option, .shift]); spin(0.6)
                check(abs(level() - s0) < 0.0001, "…and back")
            }

            // Holding a key repeats it; letting go stops it.
            let h0 = level(), p0 = presses.count
            post(145, .maskSecondaryFn, down: true); spin(1.3)
            post(145, .maskSecondaryFn, down: false); spin(0.5)
            let held = level(), heldPresses = presses.count - p0
            spin(0.5)
            check(heldPresses >= 4 && held < h0, "Holding brightness down keeps stepping (\(heldPresses) steps in 1.3 s)")
            check(abs(level() - held) < 0.0001, "Letting go stops it")
            model.setExternalBrightness(target, h0); spin(0.3)
            spin(BrightnessHUD.visibleFor + 0.6)
            check(!BrightnessHUD.shared.isVisible, "The bar fades away by itself")

            // When a press isn't for a monitor (here: Lid closed mode with the lid open), Prism lets go of the keys.
            if lidOpen, let macBefore {
                settings.brightnessKeys = .lidClosed
                keys.update()
                check(!keys.isArmed && keys.holdsEveryScreenKeys && shortcuts.allSatisfy(SystemBrightnessShortcuts.enabled)
                      && ownTaps().count == (trusted ? 1 : 0),
                      "When the keys aren't for a monitor, Prism holds only ⇧ + the keys, and macOS's brightness shortcuts are back on")
                let p1 = presses.count
                tap(145); spin(0.8)
                let m1 = macLevel() ?? macBefore
                check(presses.count == p1 && m1 < macBefore - 0.001,
                      String(format: "…so a press goes to macOS, which dims the Mac's own screen as usual (Prism took %d; Mac %.3f → %.3f)", presses.count - p1, macBefore, m1))
                restoreMac()
                if trusted {
                    let p2 = presses.count
                    specialPress(up: false); spin(0.8)
                    let m2 = macLevel() ?? macBefore
                    check(presses.count == p2 && m2 < macBefore - 0.001,
                          String(format: "…and so does a special-key press (Prism took %d; Mac %.3f → %.3f)", presses.count - p2, macBefore, m2))
                    restoreMac()
                }
                // ⇧ still changes every screen from here, and macOS doesn't also act on it (that would be two steps).
                everyScreenCheck("Here too, ⇧ + brightness down (key code 145)", down: { tap(145, shiftFn) }, up: { tap(144, shiftFn) })
                if trusted {
                    everyScreenCheck("Here too, ⇧ + brightness down as a special key", down: { specialPress(up: false, [.shift]) }, up: { specialPress(up: true, [.shift]) })
                }
                if usesF14 { everyScreenCheck("Here too, ⇧ + F14", down: { tap(107, shiftFn) }, up: { tap(113, shiftFn) }) }
                settings.brightnessKeys = .always
            }

            // Your own two keys.
            keys.configure(enabled: true, source: .custom, up: KeyRecorder.suggestedUp, down: KeyRecorder.suggestedDown)
            check(keys.isArmed && shortcuts.allSatisfy(SystemBrightnessShortcuts.enabled) && ownTaps().isEmpty,
                  "With your own keys, Prism takes ⌃⌥↑ and ⌃⌥↓, has no event tap, and leaves macOS's brightness keys alone")
            let c0 = level()
            // Arrow keys always arrive with the fn and keypad flags, as a real keyboard sends them.
            let arrows: CGEventFlags = [.maskControl, .maskAlternate, .maskSecondaryFn, .maskNumericPad]
            tap(125, arrows); spin(0.6)
            check(abs(level() - next(c0, up: false)) < 0.0001, "⌃⌥↓ dims the monitor")
            tap(126, arrows); spin(0.6)
            check(abs(level() - c0) < 0.0001, "⌃⌥↑ brightens it again")
            everyScreenCheck("⌃⌥⇧↓", down: { tap(125, arrows.union(.maskShift)) }, up: { tap(126, arrows.union(.maskShift)) })
            let p2 = presses.count
            tap(145); spin(0.6)
            check(presses.count == p2, "The brightness keys now go to macOS, not Prism")
            restoreMac()

            var blocker: EventHotKeyRef?
            let blocked = RegisterEventHotKey(111, UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x5465_7374, id: 1),
                                              GetApplicationEventTarget(), 0, &blocker) == noErr
            keys.configure(enabled: true, source: .custom, up: KeyCombo(key: 111, modifiers: UInt32(controlKey | optionKey), label: "⌃⌥F12"),
                           down: KeyRecorder.suggestedDown)
            if blocked {
                check(keys.conflict && !keys.isArmed, "Keys something else already uses are reported, and Prism takes neither")
            } else {
                print("SKIP  couldn't hold a key to test a clash")
            }
            if let blocker { UnregisterEventHotKey(blocker) }

            keys.configure(enabled: false, source: .brightness, up: nil, down: nil)
            check(!keys.isArmed && !keys.holdsEveryScreenKeys && ownTaps().isEmpty && shortcuts.map(SystemBrightnessShortcuts.enabled) == wereOn
                  && UserDefaults.standard.object(forKey: SystemBrightnessShortcuts.pausedKey) == nil,
                  "Turning the keys off lets go and leaves macOS's shortcuts exactly as they were")
            model.setExternalBrightness(target, before)
            spin(0.6)
            check(abs(level() - before) < 0.0001, String(format: "Brightness put back to %.0f%%", before * 100))
            if let builtIn, let macBefore { check(abs((BuiltInBrightness.get(builtIn) ?? -1) - macBefore) < 0.002, "The Mac's own screen is as it was") }
        }
        print(failures == 0 ? "All brightness-key checks passed" : "\(failures) check(s) failed")
    }

    /// Sends one simulated brightness key (down and up): key code 144 or 145 with fn (a Magic Keyboard on macOS 27),
    /// or with `special`, a special-key event like volume and media keys (how many keyboards send it).
    /// Run with `open` so Prism's own permission to send key presses applies.
    static func postBrightness(up: Bool, special: Bool = false) {
        for down in [true, false] {
            if special {
                let state = down ? 0xA00 : 0xB00
                let code = up ? BrightnessKeys.upCode : BrightnessKeys.downCode
                NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state)),
                                   timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: (code << 16) | state, data2: -1)?
                    .cgEvent?.post(tap: .cghidEventTap)
            } else {
                let e = CGEvent(keyboardEventSource: CGEventSource(stateID: .hidSystemState),
                                virtualKey: CGKeyCode(up ? BrightnessKeys.upKey : BrightnessKeys.downKey), keyDown: down)
                e?.flags = .maskSecondaryFn
                e?.post(tap: .cghidEventTap)
            }
        }
        print("Posted brightness \(up ? "up" : "down")\(special ? " as a special key" : "") (trusted: \(AXIsProcessTrusted()))")
    }

    /// For diagnosing keys that don't reach Prism: logs what special keys send, at the HID level and the session
    /// level, for `seconds`. Ordinary typing is never logged: letters, digits and punctuation show only as
    /// "ordinary key". Run with `open` so Prism's own Accessibility permission applies.
    /// With `hotKeys`, also does what Prism does when it holds the brightness keys (registers them and pauses
    /// macOS's own shortcuts), logs every press that reaches those hot keys and every change to the Mac's own
    /// screen brightness, and puts everything back at the end. Stop Prism first, so the two don't compete.
    static func watchKeys(seconds: Double, hotKeys: Bool = false) {
        func out(_ line: String) {
            let stamp = String(format: "%.2f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000))
            FileHandle.standardOutput.write(Data("\(stamp) \(line)\n".utf8))
        }
        out("watching for \(Int(seconds)) s; trusted: \(AXIsProcessTrusted())")
        let mask = (CGEventMask(1) << CGEventMask(14)) | (CGEventMask(1) << CGEventMask(CGEventType.keyDown.rawValue))
            | (CGEventMask(1) << CGEventMask(CGEventType.keyUp.rawValue)) | (CGEventMask(1) << CGEventMask(CGEventType.flagsChanged.rawValue))
        for (level, where_) in [(CGEventTapLocation.cghidEventTap, "hid"), (.cgSessionEventTap, "session")] {
            let label = UnsafeMutablePointer<Int>.allocate(capacity: 1)
            label.pointee = where_ == "hid" ? 0 : 1
            guard let tap = CGEvent.tapCreate(tap: level, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
                                              callback: { _, type, event, info in
                let place = info?.assumingMemoryBound(to: Int.self).pointee == 0 ? "hid    " : "session"
                let fn = event.flags.contains(.maskSecondaryFn) ? " fn" : ""
                var line: String?
                switch type {
                case .keyDown, .keyUp:
                    let code = event.getIntegerValueField(.keyboardEventKeycode)
                    let name = DevTools.keyNames[code].map { "\($0) [keycode \(code)]" } ?? "ordinary key"
                    let rep = event.getIntegerValueField(.keyboardEventAutorepeat) == 1 ? " repeat" : ""
                    let kb = event.getIntegerValueField(.keyboardEventKeyboardType)
                    let flags = code == 144 || code == 145 ? " flags=0x\(String(event.flags.rawValue, radix: 16))" : ""
                    line = "\(place) \(type == .keyDown ? "keyDown" : "keyUp  ") \(name)\(fn)\(rep) keyboard-type=\(kb)\(flags)"
                case .flagsChanged:
                    let code = event.getIntegerValueField(.keyboardEventKeycode)
                    line = "\(place) modifier \(DevTools.keyNames[code] ?? "keycode \(code)") flags=0x\(String(event.flags.rawValue, radix: 16))"
                default:
                    if type.rawValue == 14, let ns = NSEvent(cgEvent: event) {
                        if ns.subtype.rawValue == 7 { break }   // mouse buttons
                        let code = (ns.data1 & 0xFFFF_0000) >> 16, state = (ns.data1 & 0xFF00) >> 8
                        line = "\(place) system-defined subtype=\(ns.subtype.rawValue) code=\(code) state=0x\(String(state, radix: 16)) data1=0x\(String(ns.data1, radix: 16)) data2=\(ns.data2)\(fn)"
                    } else if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                        line = "\(place) tap disabled (\(type.rawValue))"
                    }
                }
                if let line {
                    let stamp = String(format: "%.2f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000))
                    FileHandle.standardOutput.write(Data("\(stamp) \(line)\n".utf8))
                }
                return Unmanaged.passUnretained(event)   // never changes or holds anything
            }, userInfo: label) else { out("couldn't create the \(where_) tap"); continue }
            CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            out("\(where_) tap ready")
        }
        // Did macOS itself react? New on-screen windows (such as its own brightness bar), by owner and size only.
        func overlays() -> Set<String> {
            let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]) ?? []
            return Set(list.compactMap { w in
                guard let layer = w[kCGWindowLayer as String] as? Int, layer > 0,
                      let owner = w[kCGWindowOwnerName as String] as? String, !["Wallpaper", "WindowManager", "Prism"].contains(owner),
                      let b = w[kCGWindowBounds as String] as? [String: Any] else { return nil }
                return "\(owner) layer \(layer) \(b["Width"] ?? "?")×\(b["Height"] ?? "?") at \(b["X"] ?? "?"),\(b["Y"] ?? "?")"
            })
        }
        var known = overlays()
        let poll = Timer(timeInterval: 0.1, repeats: true) { _ in
            let now = overlays()
            for w in now.subtracting(known) { out("window appeared: \(w)") }
            known = now
        }
        RunLoop.main.add(poll, forMode: .common)
        var refs: [EventHotKeyRef] = []
        var macPoll: Timer?
        if hotKeys {
            var specs = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))]
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                  MemoryLayout<EventHotKeyID>.size, nil, &id)
                let names = ["up", "down", "up ⌥⇧", "down ⌥⇧"]
                let stamp = String(format: "%.2f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000))
                FileHandle.standardOutput.write(Data("\(stamp) HOT KEY reached Prism: \(id.id < 4 ? names[Int(id.id)] : "?")\n".utf8))
                return noErr
            }, 1, &specs, nil, nil)
            let fine = UInt32(optionKey | shiftKey)
            for (i, (key, mods)) in [(UInt32(144), UInt32(0)), (145, 0), (144, fine), (145, fine)].enumerated() {
                var ref: EventHotKeyRef?
                let st = RegisterEventHotKey(key, mods, EventHotKeyID(signature: 0x4469_6167, id: UInt32(i)), GetApplicationEventTarget(), 0, &ref)
                if let ref { refs.append(ref) }
                out("registered hot key \(key) mods \(mods): \(st)")
            }
            SystemBrightnessShortcuts.pause(keys: [144, 145])
            out("paused macOS shortcuts \(SystemBrightnessShortcuts.ids): now \(SystemBrightnessShortcuts.ids.map(SystemBrightnessShortcuts.enabled))")
            var ids = [CGDirectDisplayID](repeating: 0, count: 16); var n: UInt32 = 0
            CGGetOnlineDisplayList(16, &ids, &n)
            if let mac = ids.prefix(Int(n)).first(where: { CGDisplayIsBuiltin($0) != 0 }) {
                var last = BuiltInBrightness.get(mac)
                out("Mac screen brightness: \(last.map { String(format: "%.3f", $0) } ?? "n/a")")
                let t = Timer(timeInterval: 0.05, repeats: true) { _ in
                    let now = BuiltInBrightness.get(mac)
                    if let a = last, let b = now, abs(a - b) > 0.0005 { out(String(format: "Mac screen brightness changed %.3f → %.3f", a, b)) }
                    last = now
                }
                RunLoop.main.add(t, forMode: .common)
                macPoll = t
            }
        }
        // Raw keyboard reports need Input Monitoring. Only report whether Prism has it; never ask for it here.
        let access = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
        out("Input Monitoring for Prism: \(access == kIOHIDAccessTypeGranted ? "granted" : access == kIOHIDAccessTypeDenied ? "denied" : "not asked")")
        spin(seconds)
        poll.invalidate()
        macPoll?.invalidate()
        if hotKeys {
            for r in refs { UnregisterEventHotKey(r) }
            SystemBrightnessShortcuts.resume()
            out("put back macOS shortcuts: \(SystemBrightnessShortcuts.ids.map(SystemBrightnessShortcuts.enabled))")
        }
        out("done")
    }

    /// Function, arrow, media and modifier keys. Any other key is reported only as "ordinary key".
    static let keyNames: [Int64: String] = [
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10",
        103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
        144: "brightness up", 145: "brightness down", 160: "Mission Control", 131: "Launchpad", 130: "Dashboard",
        176: "Dictation", 177: "Spotlight", 178: "Do Not Disturb", 179: "Globe", 63: "fn", 57: "caps lock",
        55: "command", 54: "right command", 56: "shift", 60: "right shift", 58: "option", 61: "right option",
        59: "control", 62: "right control", 123: "left arrow", 124: "right arrow", 125: "down arrow", 126: "up arrow",
        53: "escape",
    ]

    /// Updates: versions, the GitHub feed, the checks that guard installs, and what the panel shows; then, with
    /// the network, the real release list and real installs into a temporary folder (never over this copy):
    /// 1.2.0 from GitHub, a locally signed 1.3.0, and three that must be refused (tampered, wrong key, wrong version).
    @MainActor static func updatesTest() {
        var failures = 0
        func check(_ ok: Bool, _ text: String) { print((ok ? "PASS  " : "FAIL  ") + text); if !ok { failures += 1 } }
        func v(_ t: String) -> Version { Version(t)! }

        check(Version("v1.3.0")?.parts == [1, 3, 0] && v("1.10") > v("1.9") && v("2") > v("1.99.99") && v("1.3") == v("1.3.0"),
              "Versions compare part by part (1.10 > 1.9, 1.3 = 1.3.0)")
        check(Version("1.x") == nil && Version("") == nil && Version("1..2") == nil && Version("-1") == nil, "Nonsense versions are refused")
        check(Set([v("1.3"), v("1.3.0")]).count == 1, "1.3 and 1.3.0 are the same version")

        let base = "https://github.com/Ranbo-codez/Prism/releases/download"
        let sample = """
        [{"tag_name":"v1.4.0","name":"Prism 1.4","body":"### New\\n- **Faster** things\\nSHA-256 of Prism.dmg: `x`","draft":false,"prerelease":false,
          "published_at":"2027-01-02T10:00:00Z","assets":[{"name":"Prism.dmg","size":10,"browser_download_url":"\(base)/v1.4.0/Prism.dmg"},
          {"name":"Prism.dmg.sig","size":89,"browser_download_url":"\(base)/v1.4.0/Prism.dmg.sig"}]},
         {"tag_name":"v1.5.0","draft":true,"assets":[{"name":"Prism.dmg","browser_download_url":"\(base)/v1.5.0/Prism.dmg"}]},
         {"tag_name":"v1.6.0-beta","prerelease":true,"assets":[{"name":"Prism.dmg","browser_download_url":"\(base)/v1.6.0/Prism.dmg"}]},
         {"tag_name":"v1.4.5","assets":[{"name":"Prism.dmg","browser_download_url":"https://evil.example/Prism.dmg"}]},
         {"tag_name":"v1.3.5","assets":[{"name":"Other.zip","browser_download_url":"\(base)/v1.3.5/Other.zip"}]},
         {"tag_name":"v1.2.0","assets":[{"name":"Prism.dmg","size":5,"browser_download_url":"\(base)/v1.2.0/Prism.dmg"}]},
         {"tag_name":"v1.10.0","assets":[{"name":"Prism.dmg","browser_download_url":"\(base)/v1.10.0/Prism.dmg"}]}]
        """
        let parsed = ReleaseFeed.parse(Data(sample.utf8)) ?? []
        check(parsed.map(\.id) == ["1.10.0", "1.4.0", "1.2.0"], "The feed keeps published releases with a Prism.dmg from this repository, newest first (\(parsed.map(\.id)))")
        check(parsed.first { $0.id == "1.4.0" }?.signature != nil && parsed.first { $0.id == "1.10.0" }?.signature == nil, "A release's signature file is found when it has one")
        check(parsed.first { $0.id == "1.4.0" }?.isCheckable == true && parsed.first { $0.id == "1.10.0" }?.isCheckable == false
              && parsed.first { $0.id == "1.2.0" }?.isCheckable == true, "Signed and pinned releases can be checked; an unsigned new one can't")
        check(ReleaseFeed.parse(Data("{\"message\":\"rate limited\"}".utf8)) == nil, "An error answer from GitHub isn't mistaken for a list")
        check(VersionRow.summary("### New\n- **Faster** things\nSHA-256 of Prism.dmg: `x`") == ["Faster things"], "Release notes are summarised as plain text")

        // The checks that guard every install.
        let k = Curve25519.Signing.PrivateKey(), other = Curve25519.Signing.PrivateKey()
        let dmg = Data((0..<4096).map { UInt8($0 % 251) })
        let sig = Data(((try? k.signature(for: dmg))?.base64EncodedString() ?? "").utf8)
        var tampered = dmg; tampered[100] ^= 1
        check(UpdateTrust.problem(dmg: dmg, version: v("1.4.0"), signature: sig, key: k.publicKey) == nil, "A correctly signed 1.4.0 passes")
        check(UpdateTrust.problem(dmg: tampered, version: v("1.4.0"), signature: sig, key: k.publicKey) != nil, "One changed byte is refused")
        check(UpdateTrust.problem(dmg: dmg, version: v("1.4.0"), signature: sig, key: other.publicKey) != nil, "A signature from another key is refused")
        check(UpdateTrust.problem(dmg: dmg, version: v("1.4.0"), signature: nil, key: k.publicKey) != nil, "A 1.3-or-later release without a signature is refused")
        check(UpdateTrust.problem(dmg: dmg, version: v("1.2.0"), signature: sig, key: k.publicKey) != nil, "1.2.0 must match its recorded SHA-256, signature or not")
        check(UpdateTrust.problem(dmg: dmg, version: v("1.1.5"), signature: sig, key: k.publicKey) != nil, "An unknown version before 1.3 is refused")
        check(UpdateTrust.releaseKey != nil, "Prism's release key is built in")
        if let path = argument(after: "--selftest-updates"), !path.hasPrefix("--"),
           let real = FileManager.default.contents(atPath: path), let realSig = FileManager.default.contents(atPath: path + ".sig") {
            check(UpdateTrust.problem(dmg: real, version: Version.current, signature: realSig, key: UpdateTrust.releaseKey) == nil,
                  "The release DMG at \((path as NSString).lastPathComponent) is signed with Prism's release key")
        }

        // What the panel shows.
        let m = Model()
        m.isDemo = true
        m.settings = .defaults
        m.currentVersion = v("1.3.0")
        m.ignoredUpdate = nil
        m.releases = parsed
        check(m.availableUpdate?.id == "1.4.0" && m.showUpdateCard, "With 1.3.0 installed, 1.4.0 is offered (1.10.0 is unsigned, so it isn't)")
        m.ignoredUpdate = "1.4.0"
        check(!m.showUpdateCard && m.availableUpdate?.id == "1.4.0", "Ignore hides the box for that version; the Updates page still offers it")
        m.ignoredUpdate = nil; m.settings.showUpdateNotice = false
        check(!m.showUpdateCard, "The box can be turned off")
        m.settings.showUpdateNotice = true; m.settings.checkForUpdates = false
        check(!m.showUpdateCard, "No box when update checks are off")
        m.settings.checkForUpdates = true; m.currentVersion = v("1.4.0")
        check(m.availableUpdate == nil && !m.showUpdateCard, "Nothing to offer when you have the newest checkable version")
        let d = PrismSettings.defaults
        check(d.checkForUpdates && d.showUpdateNotice && !d.autoInstallUpdates, "By default Prism checks and shows updates, and doesn't install by itself")

        check(Updater.cantReplace(URL(fileURLWithPath: "/private/var/folders/x/AppTranslocation/ABC/d/Prism.app")) != nil
              && Updater.cantReplace(URL(fileURLWithPath: "/Volumes/Prism/Prism.app")) != nil
              && Updater.cantReplace(URL(fileURLWithPath: "/System/Applications/Prism.app")) != nil,
              "Won't try to update a copy running from the disk image, a quarantine copy or a folder it can't write to")

        // The swap script puts the old copy back if the new one can't be moved in.
        let fm = FileManager.default
        let t2 = fm.temporaryDirectory.appendingPathComponent("prism-swap-\(UUID().uuidString)")
        try? fm.createDirectory(at: t2.appendingPathComponent("Prism.app/Contents"), withIntermediateDirectories: true)
        let swap = Process()
        swap.executableURL = URL(fileURLWithPath: "/bin/sh")
        swap.arguments = ["-c", Updater.swapScript, "t", "0", t2.appendingPathComponent("missing.app").path,
                          t2.appendingPathComponent("Prism.app").path, t2.appendingPathComponent(".old.app").path, "0"]
        swap.standardError = FileHandle.nullDevice
        try? swap.run(); swap.waitUntilExit()
        check(fm.fileExists(atPath: t2.appendingPathComponent("Prism.app/Contents").path) && !fm.fileExists(atPath: t2.appendingPathComponent(".old.app").path),
              "If the new copy can't be moved in, the old one is put back")
        try? fm.removeItem(at: t2)

        // Live: the real release list, and real installs into a temporary folder.
        live: do {
            let u = Updater.shared
            u.persist = false
            var finished = false
            u.check { _ in finished = true }
            let deadline = Date().addingTimeInterval(30)
            while !finished && Date() < deadline { spin(0.1) }
            guard !u.releases.isEmpty else { print("SKIP  live update checks: GitHub couldn't be reached (\(u.phase))"); break live }
            let ids = Set(u.releases.map(\.id))
            check(["1.0.0", "1.1.0", "1.2.0"].allSatisfy(ids.contains), "GitHub's release list has 1.0.0, 1.1.0 and 1.2.0 (\(u.releases.map(\.id).joined(separator: ", ")))")
            check(u.releases.filter { UpdateTrust.pinned[$0.id] != nil }.allSatisfy { $0.dmg.digest == "sha256:" + UpdateTrust.pinned[$0.id]! },
                  "GitHub's own digests agree with the SHA-256s built into Prism")

            let folder = fm.temporaryDirectory.appendingPathComponent("prism-install-\(UUID().uuidString)", isDirectory: true)
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: folder) }
            let target = folder.appendingPathComponent("Prism.app")
            _ = Updater.run("/usr/bin/ditto", [Bundle.main.bundleURL.path, target.path])
            func installed() -> String? { NSDictionary(contentsOf: target.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String }
            func install(_ r: Release) -> String? {
                var result: Result<Void, Updater.InstallError>?
                u.install(r, over: target, relaunch: false) { result = $0 }
                let deadline = Date().addingTimeInterval(120)
                while result == nil && Date() < deadline { spin(0.1) }
                if case .failure(.failed(let m)) = result { return m }
                return result == nil ? "timed out" : nil
            }
            func leftovers() -> [String] { ((try? fm.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasPrefix(".Prism") } }

            if let r12 = u.releases.first(where: { $0.id == "1.2.0" }) {
                let error = install(r12)
                check(error == nil && installed() == "1.2.0", "Going back to 1.2.0 from GitHub: downloaded, matched its SHA-256 and swapped in (now \(installed() ?? "?"))\(error.map { ": " + $0 } ?? "")")
                check(leftovers().isEmpty && !fm.fileExists(atPath: Updater.downloads.appendingPathComponent("1.2.0").path), "Nothing is left behind: no old copy, no download")
            }

            // A locally signed 1.3.0, made from this build, served from file URLs with a test key.
            let lab = folder.appendingPathComponent("feed", isDirectory: true)
            let stage = lab.appendingPathComponent("stage", isDirectory: true)
            try? fm.createDirectory(at: stage, withIntermediateDirectories: true)
            _ = Updater.run("/usr/bin/ditto", [Bundle.main.bundleURL.path, stage.appendingPathComponent("Prism.app").path])
            let goodDMG = lab.appendingPathComponent("good.dmg"), badDMG = lab.appendingPathComponent("bad.dmg")
            _ = Updater.run("/usr/bin/hdiutil", ["create", "-quiet", "-volname", "Prism", "-srcfolder", stage.path, "-fs", "HFS+", "-format", "UDZO", "-ov", goodDMG.path])
            let testKey = Curve25519.Signing.PrivateKey()
            guard let good = fm.contents(atPath: goodDMG.path), let goodSig = try? testKey.signature(for: good) else {
                check(false, "A test DMG could be made"); break live
            }
            var bad = good; bad[bad.count / 2] ^= 0xFF
            fm.createFile(atPath: badDMG.path, contents: bad)
            let goodSigFile = lab.appendingPathComponent("good.sig"), wrongSigFile = lab.appendingPathComponent("wrong.sig")
            fm.createFile(atPath: goodSigFile.path, contents: Data(goodSig.base64EncodedString().utf8))
            fm.createFile(atPath: wrongSigFile.path, contents: Data(((try? other.signature(for: good))?.base64EncodedString() ?? "").utf8))
            func feed(_ tag: String, _ dmgFile: URL, _ sigFile: URL) -> URL {
                let json = """
                [{"tag_name":"\(tag)","assets":[{"name":"Prism.dmg","browser_download_url":"\(dmgFile.absoluteString)"},
                  {"name":"Prism.dmg.sig","browser_download_url":"\(sigFile.absoluteString)"}]}]
                """
                let f = lab.appendingPathComponent("feed-\(UUID().uuidString).json")
                fm.createFile(atPath: f.path, contents: Data(json.utf8))
                return f
            }
            func release(from feedFile: URL) -> Release? {
                u.useForTesting(feed: feedFile, key: testKey.publicKey)
                var done = false
                u.check { _ in done = true }
                let deadline = Date().addingTimeInterval(10)
                while !done && Date() < deadline { spin(0.05) }
                return u.releases.first
            }
            let current = Version.current.description
            if let r = release(from: feed("v\(current)", goodDMG, goodSigFile)) {
                let error = install(r)
                check(error == nil && installed() == current, "Updating to a signed \(current): checked against the key and swapped in (now \(installed() ?? "?"))\(error.map { ": " + $0 } ?? "")")
            }
            fm.createFile(atPath: target.appendingPathComponent("Contents/marker").path, contents: Data())
            func refused(_ label: String, _ feedFile: URL, expect: String) {
                guard let r = release(from: feedFile) else { check(false, label + " (no release)"); return }
                let error = install(r)
                check(error?.contains(expect) == true && fm.fileExists(atPath: target.appendingPathComponent("Contents/marker").path) && leftovers().isEmpty,
                      label + " — refused, nothing changed (\(error ?? "it was installed!"))")
            }
            refused("A tampered DMG", feed("v\(current)", badDMG, goodSigFile), expect: "isn't signed with Prism's release key")
            refused("A DMG signed with another key", feed("v\(current)", goodDMG, wrongSigFile), expect: "isn't signed with Prism's release key")
            let fakeVersion = "\(Version.current.parts.first ?? 1).99.0"
            let fakeSig = lab.appendingPathComponent("fake.sig")
            fm.createFile(atPath: fakeSig.path, contents: Data(goodSig.base64EncodedString().utf8))
            refused("A signed DMG whose app isn't the version the release claims", feed("v\(fakeVersion)", goodDMG, fakeSig), expect: "different version")
            u.useForTesting(feed: ReleaseFeed.api, key: UpdateTrust.releaseKey)
        }
        print(failures == 0 ? "All update checks passed" : "\(failures) check(s) failed")
    }

    /// Draws each connected monitor's card, as the panel shows it, to PNGs in `dir` (for checking layouts).
    @MainActor static func renderCards(dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        var ids = [CGDirectDisplayID](repeating: 0, count: 16); var n: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &n)
        for (i, id) in ids.prefix(Int(n)).enumerated() where CGDisplayIsBuiltin(id) == 0 {
            let details = Identity.monitor(id, fallbackName: "Monitor")
            let view = ScreenCard(details: details, referenceName: "Your Mac").frame(width: 320).padding(.vertical, 8)
                .background(Color(white: 0.16)).environment(\.colorScheme, .dark)
            let r = ImageRenderer(content: view); r.scale = 2
            if let cg = r.cgImage, let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: "\(dir)/card-\(i).png"))
                print("Wrote \(dir)/card-\(i).png")
            }
        }
    }

    /// Makes a new release key: the private half (base64) on standard output, for piping straight into the
    /// keychain, and the public half on standard error, for UpdateTrust.releaseKeyBase64. Run once.
    static func makeReleaseKey() {
        let key = Curve25519.Signing.PrivateKey()
        FileHandle.standardOutput.write(Data((key.rawRepresentation.base64EncodedString() + "\n").utf8))
        FileHandle.standardError.write(Data("public key: \(key.publicKey.rawRepresentation.base64EncodedString())\n".utf8))
    }

    /// Signs a release DMG: reads the private key (base64) from standard input, never from arguments or files,
    /// and writes `<file>.sig`. Refuses if the key doesn't match the public key built into this copy of Prism.
    static func signUpdate(_ path: String) -> Bool {
        let input = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw = Data(base64Encoded: input), let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else {
            print("No release key on standard input."); return false
        }
        guard key.publicKey.rawRepresentation == UpdateTrust.releaseKey?.rawRepresentation else {
            print("That key doesn't match the release key built into Prism."); return false
        }
        guard let dmg = FileManager.default.contents(atPath: path), let signature = try? key.signature(for: dmg) else {
            print("Couldn't read \(path)."); return false
        }
        let sig = signature.base64EncodedString() + "\n"
        guard let publicKey = UpdateTrust.releaseKey, publicKey.isValidSignature(signature, for: dmg),
              FileManager.default.createFile(atPath: path + ".sig", contents: Data(sig.utf8)) else {
            print("Signing failed."); return false
        }
        print("Signed \(path) → \(path).sig (verified with the built-in public key)")
        return true
    }

    /// Settings stored by other versions decode safely. Doesn't read or write Prism's real preferences.
    static func settingsTest() {
        var failures = 0
        func check(_ ok: Bool, _ text: String) { print((ok ? "PASS  " : "FAIL  ") + text); if !ok { failures += 1 } }
        func decode(_ json: String) -> PrismSettings? { try? JSONDecoder().decode(PrismSettings.self, from: Data(json.utf8)) }
        check(decode("{}") == .defaults, "empty settings → all defaults")
        let partial = decode(#"{"batteryLimit":30,"futureSetting":true}"#)
        check(partial?.batteryLimit == 30 && partial?.idleSleep == -1 && partial?.showIPad == true,
              "one saved value + an unknown key from a newer version → that value, rest default")
        let wild = decode(#"{"batteryLimit":95,"dimFloor":0,"icon":"not.a.symbol","shortcut":"hyperKey","idleSleep":-7}"#)
        check(wild?.batteryLimit == 80 && wild?.dimFloor == 0.02 && wild?.icon == "sun.max" && wild?.shortcut == .off && wild?.idleSleep == -1,
              "out-of-range values → clamped to what the controls allow")
        let wrongType = decode(#"{"batteryLimit":"lots","showIPad":false}"#)
        check(wrongType?.batteryLimit == 10 && wrongType?.showIPad == false, "a value of the wrong type → that one default, others kept")
        var all = PrismSettings()
        all.batteryLimit = 25; all.idleSleep = 15; all.softwareOnly = true; all.icon = "rainbow"; all.shortcut = .ctrlOptCmdP
        all.panelStyle = .platinum; all.barStyle = .tahoe; all.matchStyles = false
        let round = try? JSONDecoder().decode(PrismSettings.self, from: JSONEncoder().encode(all))
        check(round == all, "every setting survives save → load")

        // Looks: defaults, unknown names from a newer version, and keeping the two looks to the same years.
        check(PrismSettings.defaults.panelStyle == .automatic && PrismSettings.defaults.barStyle == .automatic
              && PrismSettings.defaults.matchStyles, "both looks start on Automatic, matched")
        let future = decode(#"{"panelStyle":"visionOS","barStyle":"hologram","matchStyles":false}"#)
        check(future?.panelStyle == .automatic && future?.barStyle == .automatic && future?.matchStyles == false,
              "a look this version doesn't know → Automatic, other settings kept")
        var look = PrismSettings()
        look.choosePanel(.platinum)
        check(look.barStyle == .platinum, "matched: Platinum panel → Platinum bar")
        look.choosePanel(.leopard)
        check(look.barStyle == .aqua, "matched: Leopard panel → the Mac OS X bar of its years")
        look.chooseBar(.aqua)
        check(look.panelStyle == .leopard, "matched: picking that bar again keeps the Leopard panel (same years)")
        look.chooseBar(.yosemite)
        check(look.panelStyle == .yosemite, "matched: Yosemite bar → Yosemite panel")
        look.choosePanel(.bigSur)
        check(look.barStyle == .yosemite, "matched: Big Sur panel → the frosted square it had")
        look.chooseBar(.macintosh)
        check(look.panelStyle == .macintosh, "matched: Macintosh bar → Macintosh panel")
        look.matchStyles = false
        look.choosePanel(.glass)
        check(look.panelStyle == .glass && look.barStyle == .macintosh, "not matched: the panel changes alone")
        look.chooseBar(.tahoe)
        check(look.panelStyle == .glass && look.barStyle == .tahoe, "not matched: the bar changes alone")
        look.matchStyles = true
        look.choosePanel(.automatic)
        check(look.barStyle == .automatic, "matched: Automatic panel → Automatic bar")
        let own = BarStyle.forRunningSystem
        look.chooseBar(own)
        check(look.panelStyle == .automatic || look.panelStyle == own.matchingPanels[0],
              "matched: picking this Mac's own bar keeps an Automatic panel that already matches")
        check(PanelStyle.allCases.filter { $0 != .automatic }.allSatisfy { !$0.matchingBar.matchingPanels.isEmpty },
              "every panel look has a bar look, and back")
        check(BarStyle.allCases.allSatisfy { $0.resolved != .automatic && $0.size.width > 0 } && PanelStyle.automatic.resolved != .automatic,
              "Automatic always resolves to a real look")
        // Lid-closed rules with each battery limit (pure logic: nothing touches the real sleep setting).
        typealias Case = (limit: Int, onAC: Bool, percent: Int?, hold: Bool, why: String)
        let cases: [Case] = [
            (10, false, 62, true, "limit 10%, battery 62% → keeps holding"),
            (30, false, 31, true, "limit 30%, battery 31% → keeps holding"),
            (30, false, 30, false, "limit 30%, battery 30% → lets the Mac sleep"),
            (50, false, 42, false, "limit 50%, battery 42% → lets the Mac sleep"),
            (80, true, 12, true, "limit 80%, on the charger at 12% → the limit only applies on battery"),
            (20, false, nil, true, "limit 20%, charge unknown → treated as full"),
        ]
        for c in cases {
            let hold = ClamshellKeeper.shouldHold(enabled: true, helper: true, external: true, onAC: c.onAC,
                                                  percent: c.percent, limit: c.limit, idlePending: false)
            check(hold == c.hold, c.why)
        }
        check(!ClamshellKeeper.shouldHold(enabled: true, helper: true, external: false, onAC: false, percent: 90, limit: 5, idlePending: false),
              "no external display → never holds, whatever the limit")
        check(ClamshellKeeper.idleMinutes(choice: -1, system: 10) == 10 && ClamshellKeeper.idleMinutes(choice: 0, system: 10) == 0
              && ClamshellKeeper.idleMinutes(choice: 30, system: 10) == 30, "sleep after no activity: macOS's timer, never, or the chosen minutes")
        let missing = PrismSettings.icons.filter { NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) == nil }
        check(missing.isEmpty, "all \(PrismSettings.icons.count) menu bar icons exist on this macOS\(missing.isEmpty ? "" : ": missing \(missing.map(\.symbol))")")
        for shortcut in Shortcut.allCases where shortcut != .off {
            HotKey.shared.register(shortcut)
            print("      \(shortcut.label): \(HotKey.shared.available ? "free" : "taken by another app")")
        }
        HotKey.shared.register(.off)
        print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
    }

    /// Checks the picture adjustments on every external display, then puts the display back as it was.
    static func pictureTest() {
        let model = Model()
        model.refreshDisplays()
        spin(1)
        var failures = 0
        func check(_ ok: Bool, _ text: String) { print((ok ? "PASS  " : "FAIL  ") + text); if !ok { failures += 1 } }
        for d in model.externals {
            let details = Identity.monitor(d.id, fallbackName: d.name)
            print("— \(d.name)")
            guard let gamut = details.gamut else { print("SKIP  no primaries in EDID, saturation unavailable"); continue }

            // 1. The generated profiles are valid ICC and change how vivid colour-managed red is.
            func spread(_ s: Double) -> (Double, Bool) {
                guard let data = ICCProfile.make(description: "Prism test", gamut: ICCProfile.adjusted(gamut, saturation: s), gamma: details.gamma ?? 2.2),
                      let profile = ColorSyncProfileCreate(data as CFData, nil)?.takeRetainedValue(),
                      let space = NSColorSpace(iccProfileData: data),
                      let red = NSColor(srgbRed: 0.8, green: 0.1, blue: 0.1, alpha: 1).usingColorSpace(space)
                else { return (-1, false) }
                var errors: Unmanaged<CFError>?
                let valid = ColorSyncProfileVerify(profile, &errors, nil)
                let c = (0..<3).map { Double(red.cgColor.components?[$0] ?? 0) }
                return (c.max()! - c.min()!, valid)
            }
            let (calm, v1) = spread(0.8), (plain, v2) = spread(1), (vivid, v3) = spread(1.2)
            check(v1 && v2 && v3, "profiles pass ColorSync's own verification")
            check(calm < plain && plain < vivid,
                  String(format: "red 80%% in each profile: spread %.3f (80%%) < %.3f (100%%) < %.3f (120%%)", calm, plain, vivid))

            // 2. Setting a saturation profile on the display, then restoring the one it had.
            let before = ColorProfiles.customProfileURL(for: d.id)
            let beforeName = ColorProfiles.currentProfileName(for: d.id)
            let sat = SaturationProfiles.shared
            sat.set(d.id, key: "selftest", saturation: 0.85, gamut: gamut, gamma: details.gamma, name: d.name)
            spin(1.2)
            let during = ColorProfiles.customProfileURL(for: d.id)
            check(sat.isOurs(during), "display now uses \(during?.lastPathComponent ?? "nothing")")
            sat.restore(d.id, key: "selftest")
            spin(1.2)
            let after = ColorProfiles.customProfileURL(for: d.id)
            check(after == before && ColorProfiles.currentProfileName(for: d.id) == beforeName,
                  "restored to \(beforeName ?? "?")\(before == nil ? " (display default)" : "")")
            let strays = (try? FileManager.default.contentsOfDirectory(atPath: SaturationProfiles.folder.path))?
                .filter { $0.hasPrefix(SaturationProfiles.prefix) } ?? []
            check(strays.isEmpty, "no Prism profiles left behind (\(strays.count))")

            // 3. Contrast, midtones and levels land in the gamma table exactly as computed.
            CGDisplayRestoreColorSyncSettings(); spin(0.4)
            func table() -> ([CGGammaValue], [CGGammaValue], [CGGammaValue]) {
                var r = [CGGammaValue](repeating: 0, count: 1024), g = r, b = r
                var n: UInt32 = 0
                CGGetDisplayTransferByTable(d.id, 1024, &r, &g, &b, &n)
                return (Array(r.prefix(Int(n))), Array(g.prefix(Int(n))), Array(b.prefix(Int(n))))
            }
            let o = table()
            let tone = GammaDimmer.Tone(r: 0.8, g: 1, b: 1, contrast: 1.2, midtones: 1.25)
            let dimmer = GammaDimmer()
            dimmer.setTone(d.id, tone); spin(0.4)
            let t = table()
            var worst = 0.0
            for i in 0..<min(o.0.count, t.0.count) {
                for (src, dst, gain) in [(o.0, t.0, tone.r), (o.1, t.1, tone.g), (o.2, t.2, tone.b)] {
                    var x = pow(max(Double(src[i]), 0), 1 / tone.midtones)
                    x = min(max((x - 0.5) * tone.contrast + 0.5, 0), 1) * pow(gain, 1 / 2.2)
                    worst = max(worst, abs(x - Double(dst[i])))
                }
            }
            check(worst < 0.01, String(format: "gamma table matches the curve (worst error %.4f over %d steps)", worst, t.0.count))
            let mid = t.0.count / 2
            print(String(format: "      mid-grey r/g/b %.3f %.3f %.3f → %.3f %.3f %.3f", o.0[mid], o.1[mid], o.2[mid], t.0[mid], t.1[mid], t.2[mid]))
            CGDisplayRestoreColorSyncSettings(); spin(0.4)
            let back = table()
            check(zip(back.0, o.0).allSatisfy { abs($0 - $1) < 0.002 }, "gamma table back to the original")
        }
        print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
    }

    static func warmthTest() {
        let model = Model()
        model.refreshDisplays()
        spin(1)
        for d in model.externals {
            let details = Identity.monitor(d.id, fallbackName: d.name)
            let native = details.gamut?.whiteKelvin ?? 6500
            let g = WhiteBalance.gains(kelvin: 4500, native: native, gamut: details.gamut)
            let same = WhiteBalance.gains(kelvin: native, native: native, gamut: details.gamut)
            print(String(format: "\(d.name): native %.0f K → 4,500 K gains r %.3f g %.3f b %.3f (native → native: %.2f %.2f %.2f)",
                         native, g.r, g.g, g.b, same.r, same.g, same.b))
            var r = [CGGammaValue](repeating: 0, count: 1024), gg = r, b = r
            var n: UInt32 = 0
            CGGetDisplayTransferByTable(d.id, 1024, &r, &gg, &b, &n)
            let before = (r[Int(n) - 1], gg[Int(n) - 1], b[Int(n) - 1])
            let dimmer = GammaDimmer()
            dimmer.setTone(d.id, GammaDimmer.Tone(r: g.r, g: g.g, b: g.b)); spin(0.3)
            CGGetDisplayTransferByTable(d.id, 1024, &r, &gg, &b, &n)
            let warm = (r[Int(n) - 1], gg[Int(n) - 1], b[Int(n) - 1])
            spin(1.5)
            CGDisplayRestoreColorSyncSettings(); spin(0.3)
            CGGetDisplayTransferByTable(d.id, 1024, &r, &gg, &b, &n)
            let after = (r[Int(n) - 1], gg[Int(n) - 1], b[Int(n) - 1])
            let ok = warm.0 > warm.1 && warm.1 > warm.2 && warm.2 < before.2 * 0.95 && abs(after.2 - before.2) < 0.02
            print(String(format: "%@  white level r/g/b %.2f %.2f %.2f → %.2f %.2f %.2f → restored %.2f %.2f %.2f",
                         ok ? "PASS" : "FAIL", before.0, before.1, before.2, warm.0, warm.1, warm.2, after.0, after.1, after.2))
        }
    }

    /// Changes each setting, checks it took, and restores the original value.
    static func writeTest() {
        var failures = 0
        func check(_ name: String, _ ok: Bool, _ detail: String) {
            print("\(ok ? "PASS" : "FAIL")  \(name): \(detail)")
            if !ok { failures += 1 }
        }
        let catalog = DisplayCatalog.shared
        let displays = catalog.onlineDisplays()

        if let b = displays.first(where: \.isBuiltIn), let b0 = BuiltInBrightness.get(b.id) {
            let target = b0 > 0.5 ? b0 - 0.15 : b0 + 0.15
            BuiltInBrightness.set(b.id, target); spin(0.4)
            let mid = BuiltInBrightness.get(b.id) ?? -1
            BuiltInBrightness.set(b.id, b0); spin(0.4)
            let end = BuiltInBrightness.get(b.id) ?? -1
            check("Built-in brightness", abs(mid - target) < 0.02 && abs(end - b0) < 0.02,
                  String(format: "%.3f → %.3f → %.3f", b0, mid, end))
        }

        let ns0 = NightShift.shared.isOn
        NightShift.shared.set(!ns0); spin(0.8)
        let ns1 = NightShift.shared.isOn
        NightShift.shared.set(ns0); spin(0.8)
        check("Night Shift", ns1 == !ns0 && NightShift.shared.isOn == ns0, "\(ns0) → \(ns1) → \(NightShift.shared.isOn)")

        if TrueTone.shared.isAvailable {
            let tt0 = TrueTone.shared.isOn
            TrueTone.shared.set(!tt0); spin(0.8)
            let tt1 = TrueTone.shared.isOn
            TrueTone.shared.set(tt0); spin(0.8)
            check("True Tone", tt1 == !tt0 && TrueTone.shared.isOn == tt0, "\(tt0) → \(tt1) → \(TrueTone.shared.isOn)")
        }

        let dm0 = DarkMode.isOn
        DarkMode.set(!dm0); spin(1.2)
        let dm1 = DarkMode.isOn
        DarkMode.set(dm0); spin(1.2)
        check("Dark Mode", dm1 == !dm0 && DarkMode.isOn == dm0, "\(dm0) → \(dm1) → \(DarkMode.isOn)")

        if let b = displays.first(where: \.isBuiltIn), let p0 = catalog.activePreset(for: b.id) {
            let other = catalog.presets(for: b.id).first { $0.id != p0.id && $0.group == 1 }
            if let other {
                let ok1 = catalog.setPreset(other.id, for: b.id); spin(2)
                catalog.reload()
                let mid = catalog.activePreset(for: b.id)?.name ?? "?"
                let ok2 = catalog.setPreset(p0.id, for: b.id); spin(2)
                catalog.reload()
                let end = catalog.activePreset(for: b.id)?.name ?? "?"
                check("Preset", ok1 && ok2 && mid == other.name && end == p0.name, "\(p0.name) → \(mid) → \(end)")
            }
        }

        if let e = displays.first(where: \.isPhysicalExternal) {
            let custom0 = ColorProfiles.customProfileURL(for: e.id)
            let name0 = ColorProfiles.currentProfileName(for: e.id) ?? "?"
            let srgb = ColorProfiles.installedDisplayProfiles().first { $0.name.hasPrefix("sRGB") && $0.name != name0 }
            if let srgb {
                let ok1 = ColorProfiles.setProfile(srgb.url, for: e.id); spin(1.5)
                let mid = ColorProfiles.currentProfileName(for: e.id) ?? "?"
                let ok2 = ColorProfiles.setProfile(custom0, for: e.id); spin(1.5)
                let end = ColorProfiles.currentProfileName(for: e.id) ?? "?"
                let restored = ColorProfiles.customProfileURL(for: e.id) == custom0
                check("Colour profile (\(e.name))", ok1 && ok2 && mid == srgb.name && end == name0 && restored,
                      "\(name0) → \(mid) → \(end)\(restored ? "" : " (custom setting not restored!)")")
            }

            let dimmer = GammaDimmer()
            dimmer.set(e.id, factor: 0.6); spin(0.3)
            var r = [CGGammaValue](repeating: 0, count: 1024), g = r, bl = r
            var n: UInt32 = 0
            CGGetDisplayTransferByTable(e.id, 1024, &r, &g, &bl, &n)
            let top = n > 0 ? r[Int(n) - 1] : -1
            CGDisplayRestoreColorSyncSettings(); spin(0.3)
            CGGetDisplayTransferByTable(e.id, 1024, &r, &g, &bl, &n)
            let back = n > 0 ? r[Int(n) - 1] : -1
            check("Software dimming (\(e.name))", abs(top - 0.6) < 0.05 && back > 0.95, String(format: "white level 0.60 → %.2f, restored %.2f", top, back))
        }
        print(failures == 0 ? "All checks passed." : "\(failures) check(s) failed.")
    }

    /// Connects the first iPad with Sidecar, extends, mirrors, un-mirrors and disconnects.
    static func sidecarTest() {
        guard let pad = Sidecar.shared.devices().first else { print("No iPad available"); return }
        let wasConnected = pad.connected
        func waitFor(_ what: String, _ timeout: Double, _ cond: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(timeout)
            while Date() < end { if cond() { return true }; spin(0.25) }
            print("  timed out waiting for \(what)"); return false
        }
        func sidecarDisplay() -> DisplayInfo? {
            DisplayCatalog.shared.reload()
            return DisplayCatalog.shared.onlineDisplays().first(where: \.isSidecar)
        }
        if !wasConnected {
            var err: String?? = .none
            Sidecar.shared.connect(pad.id) { err = .some($0) }
            _ = waitFor("connect callback", 20) { err != nil }
            print("connect → \(err.flatMap { $0 } ?? "ok")")
        }
        guard waitFor("Sidecar display", 15, { sidecarDisplay() != nil }), let sc = sidecarDisplay() else { return }
        print("PASS  Extend: Sidecar display [\(sc.id)] \(sc.name), mirrors=\(sc.mirrors)")
        let source = DisplayCatalog.shared.onlineDisplays().first { $0.isMain && !$0.isSidecar }!.id
        let ok1 = Sidecar.mirror(sc.id, of: source); spin(3)
        let mirrored = CGDisplayMirrorsDisplay(sc.id)
        print("\(ok1 && mirrored == source ? "PASS" : "FAIL")  Mirror of [\(source)]: call=\(ok1) mirrorsDisplay=\(mirrored) inMirrorSet=\(CGDisplayIsInMirrorSet(sc.id))")
        let ok2 = Sidecar.mirror(sc.id, of: nil); spin(3)
        print("\(ok2 && CGDisplayMirrorsDisplay(sc.id) == 0 ? "PASS" : "FAIL")  Back to extend: call=\(ok2) mirrorsDisplay=\(CGDisplayMirrorsDisplay(sc.id))")
        if !wasConnected {
            var err: String?? = .none
            Sidecar.shared.disconnect(pad.id) { err = .some($0) }
            _ = waitFor("disconnect callback", 15) { err != nil }
            let gone = waitFor("display removal", 10) { sidecarDisplay() == nil }
            print("\(gone ? "PASS" : "FAIL")  Disconnect → \(err.flatMap { $0 } ?? "ok")")
        }
    }

    @MainActor
    static func snapshot(to path: String, page: String) {
        let model = Model()
        model.staticLayout = true
        model.refreshDisplays()
        spin(2.5)
        model.refresh()
        switch page {
        case "builtIn": if let b = model.builtIn { model.page = .builtIn; model.loadDetails(for: b.id) }
        case "external": if let e = model.externals.first { model.page = .external(e.id); model.loadDetails(for: e.id) }
        case "iPad": model.page = .iPad
        case "options": model.page = .options
        case "advanced": model.page = .advanced
        default: model.page = .main
        }
        let view = RootView(model: model)
            .background(RoundedRectangle(cornerRadius: 22).fill(Color(white: 0.17)))
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
            print("render failed"); return
        }
        try? png.write(to: URL(fileURLWithPath: path))
        print("Wrote \(path) (\(Int(image.size.width))×\(Int(image.size.height)) pt)")
    }

    static func axDump(to path: String?, module: String?) {
        let text = module.map { KeyboardMouseLink.shared.dump(module: $0) } ?? KeyboardMouseLink.shared.dump()
        if let path { try? text.write(toFile: path, atomically: true, encoding: .utf8) }
        print(text)
    }

    /// The app icon: a glassy blue tile with a sun, drawn in code (no binary assets in the repo).
    static func writeIconset(to dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let px = base * scale
                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                drawIcon(size: CGFloat(px))
                NSGraphicsContext.restoreGraphicsState()
                let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/" + name))
            }
        }
    }

    /// The app icon as an image (used by the iconset and the README art).
    static func iconImage(size: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            drawIcon(size: size)
            return true
        }
    }

    /// A sun whose rays are the colours of the spectrum — light split by a prism — on a deep glass tile.
    static func drawIcon(size s: CGFloat) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let inset = s * 0.1
        let tileRect = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
        let radius = tileRect.width * 0.225
        let tile = CGPath(roundedRect: tileRect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        let space = CGColorSpaceCreateDeviceRGB()
        func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(red: r, green: g, blue: b, alpha: a) }

        // Soft drop shadow under the tile.
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03, color: color(0, 0, 0, 0.35))
        ctx.addPath(tile); ctx.setFillColor(color(0.05, 0.06, 0.14)); ctx.fillPath()
        ctx.restoreGState()

        // Tile: deep indigo to near-black.
        ctx.saveGState()
        ctx.addPath(tile); ctx.clip()
        let bg = CGGradient(colorsSpace: space, colors: [color(0.20, 0.17, 0.45), color(0.06, 0.07, 0.17)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(bg, start: CGPoint(x: tileRect.minX, y: tileRect.maxY), end: CGPoint(x: tileRect.maxX, y: tileRect.minY), options: [])

        let center = CGPoint(x: s / 2, y: s / 2)
        // A wide spectral halo behind the sun.
        let halo = CGGradient(colorsSpace: space, colors: [color(1, 1, 1, 0.30), color(0.6, 0.5, 1, 0.10), color(0.3, 0.3, 0.9, 0)] as CFArray, locations: [0, 0.45, 1])!
        ctx.drawRadialGradient(halo, startCenter: center, startRadius: 0, endCenter: center, endRadius: s * 0.42, options: [])

        // Twelve rays, each a step around the colour wheel.
        let rays = 12
        for i in 0..<rays {
            let angle = CGFloat(i) / CGFloat(rays) * 2 * .pi + .pi / 2
            let hue = CGFloat(i) / CGFloat(rays)
            let c = NSColor(hue: hue, saturation: 0.78, brightness: 1, alpha: 1).cgColor
            let inner = s * 0.215, outer = s * 0.335
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: s * 0.025, color: c.copy(alpha: 0.9))
            ctx.setStrokeColor(c)
            ctx.setLineWidth(s * 0.052)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
            ctx.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
            ctx.strokePath()
            ctx.restoreGState()
        }

        // The sun's core: bright white, slightly warm at the edge, with a glow.
        let coreR = s * 0.15
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: s * 0.06, color: color(1, 1, 1, 0.8))
        ctx.addEllipse(in: CGRect(x: center.x - coreR, y: center.y - coreR, width: coreR * 2, height: coreR * 2))
        ctx.setFillColor(color(1, 1, 1)); ctx.fillPath()
        ctx.restoreGState()
        let core = CGGradient(colorsSpace: space, colors: [color(1, 1, 1), color(1, 0.97, 0.92)] as CFArray, locations: [0.55, 1])!
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: center.x - coreR, y: center.y - coreR, width: coreR * 2, height: coreR * 2)); ctx.clip()
        ctx.drawRadialGradient(core, startCenter: center, startRadius: 0, endCenter: center, endRadius: coreR, options: [])
        ctx.restoreGState()

        // Glass: a gentle highlight across the top half and a hairline rim.
        let gloss = CGGradient(colorsSpace: space, colors: [color(1, 1, 1, 0.16), color(1, 1, 1, 0)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(gloss, start: CGPoint(x: 0, y: tileRect.maxY), end: CGPoint(x: 0, y: tileRect.midY), options: [])
        ctx.restoreGState()
        ctx.addPath(tile)
        ctx.setStrokeColor(color(1, 1, 1, 0.14)); ctx.setLineWidth(max(1, s * 0.004)); ctx.strokePath()
    }
}
