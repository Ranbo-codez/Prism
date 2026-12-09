import AppKit
import SwiftUI

/// Command-line helpers used while developing and testing Prism.
///   Prism --selftest          read-only report of everything Prism can see
///   Prism --selftest-write    flips each setting and puts it back, reporting PASS/FAIL
///   Prism --snapshot out.png [main|builtIn|external|iPad|options]
///   Prism --ax-dump [file]    dumps Control Center's Display panel (needs Accessibility)
///   Prism --icon dir.iconset  renders the app icon
enum DevTools {
    static func spin(_ seconds: Double) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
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
        }
        print("Dark Mode: \(model.darkMode)  Night Shift: \(model.nightShift) (supported \(model.nightShiftSupported), warmth \(String(format: "%.2f", model.nightShiftWarmth)))  True Tone: \(model.trueTone) (available \(model.trueToneAvailable))")
        print("iPads: " + (model.iPads.isEmpty ? "none" : model.iPads.map { "\($0.name) [\($0.model)]\($0.connected ? " connected" : "")" }.joined(separator: ", ")))
        print("Accessibility trusted: \(KeyboardMouseLink.isTrusted)")
        let power = ClamshellKeeper.power()
        print("Clamshell: enabled=\(ClamshellKeeper.shared.enabled) helper=\(ClamshellKeeper.shared.helperInstalled) SleepDisabled=\(ClamshellKeeper.sleepDisabled) lidClosed=\(ClamshellKeeper.lidClosed) onAC=\(power.onAC) battery=\(power.percent.map(String.init) ?? "?")% status=\(ClamshellKeeper.shared.status)")
        print("Installed display profiles: \(ColorProfiles.installedDisplayProfiles().count)")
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
        model.refreshDisplays()
        spin(2.5)
        model.refresh()
        switch page {
        case "builtIn": if let b = model.builtIn { model.page = .builtIn; model.loadDetails(for: b.id) }
        case "external": if let e = model.externals.first { model.page = .external(e.id); model.loadDetails(for: e.id) }
        case "iPad": model.page = .iPad
        case "options": model.page = .options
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

    static func axDump(to path: String?) {
        let text = KeyboardMouseLink.shared.dump()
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

    private static func drawIcon(size s: CGFloat) {
        let inset = s * 0.1
        let rect = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
        let tile = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.225, yRadius: rect.width * 0.225)
        NSGradient(colors: [NSColor(red: 0.16, green: 0.42, blue: 0.98, alpha: 1),
                            NSColor(red: 0.47, green: 0.25, blue: 0.93, alpha: 1)])?.draw(in: tile, angle: -60)
        NSGradient(colors: [NSColor.white.withAlphaComponent(0.28), NSColor.white.withAlphaComponent(0)])?
            .draw(in: NSBezierPath(roundedRect: NSRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height / 2),
                                   xRadius: rect.width * 0.225, yRadius: rect.width * 0.225), angle: -90)
        let config = NSImage.SymbolConfiguration(pointSize: s * 0.42, weight: .semibold)
            .applying(.init(paletteColors: [.white]))
        if let sun = NSImage(systemSymbolName: "sun.max.fill", accessibilityDescription: nil)?.withSymbolConfiguration(config) {
            let sz = sun.size
            sun.draw(in: NSRect(x: (s - sz.width) / 2, y: (s - sz.height) / 2, width: sz.width, height: sz.height))
        }
    }
}
