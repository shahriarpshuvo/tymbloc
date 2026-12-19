import AppKit

if CommandLine.arguments.contains("--render-voice") {
    Task.detached { await VoiceHelper.run() }
    dispatchMain()
}

if CommandLine.arguments.contains("--mcp") { ToolBridge.run() }

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
