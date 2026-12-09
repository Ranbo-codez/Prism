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
if arguments.contains("--selftest-sidecar") {
    DevTools.sidecarTest(); exit(0)
}
if let path = argument(after: "--snapshot") {
    let page = argument(after: path) ?? "main"
    MainActor.assumeIsolated { DevTools.snapshot(to: path, page: page) }
    exit(0)
}
if arguments.contains("--ax-dump") {
    DevTools.axDump(to: argument(after: "--ax-dump")); exit(0)
}
if let dir = argument(after: "--icon") {
    DevTools.writeIconset(to: dir); exit(0)
}

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.run()
