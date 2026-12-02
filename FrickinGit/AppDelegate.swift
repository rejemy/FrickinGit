import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var repoWindows: [RepoWindowController] = []

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.build()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if repoWindows.isEmpty {
            openRepository(nil)
        }
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    // MARK: - Actions

    @objc func openRepository(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Open"
        panel.message = "Choose the folder of a git repository"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openWindow(for: url)
    }

    private func openWindow(for url: URL) {
        if let existing = repoWindows.first(where: { $0.repoURL == url }) {
            existing.showWindow(nil)
            return
        }
        let controller = RepoWindowController(repoURL: url)
        controller.onClose = { [weak self] closed in
            self?.repoWindows.removeAll { $0 === closed }
        }
        repoWindows.append(controller)
        controller.showWindow(nil)
    }
}
