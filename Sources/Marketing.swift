import AppKit
import SwiftUI

// README and social images, rendered from the real panel views with made-up demo data
// (`Prism --marketing <folder>`). Demo mode never reads or changes anything on the Mac.

extension Model {
    static func demo() -> Model {
        let m = Model()
        m.isDemo = true
        m.staticLayout = true
        m.settings = .defaults
        let builtIn: CGDirectDisplayID = 1, monitor: CGDirectDisplayID = 2, pad: CGDirectDisplayID = 3
        m.displays = [
            DisplayInfo(id: builtIn, name: "Built-in Liquid Retina XDR Display", isBuiltIn: true, isSidecar: false,
                        isAirPlay: false, isMain: true, mirrors: 0),
            DisplayInfo(id: monitor, name: "Horizon 27 4K", isBuiltIn: false, isSidecar: false,
                        isAirPlay: false, isMain: false, mirrors: 0),
            DisplayInfo(id: pad, name: "iPad Pro", isBuiltIn: false, isSidecar: true,
                        isAirPlay: false, isMain: false, mirrors: 0),
        ]
        m.builtInBrightness = 0.74
        m.externalBrightness = [monitor: 0.62]
        m.externalMethod = [monitor: .ddc]
        m.darkMode = true
        m.nightShift = false
        m.trueTone = true
        m.trueToneAvailable = true
        let names = ["Apple XDR Display (P3-1600 nits)", "Apple Display (P3-500 nits)", "HDR Video (P3-ST 2084)",
                     "HDTV Video (BT.709-BT.1886)", "NTSC Video (BT.601 SMPTE-C)", "PAL & SECAM Video (BT.601 EBU)",
                     "Digital Cinema (P3-DCI)", "Digital Cinema (P3-D65)", "Design & Print (P3-D50)",
                     "Photography (P3-D65)", "Internet & Web (sRGB)"]
        m.presets = names.enumerated().map { PresetInfo(id: $0.offset, name: $0.element, detail: "", group: 1) }
        m.activePreset = m.presets[0]
        m.profiles = ["Adobe RGB (1998)", "Display P3", "Generic RGB Profile", "Rec. ITU-R BT.709-5", "sRGB IEC61966-2.1"]
            .map { ProfileInfo(name: $0, url: URL(fileURLWithPath: "/demo/\($0).icc")) }
        m.currentProfile = [builtIn: "Color LCD", monitor: "Horizon 27 4K"]
        m.iPads = [IPadInfo(id: "demo-ipad", name: "iPad Pro", model: "iPad Pro", connected: true)]
        m.selectedIPadID = "demo-ipad"
        m.mirrorSourceID = builtIn
        m.linkState = .unlinked
        m.accessibilityTrusted = true
        m.keysArmed = true
        m.clamshellEnabled = true
        m.clamshellStatus = .active
        m.clamshellHelperInstalled = true
        m.launchAtLogin = true
        m.macName = "MacBook Pro (16-inch)"
        m.macChip = "Apple M4 Max"
        m.screenDetails[builtIn] = ScreenDetails(maker: "Apple", model: "Built-in Liquid Retina XDR Display",
                                                 diagonalInches: 16.2, pixels: "3456 × 2234", refresh: 120, gamut: .displayP3)
        m.screenDetails[monitor] = ScreenDetails(
            maker: nil, model: "Horizon 27 4K", diagonalInches: 27, pixels: "3840 × 2160", refresh: 144,
            made: "Week 9, 2025",
            gamut: Gamut(red: .init(x: 0.676, y: 0.317), green: .init(x: 0.272, y: 0.664),
                         blue: .init(x: 0.150, y: 0.058), white: .init(x: 0.3127, y: 0.3290)),
            hdr: "HDR10 · 600 nits peak", connection: "DisplayPort", bitDepth: 10, isExternal: true, hdrKnown: true)
        m.nativeWarmth = [monitor: 6500]
        m.pictures = [monitor: PictureSettings(kelvin: 5900, contrast: 1.06, red: 0.9, saturation: 0.92)]
        m.canSaturate = [monitor]
        m.following = [monitor]
        return m
    }
}

// MARK: - Scene pieces

/// An original abstract wallpaper: light splitting into colour across a deep night sky.
struct Wallpaper: View {
    var variant = 0
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let palettes: [[Color]] = [
                [Color(red: 0.36, green: 0.20, blue: 0.95), Color(red: 0.95, green: 0.25, blue: 0.62),
                 Color(red: 1.0, green: 0.55, blue: 0.20), Color(red: 0.10, green: 0.62, blue: 1.0)],
                [Color(red: 0.10, green: 0.55, blue: 1.0), Color(red: 0.40, green: 0.25, blue: 0.95),
                 Color(red: 0.10, green: 0.85, blue: 0.75), Color(red: 0.95, green: 0.30, blue: 0.70)],
                [Color(red: 0.95, green: 0.35, blue: 0.30), Color(red: 0.55, green: 0.22, blue: 0.95),
                 Color(red: 1.0, green: 0.70, blue: 0.25), Color(red: 0.25, green: 0.45, blue: 1.0)],
                [Color(red: 0.15, green: 0.75, blue: 0.55), Color(red: 0.20, green: 0.40, blue: 1.0),
                 Color(red: 0.75, green: 0.30, blue: 0.95), Color(red: 1.0, green: 0.60, blue: 0.30)],
            ]
            let c = palettes[variant % palettes.count]
            ZStack {
                LinearGradient(colors: [Color(red: 0.03, green: 0.04, blue: 0.10), Color(red: 0.06, green: 0.05, blue: 0.16)],
                               startPoint: .top, endPoint: .bottom)
                Ellipse().fill(c[0]).frame(width: w * 0.75, height: h * 0.85).position(x: w * 0.18, y: h * 0.30).opacity(0.70)
                Ellipse().fill(c[1]).frame(width: w * 0.55, height: h * 0.70).position(x: w * 0.55, y: h * 0.78).opacity(0.60)
                Ellipse().fill(c[2]).frame(width: w * 0.45, height: h * 0.55).position(x: w * 0.92, y: h * 0.95).opacity(0.55)
                Ellipse().fill(c[3]).frame(width: w * 0.50, height: h * 0.60).position(x: w * 0.88, y: h * 0.12).opacity(0.50)
            }
            .blur(radius: min(w, h) * 0.16)
            .overlay(
                // A faint diagonal beam, the "prism" light.
                LinearGradient(colors: [.white.opacity(0), .white.opacity(0.10), .white.opacity(0)],
                               startPoint: UnitPoint(x: 0.25, y: 0), endPoint: UnitPoint(x: 0.6, y: 1))
                    .blendMode(BlendMode.plusLighter)
            )
            .clipped()
        }
    }
}

/// A Liquid Glass–style panel: the wallpaper behind it, blurred and tinted, with a bright rim.
/// It measures where it sits on the canvas, so the blurred backdrop lines up with the wallpaper.
struct GlassPanel<Content: View>: View {
    let canvas: CGSize
    var variant = 0
    var radius: CGFloat = 22
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .background(alignment: .topLeading) {
                GeometryReader { g in
                    let f = g.frame(in: .named("canvas"))
                    Wallpaper(variant: variant)
                        .frame(width: canvas.width, height: canvas.height)
                        .blur(radius: 24)
                        .offset(x: -f.minX, y: -f.minY)
                }
                .overlay(Color(red: 0.08, green: 0.08, blue: 0.12).opacity(0.55))
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.38), .white.opacity(0.08), .white.opacity(0.16)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 34, y: 18)
    }
}

/// The right end of a macOS menu bar, with Prism's item highlighted.
struct MenuBarStrip: View {
    var prismX: CGFloat
    var width: CGFloat
    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [.black.opacity(0.28), .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(width: width, height: 40)
            HStack(spacing: 18) {
                ZStack {
                    Capsule().fill(Color.white.opacity(0.22)).frame(width: 36, height: 22)
                    Image(systemName: "sun.max").font(.system(size: 14, weight: .semibold))
                }
                Image(systemName: "battery.75percent").font(.system(size: 15))
                Image(systemName: "wifi").font(.system(size: 13, weight: .semibold))
                Image(systemName: "magnifyingglass").font(.system(size: 13, weight: .semibold))
                Image(systemName: "switch.2").font(.system(size: 13, weight: .semibold))
                Text("Tue 8 Dec  9:41").font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(height: 30)
            .offset(x: prismX - 18)
        }
    }
}

/// The panel's content area, as in the app (320 pt wide, 10 pt vertical padding).
struct PanelBody<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        content().padding(.vertical, 10).frame(width: 320, alignment: .topLeading).fixedSize(horizontal: false, vertical: true)
    }
}

struct Headline: View {
    let eyebrow: String
    let title: String
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(eyebrow.uppercased()).font(.system(size: 13, weight: .bold)).tracking(2)
                .foregroundStyle(LinearGradient(colors: [Color(red: 0.55, green: 0.75, blue: 1), Color(red: 0.95, green: 0.6, blue: 1)],
                                                startPoint: .leading, endPoint: .trailing))
            Text(title).font(.system(size: 46, weight: .bold)).tracking(-1).foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Text(text).font(.system(size: 18.5, weight: .regular)).foregroundStyle(.white.opacity(0.8))
                .lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Scenes

enum Marketing {
    static let size = CGSize(width: 1000, height: 640)

    /// Text on the left, the panel on the right, both centred vertically.
    @MainActor
    static func feature<P: View>(variant: Int, eyebrow: String, title: String, text: String,
                                 @ViewBuilder panel: () -> P) -> some View {
        let content = panel()
        return ZStack {
            Wallpaper(variant: variant)
            HStack(alignment: .center, spacing: 0) {
                Headline(eyebrow: eyebrow, title: title, text: text).frame(width: 470, alignment: .leading)
                Spacer(minLength: 40)
                GlassPanel(canvas: size, variant: variant) { PanelBody { content } }
            }
            .padding(.horizontal, 66)
        }
    }

    @MainActor
    static func render(to dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        // Hero: the icon and name on the left, the panel dropping from the menu bar on the right.
        let hero = demoModel(.main)
        save(ZStack(alignment: .topLeading) {
            Wallpaper(variant: 0)
            MenuBarStrip(prismX: 670, width: size.width)
            GlassPanel(canvas: size) { PanelBody { MainPage(model: hero) } }
                .offset(x: 510, y: 38)
            VStack(alignment: .leading, spacing: 18) {
                Image(nsImage: DevTools.iconImage(size: 300)).resizable().frame(width: 104, height: 104)
                    .shadow(color: .black.opacity(0.4), radius: 14, y: 8)
                Text("Prism").font(.system(size: 84, weight: .bold)).tracking(-2.5).foregroundStyle(.white)
                Text("Every display setting\non your Mac, one click away.")
                    .font(.system(size: 27, weight: .medium)).foregroundStyle(.white.opacity(0.84)).lineSpacing(4)
            }
            .offset(x: 70, y: 150)
        }, size: size, to: dir + "/hero.png")

        let presets = demoModel(.builtIn)
        save(feature(variant: 1, eyebrow: "Pro display modes", title: "Reference presets.\nOne click.",
                     text: "Switch the built-in display between Apple XDR, Photography, Design & Print, HDTV Video and Digital Cinema modes, and choose the colour profile for every screen.") {
            VStack(alignment: .leading, spacing: 0) {
                DetailHeader(title: "Built-in Liquid Retina XDR Display") {}
                MacCard(model: presets)
                SectionTitle(text: "Preset")
                ForEach(presets.presets) { p in CheckRow(title: p.name, checked: p.id == 0) {} }
            }
        }, size: size, to: dir + "/presets.png")

        let monitor = demoModel(.external(2))
        save(feature(variant: 2, eyebrow: "Know your screens", title: "Every monitor,\nidentified.",
                     text: "Prism reads what each display reports about itself: maker, model, size, colour gamut, white point and HDR. Then it helps the monitor match your Mac, with brightness that follows the built-in screen and white balance worked out from the panel's own primaries.") {
            VStack(alignment: .leading, spacing: 0) {
                DetailHeader(title: "Horizon 27 4K") {}
                ScreenCard(details: monitor.screenDetails[2]!, reference: .displayP3, referenceName: "Your Mac")
                MatchSection(model: monitor, id: 2)
            }
        }, size: size, to: dir + "/identify.png")

        let tune = demoModel(.external(2))
        save(feature(variant: 1, eyebrow: "Picture controls", title: "Tune the picture.\nTame the reds.",
                     text: "Saturation, contrast, midtones, tint and separate red, green and blue levels for every monitor. Saturation comes from a colour profile Prism builds from the panel's own primaries; the rest go straight into the monitor's picture.") {
            VStack(alignment: .leading, spacing: 0) {
                DetailHeader(title: "Horizon 27 4K") {}
                PictureSection(model: tune, id: 2, levelsOpen: true)
            }
        }, size: size, to: dir + "/picture.png")

        let custom = demoModel(.advanced)
        custom.settings.batteryLimit = 30
        custom.settings.idleSleep = 15
        custom.settings.shortcut = .ctrlOptP
        save(feature(variant: 3, eyebrow: "Advanced settings", title: "Make it\nyours.",
                     text: "Choose the battery level where the lid-closed hold lets go, how long the Mac may sit idle, how dark software dimming goes, the menu bar icon, a keyboard shortcut and which sections the panel shows.") {
            VStack(alignment: .leading, spacing: 0) {
                DetailHeader(title: "Advanced Settings") {}
                LidSettings(model: custom)
                PanelDivider()
                MenuBarSettings(model: custom)
            }
        }, size: size, to: dir + "/advanced.png")

        // Brightness keys: the bar under the menu bar, and the settings for it.
        let keys = demoModel(.advanced)
        let bar = HUDLevel()
        bar.level = 0.6875
        save(ZStack(alignment: .topLeading) {
            Wallpaper(variant: 2)
            MenuBarStrip(prismX: 670, width: size.width)
            GlassPanel(canvas: size, variant: 2, radius: BrightnessHUDView.size.height / 2) { BrightnessHUDView(state: bar) }
                .offset(x: (size.width - BrightnessHUDView.size.width) / 2, y: 40)
            Headline(eyebrow: "Brightness keys", title: "Your monitor.\nYour keys.",
                     text: "Put the pointer on your monitor and the brightness keys dim it, lid open or closed. Any keyboard. Each press glides one of sixteen steps, and a brightness bar in macOS's style fills along with it. Prism never sees what you type.")
                .frame(width: 470, alignment: .leading)
                .offset(x: 66, y: 196)
            GlassPanel(canvas: size, variant: 2) {
                PanelBody {
                    VStack(alignment: .leading, spacing: 0) {
                        DetailHeader(title: "Advanced Settings") {}
                        KeySettings(model: keys)
                    }
                }
            }
            .offset(x: size.width - 66 - 320, y: 124)
        }, size: size, to: dir + "/keys.png")

        // Updates: the box at the top of the panel, and every version on the Updates page.
        let upd = demoModel(.main)
        upd.settings.showAppearance = false
        upd.settings.showIPad = false
        upd.settings.showLidClosed = false
        upd.displays.removeAll { $0.isSidecar }
        upd.currentVersion = Version("1.3.0")!
        upd.releases = demoReleases(including: "1.4.0")
        save(feature(variant: 2, eyebrow: "Updates", title: "A new version?\nIgnore or Install.",
                     text: "When a new version comes out, a small box at the top of the panel says so. Install it in one click, or turn on automatic updates and let Prism do it while you're away. Every download is checked before it's installed.") {
            MainPage(model: upd)
        }, size: size, to: dir + "/updates.png")

        let versions = demoModel(.updates)
        versions.currentVersion = Version("1.3.0")!
        versions.releases = demoReleases(including: nil)
        versions.lastUpdateCheck = Date().addingTimeInterval(-600)
        save(feature(variant: 1, eyebrow: "Any version", title: "Prefer an older one?\nGo back.",
                     text: "Every released version is listed with what changed. Pick any of them, newer or older, and Prism installs it and restarts. Nothing is ever left half-installed.") {
            VStack(alignment: .leading, spacing: 0) {
                DetailHeader(title: "Updates") {}
                SectionTitle(text: "All Versions")
                ForEach(versions.releases) { r in
                    VersionRow(model: versions, release: r, latest: r.id == "1.3.0", expanded: r.id == "1.2.0", busy: false) {}
                }
            }
        }, size: size, to: dir + "/versions.png")

        let pad = demoModel(.iPad)
        save(feature(variant: 3, eyebrow: "Sidecar + Universal Control", title: "Your iPad,\nthree ways.",
                     text: "Extend your desktop onto it, mirror any display to it, or link your keyboard and trackpad so one pointer moves across both. Prism shows your iPad by its own name.") {
            IPadPage(model: pad)
        }, size: size, to: dir + "/ipad.png")

        let lid = demoModel(.main)
        save(feature(variant: 0, eyebrow: "Lid closed on battery", title: "Close the lid.\nKeep working.",
                     text: "macOS only keeps running with the lid closed while it's on the charger. Prism lifts that limit, but only while an external display is connected. Unplug the display, run the battery low, leave the Mac idle or quit Prism, and it sleeps as usual.") {
            VStack(alignment: .leading, spacing: 0) {
                ClamshellSection(model: lid)
                PanelDivider()
                SectionTitle(text: "All the admin rule allows, nothing else:")
                Text("/usr/bin/pmset -a disablesleep 0\n/usr/bin/pmset -a disablesleep 1")
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(.white.opacity(0.92))
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.35)))
                    .padding(.horizontal, 16).padding(.top, 2).padding(.bottom, 6)
            }
        }, size: size, to: dir + "/lid.png")

        renderLooks(to: dir)

        // Social preview (GitHub's recommended 1280 × 640).
        let social = CGSize(width: 1280, height: 640)
        let soc = demoModel(.main)
        save(ZStack(alignment: .topLeading) {
            Wallpaper(variant: 0)
            HStack(spacing: 28) {
                Image(nsImage: DevTools.iconImage(size: 300)).resizable().frame(width: 132, height: 132)
                    .shadow(color: .black.opacity(0.4), radius: 14, y: 8)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Prism").font(.system(size: 100, weight: .bold)).tracking(-3).foregroundStyle(.white)
                    Text("Every display setting on your Mac,\none click away.")
                        .font(.system(size: 30, weight: .medium)).foregroundStyle(.white.opacity(0.84))
                }
            }
            .offset(x: 80, y: 200)
            GlassPanel(canvas: social) { PanelBody { MainPage(model: soc) } }
                .offset(x: 890, y: 70)
        }, size: social, scale: 1, to: dir + "/social.png")

        // The icon on its own.
        if let tiff = DevTools.iconImage(size: 512).tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir + "/icon.png"))
        }
    }

    /// The real releases (with their real dates), plus an example future one for the update box.
    /// Looks: all seven panel looks side by side, and every brightness bar look.
    @MainActor
    static func renderLooks(to dir: String) {
        let styles = PanelStyle.allCases.filter { $0 != .automatic }
        let short: [PanelStyle: String] = [.macintosh: "1984", .platinum: "Mac OS 8 and 9", .aqua: "10.0 to 10.4",
                                           .leopard: "10.5 to 10.9", .yosemite: "10.10 to 10.15", .bigSur: "macOS 11 to 15",
                                           .glass: "macOS 26 on"]
        let models = styles.map { style -> Model in
            let m = demoModel(.main)
            m.settings.choosePanel(style)
            return m
        }
        // Each panel at its own natural height, measured once.
        let heights = models.map { m -> CGFloat in
            let r = ImageRenderer(content: RootView(model: m).frame(width: 320).fixedSize(horizontal: false, vertical: true))
            return r.cgImage.map { CGFloat($0.height) } ?? 600
        }
        let scale: CGFloat = 0.385, gap: CGFloat = 12
        let tileWidth = 320 * scale
        let rowWidth = CGFloat(styles.count) * tileWidth + CGFloat(styles.count - 1) * gap
        let top: CGFloat = 290
        save(ZStack(alignment: .topLeading) {
            Wallpaper(variant: 3)
            VStack(spacing: 12) {
                Text("LOOKS").font(.system(size: 13, weight: .bold)).tracking(2)
                    .foregroundStyle(LinearGradient(colors: [Color(red: 0.55, green: 0.75, blue: 1), Color(red: 0.95, green: 0.6, blue: 1)],
                                                    startPoint: .leading, endPoint: .trailing))
                Text("Every Mac since 1984.").font(.system(size: 46, weight: .bold)).tracking(-1).foregroundStyle(.white)
                Text("Dress Prism's panel and its brightness bar as the first Macintosh, Mac OS 8 and 9, Aqua, Leopard, Yosemite, Big Sur or Liquid Glass. Automatic follows your macOS.")
                    .font(.system(size: 18.5)).foregroundStyle(.white.opacity(0.8)).lineSpacing(4)
                    .multilineTextAlignment(.center).frame(width: 760)
            }
            .frame(width: size.width).offset(y: 122)
            ForEach(Array(styles.enumerated()), id: \.offset) { i, style in
                let x = (size.width - rowWidth) / 2 + CGFloat(i) * (tileWidth + gap)
                LookTile(style: style, model: models[i], scale: scale, height: heights[i], canvas: size, variant: 3)
                    .offset(x: x, y: top)
                VStack(spacing: 2) {
                    Text(style.name).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white)
                    Text(short[style] ?? "").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.7))
                }
                .frame(width: tileWidth + gap)
                .offset(x: x - gap / 2, y: top + (heights.max() ?? 600) * scale + 12)
            }
        }, size: size, to: dir + "/looks.png")

        // The brightness bars: the two squares on top, the four bars below, each named.
        let state = HUDLevel()
        state.level = 10.5 / 16
        let x0 = size.width - 66 - 424
        func caption(_ text: String) -> some View {
            Text(text).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
        }
        let rows: [(BarStyle, String)] = [(.macintosh, "Macintosh"), (.platinum, "Platinum"), (.tahoe, "Tahoe"), (.segmented, "macOS 27")]
        save(ZStack(alignment: .topLeading) {
            Wallpaper(variant: 0)
            Headline(eyebrow: "Brightness bar looks", title: "The bar gets\na look, too.",
                     text: "From the frosted square of OS X 10.10 to macOS 15, and Aqua's before it, to the bars of macOS 26 and 27. The first Macintosh and Mac OS 8 and 9 had none on screen, so theirs are new, drawn in the style of their day. Pick one, or let it follow the panel.")
                .frame(width: 400, alignment: .leading)
                .offset(x: 66, y: 140)
            BarTile(style: .aqua, state: state, canvas: size, variant: 0).offset(x: x0, y: 42)
            caption("Aqua").frame(width: 200).offset(x: x0, y: 250)
            BarTile(style: .yosemite, state: state, canvas: size, variant: 0).offset(x: x0 + 224, y: 42)
            caption("Yosemite").frame(width: 200).offset(x: x0 + 224, y: 250)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                let y = 298 + CGFloat(i) * 78
                BarTile(style: row.0, state: state, canvas: size, variant: 0).offset(x: x0, y: y)
                caption(row.1).frame(height: row.0.size.height).offset(x: x0 + 312, y: y)
            }
        }, size: size, to: dir + "/bars.png")
    }

    private static func demoReleases(including future: String?) -> [Release] {
        let f = ISO8601DateFormatter()
        let base = "https://github.com/Ranbo-codez/Prism/releases/download"
        func r(_ v: String, _ date: String, _ notes: String) -> Release {
            Release(version: Version(v)!, title: "Prism \(v)", notes: notes, published: f.date(from: date), page: nil,
                    dmg: .init(url: URL(string: "\(base)/v\(v)/Prism.dmg")!, size: 0, digest: nil),
                    signature: Version(v)! >= UpdateTrust.firstSigned ? .init(url: URL(string: "\(base)/v\(v)/Prism.dmg.sig")!, size: 0, digest: nil) : nil)
        }
        var list = [
            r("1.3.0", "2026-12-10T18:00:00Z", "- Updates inside Prism: install new versions, or go back to any earlier one\n- Optional automatic updates"),
            r("1.2.0", "2026-12-10T07:52:20Z", "- Brightness keys for monitors with the lid closed\n- A brightness bar in macOS's style, placed where you like"),
            r("1.1.0", "2026-12-09T11:31:29Z", "- Picture controls and monitor matching"),
            r("1.0.0", "2026-12-09T07:38:15Z", "- First release"),
        ]
        if let future { list.insert(r(future, "2027-01-15T10:00:00Z", "- An example of a future release"), at: 0) }
        return list
    }

    @MainActor
    private static func demoModel(_ page: Page) -> Model {
        let m = Model.demo()
        m.page = page
        return m
    }

    @MainActor
    private static func save<V: View>(_ view: V, size: CGSize, scale: CGFloat = 2, to path: String) {
        let content = view
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .coordinateSpace(name: "canvas")
            .clipped()
            .environment(\.colorScheme, .dark)
            .tint(Color(red: 0.04, green: 0.52, blue: 1))
        let renderer = ImageRenderer(content: content)
        renderer.scale = scale
        guard let image = renderer.cgImage else { print("render failed: \(path)"); return }
        let rep = NSBitmapImageRep(cgImage: image)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
        print("Wrote \(path) (\(image.width)×\(image.height), \(png.count / 1024) KB)")
    }
}
