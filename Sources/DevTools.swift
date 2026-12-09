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
            dimmer.setGains(d.id, g); spin(0.3)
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
