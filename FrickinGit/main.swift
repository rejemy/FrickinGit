import AppKit

// Pure AppKit entry point: no storyboard, no SwiftUI App.
// Top-level code always runs on the main thread; tell the compiler so.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let appDelegate = AppDelegate()
    app.delegate = appDelegate
    withExtendedLifetime(appDelegate) {
        _ = NSApplicationMain(CommandLine.argc, CommandLine.unsafeArgv)
    }
}
