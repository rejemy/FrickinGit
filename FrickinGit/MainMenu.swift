import AppKit

/// Builds the main menu in code so every item is easy to find and customize.
enum MainMenu {
    static func build(recentMenuDelegate: NSMenuDelegate) -> NSMenu {
        let appName = ProcessInfo.processInfo.processName
        let mainMenu = NSMenu()

        // App menu
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About \(appName)",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let servicesItem = appMenu.addItem(withTitle: "Services", action: nil, keyEquivalent: "")
        let servicesMenu = NSMenu()
        servicesItem.submenu = servicesMenu
        NSApp.servicesMenu = servicesMenu
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide \(appName)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Hide Others",
                                         action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit \(appName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        add(appMenu, titled: appName, to: mainMenu)

        // File menu
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(withTitle: "Open Repository…", action: #selector(AppDelegate.openRepository(_:)), keyEquivalent: "o")
        let recentItem = fileMenu.addItem(withTitle: "Open Recent", action: nil, keyEquivalent: "")
        let recentMenu = NSMenu(title: "Open Recent")
        recentMenu.delegate = recentMenuDelegate
        recentItem.submenu = recentMenu
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        add(fileMenu, to: mainMenu)

        // Edit menu (needed for copy/paste in text fields such as commit messages)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        add(editMenu, to: mainMenu)

        // Repository menu (actions go to the key window's RepoWindowController)
        let repoMenu = NSMenu(title: "Repository")
        repoMenu.addItem(withTitle: "New Branch…", action: #selector(RepoWindowController.newBranch(_:)), keyEquivalent: "n")
        repoMenu.addItem(withTitle: "Save to Branch…", action: #selector(RepoWindowController.commit(_:)), keyEquivalent: "s")
        repoMenu.addItem(.separator())
        let latest = repoMenu.addItem(withTitle: "Get Latest", action: #selector(RepoWindowController.getLatest(_:)), keyEquivalent: "l")
        latest.keyEquivalentModifierMask = [.command, .shift]
        let upload = repoMenu.addItem(withTitle: "Upload", action: #selector(RepoWindowController.upload(_:)), keyEquivalent: "u")
        upload.keyEquivalentModifierMask = [.command, .shift]
        repoMenu.addItem(.separator())
        repoMenu.addItem(withTitle: "Refresh", action: #selector(RepoWindowController.refresh(_:)), keyEquivalent: "r")
        repoMenu.addItem(.separator())
        repoMenu.addItem(withTitle: "Delete Branch…", action: #selector(RepoWindowController.deleteBranch(_:)), keyEquivalent: "")
        add(repoMenu, to: mainMenu)

        // Window menu
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        add(windowMenu, to: mainMenu)
        NSApp.windowsMenu = windowMenu

        // Help menu
        let helpMenu = NSMenu(title: "Help")
        add(helpMenu, to: mainMenu)
        NSApp.helpMenu = helpMenu

        return mainMenu
    }

    private static func add(_ menu: NSMenu, titled title: String? = nil, to mainMenu: NSMenu) {
        let item = NSMenuItem(title: title ?? menu.title, action: nil, keyEquivalent: "")
        item.submenu = menu
        mainMenu.addItem(item)
    }
}
