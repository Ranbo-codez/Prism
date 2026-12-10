import AppKit

let arguments = CommandLine.arguments
func argument(after flag: String) -> String? {
    guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
    return arguments[i + 1]
}

_ = NSApplication.shared

if arguments.contains("--selftest") {
    DevTools.report(); exit(0)
}
if arguments.contains("--selftest-write") {
    DevTools.writeTest(); exit(0)
}
if let dir = argument(after: "--selftest-menubar") {
    MainActor.assumeIsolated { DevTools.menuBarTest(dir: dir) }; exit(0)
}
if arguments.contains("--post-toggle") {
    DistributedNotificationCenter.default().postNotificationName(.init("com.ranbirdhall.prism.toggle"), object: nil, deliverImmediately: true)
    exit(0)
}
if arguments.contains("--selftest-scroll") {
    MainActor.assumeIsolated { DevTools.scrollTest() }; exit(0)
}
if arguments.contains("--selftest-updates") {
    MainActor.assumeIsolated { DevTools.updatesTest() }; exit(0)
}
if let dir = argument(after: "--render-looks") {
    MainActor.assumeIsolated { DevTools.renderLooks(dir: dir) }; exit(0)
}
if let dir = argument(after: "--render-cards") {
    MainActor.assumeIsolated { DevTools.renderCards(dir: dir) }; exit(0)
}
if arguments.contains("--make-release-key") {
    DevTools.makeReleaseKey(); exit(0)
}
if let path = argument(after: "--sign-update") {
    exit(DevTools.signUpdate(path) ? 0 : 1)
}
if let dir = argument(after: "--post-brightness") {
    DevTools.postBrightness(up: dir == "up", special: arguments.contains("--special")); exit(0)
}
if let secs = argument(after: "--watch-keys").flatMap(Double.init) {
    MainActor.assumeIsolated { DevTools.watchKeys(seconds: secs) }; exit(0)
}
if let secs = argument(after: "--diagnose-keys").flatMap(Double.init) {
    MainActor.assumeIsolated { DevTools.watchKeys(seconds: secs, hotKeys: true) }; exit(0)
}
if arguments.contains("--selftest-keys") {
    let dir = argument(after: "--selftest-keys").flatMap { $0.hasPrefix("--") ? nil : $0 }
    MainActor.assumeIsolated { DevTools.keysTest(dir: dir) }; exit(0)
}
if arguments.contains("--selftest-settings") {
    MainActor.assumeIsolated { DevTools.settingsTest() }; exit(0)
}
if arguments.contains("--selftest-picture") {
    MainActor.assumeIsolated { DevTools.pictureTest() }; exit(0)
}
if arguments.contains("--selftest-warmth") {
    MainActor.assumeIsolated { DevTools.warmthTest() }; exit(0)
}
if arguments.contains("--selftest-sidecar") {
    DevTools.sidecarTest(); exit(0)
}
if let path = argument(after: "--snapshot") {
    let page = argument(after: path) ?? "main"
    MainActor.assumeIsolated { DevTools.snapshot(to: path, page: page) }
    exit(0)
}
if arguments.contains("--ax-dump") {
    let file = argument(after: "--ax-dump")
    DevTools.axDump(to: file, module: file.flatMap { argument(after: $0) }); exit(0)
}
if let dir = argument(after: "--marketing") {
    MainActor.assumeIsolated { Marketing.render(to: dir) }
    exit(0)
}
if let dir = argument(after: "--icon") {
    DevTools.writeIconset(to: dir); exit(0)
}

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.run()
