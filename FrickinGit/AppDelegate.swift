import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var repoWindows: [RepoWindowController] = []
    private var isTerminating = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.build(recentMenuDelegate: self)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // `-OpenRepo /path` on the command line opens that repo (handy during development).
        var toOpen = RecentRepos.openAtQuit
        if let path = UserDefaults.standard.string(forKey: "OpenRepo") {
            toOpen = [URL(fileURLWithPath: path, isDirectory: true)]
        }
        toOpen = toOpen.filter { FileManager.default.fileExists(atPath: $0.path) }

        if toOpen.isEmpty {
            openRepository(nil)
        } else {
            toOpen.forEach { open($0) }
        }
        #if DEBUG
        DebugSnapshot.scheduleIfRequested()
        #endif
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        RecentRepos.openAtQuit = repoWindows.map(\.repoURL)
        isTerminating = true
        return .terminateNow
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag && repoWindows.isEmpty { openRepository(nil) }
        return true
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
        open(url)
    }

    @objc func openRecent(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        open(url)
    }

    @objc func clearRecent(_ sender: Any?) {
        RecentRepos.clearRecent()
    }

    /// Opens a window for the repository containing `folder`, or explains why it can't.
    func open(_ folder: URL) {
        Task {
            guard let root = await Repo.repositoryRoot(for: folder) else {
                let alert = NSAlert()
                alert.messageText = "“\(folder.lastPathComponent)” isn't a git repository"
                alert.informativeText = "Choose the folder you cloned the project into. It's the one with a hidden .git folder inside."
                alert.runModal()
                return
            }
            showWindow(for: root)
        }
    }

    private func showWindow(for url: URL) {
        RecentRepos.noteOpened(url)
        if let existing = repoWindows.first(where: { $0.repoURL == url }) {
            existing.showWindow(nil)
            return
        }
        let controller = RepoWindowController(repo: Repo(url: url))
        controller.onClose = { [weak self] closed in
            guard let self, !self.isTerminating else { return }
            self.repoWindows.removeAll { $0 === closed }
        }
        repoWindows.append(controller)
        controller.showWindow(nil)
    }

    // MARK: - Open Recent menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let recent = RecentRepos.recent
        for url in recent {
            let item = menu.addItem(withTitle: url.lastPathComponent, action: #selector(openRecent(_:)), keyEquivalent: "")
            item.representedObject = url
            item.toolTip = url.path
            item.image = NSWorkspace.shared.icon(forFile: url.path)
            item.image?.size = NSSize(width: 16, height: 16)
        }
        if !recent.isEmpty { menu.addItem(.separator()) }
        menu.addItem(withTitle: "Clear Menu", action: recent.isEmpty ? nil : #selector(clearRecent(_:)), keyEquivalent: "")
    }
}
