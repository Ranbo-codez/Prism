import AppKit
import SwiftUI

/// Where the brightness bar appears (Options › Advanced).
enum HUDPosition: String, Codable, CaseIterable {
    case topLeft, topCenter, topRight, middleLeft, center, middleRight, bottomLeft, bottomCenter, bottomRight

    var label: String {
        switch self {
        case .topLeft: return "Top left"
        case .topCenter: return "Top centre"
        case .topRight: return "Top right"
        case .middleLeft: return "Left"
        case .center: return "Centre"
        case .middleRight: return "Right"
        case .bottomLeft: return "Bottom left"
        case .bottomCenter: return "Bottom centre"
        case .bottomRight: return "Bottom right"
        }
    }

    /// 0 = top, 1 = middle, 2 = bottom; 0 = left, 1 = centre, 2 = right.
    var row: Int { (HUDPosition.allCases.firstIndex(of: self) ?? 1) / 3 }
    var column: Int { (HUDPosition.allCases.firstIndex(of: self) ?? 1) % 3 }
    static func at(row: Int, column: Int) -> HUDPosition { allCases[min(max(row, 0), 2) * 3 + min(max(column, 0), 2)] }

    init(from decoder: Decoder) throws {
        self = HUDPosition(rawValue: (try? decoder.singleValueContainer().decode(String.self)) ?? "") ?? .topCenter
    }
}

/// A rounded glass backing for a borderless window's content. The rounded, clipping container makes the window
/// itself that shape, so the shadow macOS draws from it is rounded too (no square corners on dark backgrounds).
func roundedGlass(around content: NSView, cornerRadius: CGFloat, fallback: NSVisualEffectView.Material) -> NSView {
    if #available(macOS 26.0, *) {
        let glass = NSGlassEffectView()
        glass.cornerRadius = cornerRadius
        glass.contentView = content
        let clip = NSView()
        clip.wantsLayer = true
        clip.layer?.backgroundColor = NSColor.clear.cgColor
        clip.layer?.cornerRadius = cornerRadius
        clip.layer?.cornerCurve = .continuous
        clip.layer?.masksToBounds = true
        glass.frame = clip.bounds
        glass.autoresizingMask = [.width, .height]
        clip.addSubview(glass)
        return clip
    }
    let fx = NSVisualEffectView()
    fx.material = fallback
    fx.blendingMode = .behindWindow
    fx.state = .active
    fx.wantsLayer = true
    fx.layer?.cornerRadius = cornerRadius
    fx.layer?.cornerCurve = .continuous
    fx.layer?.masksToBounds = true
    content.frame = fx.bounds
    content.autoresizingMask = [.width, .height]
    fx.addSubview(content)
    return fx
}

final class HUDLevel: ObservableObject {
    @Published var level: Double = 1
}

/// The bar's content: a sun and 16 segments, laid out like macOS 27's own brightness bar.
struct BrightnessHUDView: View {
    @ObservedObject var state: HUDLevel
    @Environment(\.colorScheme) private var scheme

    static let size = CGSize(width: 298, height: 64)
    static let segments = 16

    var body: some View {
        let ink: Color = scheme == .dark ? .white : Color.black.opacity(0.82)
        HStack(spacing: 0) {
            Image(systemName: "sun.max.fill")
                .font(.system(size: 26, weight: .semibold))
                .frame(width: 32)
                .padding(.leading, 19)
                .padding(.trailing, 10)
            BrightnessSegments(level: state.level, ink: ink)
                .frame(width: 206, height: 4)
            Spacer(minLength: 0)
        }
        .foregroundStyle(ink)
        .frame(width: Self.size.width, height: Self.size.height)
        .accessibilityElement()
        .accessibilityLabel("Brightness \(Int((state.level * 100).rounded())) percent")
    }
}

struct BrightnessSegments: View {
    let level: Double
    let ink: Color

    var body: some View {
        GeometryReader { g in
            let count = BrightnessHUDView.segments
            let gap: CGFloat = 1.8
            let width = (g.size.width - gap * CGFloat(count - 1)) / CGFloat(count)
            HStack(spacing: gap) {
                ForEach(0..<count, id: \.self) { i in
                    // Each segment is a sixteenth; the one the level ends in fills part-way (⌥⇧ quarter steps).
                    let fill = min(max(level * Double(count) - Double(i), 0), 1)
                    ZStack(alignment: .leading) {
                        Capsule().fill(ink.opacity(0.22))
                        Capsule().fill(ink).frame(width: width * fill)
                    }
                    .frame(width: width)
                }
            }
        }
    }
}

/// Shows the brightness bar on a screen for a moment after each press.
final class BrightnessHUD {
    static let shared = BrightnessHUD()

    private let state = HUDLevel()
    private var panel: NSPanel?
    private var generation = 0
    static let visibleFor: TimeInterval = 1.5

    var isVisible: Bool { (panel?.isVisible ?? false) && (panel?.alphaValue ?? 0) > 0 }
    var frame: NSRect? { panel?.frame }
    var level: Double { state.level }

    /// Shows the bar (fading in if it was hidden) and keeps it up for a moment after the last call.
    func show(level: Double, on display: CGDirectDisplayID, position: HUDPosition) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        state.level = level

        let screen = NSScreen.screens.first { BrightnessKeys.screenID($0) == display } ?? NSScreen.main ?? NSScreen.screens[0]
        let target = Self.frame(in: screen.visibleFrame, position: position)
        let moved = panel.frame != target
        if moved { panel.setFrame(target, display: false) }

        generation += 1
        let mine = generation
        if !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            panel.display()
            panel.invalidateShadow()
        } else if moved {
            panel.invalidateShadow()
        }
        // Fade in, or back up if it was already fading out.
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.visibleFor) { [weak self] in
            guard let self, self.generation == mine else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.35
                panel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                guard let self, self.generation == mine else { return }
                panel.orderOut(nil)
            })
        }
    }

    /// Moves the bar's fill without restarting its timer (called on every frame of a brightness glide).
    func setLevel(_ level: Double) {
        guard panel?.isVisible == true else { return }
        state.level = level
    }

    func hide() {
        generation += 1
        panel?.orderOut(nil)
    }

    static func frame(in visible: NSRect, position: HUDPosition) -> NSRect {
        let size = BrightnessHUDView.size
        let x: CGFloat, y: CGFloat
        switch position.column {
        case 0: x = visible.minX + 10
        case 1: x = visible.midX - size.width / 2
        default: x = visible.maxX - size.width - 10
        }
        switch position.row {
        case 0: y = visible.maxY - size.height - 8      // just under the menu bar
        case 1: y = visible.midY - size.height / 2
        default: y = visible.minY + 60                  // clear of the Dock
        }
        return NSRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height)
    }

    private func makePanel() -> NSPanel {
        let size = BrightnessHUDView.size
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.overlayWindow)))
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.animationBehavior = .none

        let hosting = NSHostingView(rootView: BrightnessHUDView(state: state))
        hosting.sizingOptions = []
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]
        p.contentView = roundedGlass(around: hosting, cornerRadius: size.height / 2, fallback: .hudWindow)
        return p
    }
}
