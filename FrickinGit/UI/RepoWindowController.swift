import AppKit

/// One window per repository: toolbar (controls), banner, changed-files list, footer (status).
final class RepoWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate {
    let repo: Repo
    var repoURL: URL { repo.url }
    var onClose: ((RepoWindowController) -> Void)?

    private let fileList: FileListViewController
    private let banner = BannerView()
    private let footer = FooterView()
    private let headerBand = HeaderBandView()
    private let statusPill = StatusPillView()
    private let branchPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private var items: [NSToolbarItem.Identifier: NSToolbarItem] = [:]
    private var buttons: [NSToolbarItem.Identifier: NSButton] = [:]
    private var selectedFile: ChangedFile?

    init(repo: Repo) {
        self.repo = repo
        self.fileList = FileListViewController(repoURL: repo.url)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 620),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = repo.url.lastPathComponent
        window.representedURL = repo.url
        window.minSize = NSSize(width: 720, height: 420)
        window.toolbarStyle = .expanded
        // The header band paints the title bar and toolbar area, so make them see-through.
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        super.init(window: window)
        window.delegate = self

        let toolbar = NSToolbar(identifier: "RepoToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar

        // Assigning a content view controller resizes the window to the controller's view,
        // so restore or set the frame afterwards.
        window.contentViewController = makeContentController()
        pinBelowTitlebar(window)
        window.setContentSize(NSSize(width: 960, height: 620))
        window.setFrameAutosaveName("RepoWindow:\(repo.url.path)")
        if !window.setFrameUsingName(window.frameAutosaveName) {
            window.center()
        }

        fileList.onSelectionChange = { [weak self] file in
            self?.selectedFile = file
            self?.updateFooter()
        }
        fileList.onNotYet = { [weak self] title, detail in self?.notYet(title, detail) }

        repo.onChange = { [weak self] in self?.updateUI() }
        banner.hide()
        updateUI()
        repo.startWatching()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: - Layout

    private let contentStack = NSStackView()

    private func makeContentController() -> NSViewController {
        let stack = contentStack
        [banner, fileList.view, footer].forEach(stack.addArrangedSubview)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.distribution = .fill
        for view in stack.arrangedSubviews {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        fileList.view.setContentHuggingPriority(.defaultLow, for: .vertical)
        fileList.view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)

        let root = NSView()
        headerBand.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(headerBand)
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            headerBand.topAnchor.constraint(equalTo: root.topAnchor),
            headerBand.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            headerBand.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])

        let controller = NSViewController()
        controller.view = root
        controller.addChild(fileList)
        return controller
    }

    /// The content view runs under the title bar; the band fills that area and everything else starts below it.
    private func pinBelowTitlebar(_ window: NSWindow) {
        guard let guide = window.contentLayoutGuide as? NSLayoutGuide else { return }
        NSLayoutConstraint.activate([
            headerBand.bottomAnchor.constraint(equalTo: guide.topAnchor),
            contentStack.topAnchor.constraint(equalTo: guide.topAnchor),
        ])
    }

    // MARK: - Window

    func windowDidBecomeKey(_ notification: Notification) {
        repo.refresh()
    }

    func windowWillClose(_ notification: Notification) {
        repo.stopWatching()
        onClose?(self)
    }

    // MARK: - Updating

    private func updateUI() {
        guard let window else { return }
        let snapshot = repo.snapshot

        if let snapshot {
            window.subtitle = snapshot.currentBranch.map { "on \($0)" } ?? "not on a branch"
            rebuildBranchMenu(snapshot)
            fileList.update(files: snapshot.files)
        }
        let mood = RepoMood(snapshot: snapshot, error: repo.lastError)
        headerBand.mood = mood
        statusPill.set(mood: mood)
        updateToolbarState(snapshot)
        updateBanner(snapshot)
        updateFooter()
    }

    private func updateToolbarState(_ snapshot: RepoSnapshot?) {
        let onBranch = snapshot.map { !$0.isOnMain && $0.currentBranch != nil } ?? false
        let uncommitted = snapshot?.uncommittedCount ?? 0

        buttons[.commit]?.isEnabled = uncommitted > 0
        buttons[.commit]?.toolTip = snapshot?.isOnMain == true
            ? "Changes made on main need a branch before they can be saved."
            : "Save your changes into this branch."

        let ahead = snapshot?.mainAheadCount ?? 0
        buttons[.getLatest]?.isEnabled = snapshot?.hasRemote ?? false
        setTitle(ahead > 0 ? "Get Latest · \(ahead)" : "Get Latest", for: .getLatest)

        let hasSomethingToUpload: Bool = {
            guard let snapshot else { return false }
            return uncommitted > 0 || snapshot.uploadState == .notUploaded || snapshot.uploadState == .changedSinceUpload
        }()
        buttons[.upload]?.isEnabled = onBranch && hasSomethingToUpload && (snapshot?.hasRemote ?? false)

        buttons[.newBranch]?.isEnabled = snapshot != nil
        branchPopup.isEnabled = snapshot != nil

        buttons[.deleteBranch]?.isEnabled = onBranch
        items[.deleteBranch]?.isHidden = !onBranch
    }

    private func updateBanner(_ snapshot: RepoSnapshot?) {
        if let error = repo.lastError {
            banner.show("Couldn't read this repository. \(error.localizedDescription)",
                        style: .error, buttonTitle: "Try Again") { [weak self] in self?.repo.refresh() }
            return
        }
        guard let snapshot else {
            banner.hide()
            return
        }
        if snapshot.currentBranch == nil {
            banner.show("You're not on any branch right now. FrickinGit will be able to fix this for you soon.",
                        style: .warning)
        } else if snapshot.isOnMain && snapshot.uncommittedCount > 0 {
            banner.show("You're on main. Changes made here need a branch before they can be saved.",
                        style: .info, buttonTitle: "Make a Branch") { [weak self] in self?.newBranch(nil) }
        } else if !snapshot.hasRemote {
            banner.show("This repository isn't connected to a server, so there's nothing to get or upload.",
                        style: .warning)
        } else {
            banner.hide()
        }
    }

    private func updateFooter() {
        guard let snapshot = repo.snapshot else {
            footer.set(primary: repo.lastError == nil ? "Loading…" : "")
            return
        }

        if let file = selectedFile, let fresh = snapshot.files.first(where: { $0.path == file.path }) {
            var details: [String] = []
            if let date = fresh.modified { details.append("Modified \(Formatting.fileDate.string(from: date))") }
            if let size = fresh.size { details.append(Formatting.byteCount.string(fromByteCount: size)) }
            footer.set(primary: "\(fresh.path): \(Formatting.describe(fresh))",
                       secondary: details.joined(separator: " · "))
            return
        }

        var primary: [String] = []
        if let branch = snapshot.currentBranch {
            primary.append(snapshot.isOnMain ? "On main" : "Branch \(branch)")
        }
        if snapshot.files.isEmpty {
            primary.append("No changes")
        } else {
            var files = Formatting.plural(snapshot.files.count, "file") + " changed"
            if snapshot.uncommittedCount > 0 { files += " (\(snapshot.uncommittedCount) uncommitted)" }
            primary.append(files)
        }

        var secondary: [String] = []
        if !snapshot.isOnMain, let upload = Formatting.uploadStateDescription(snapshot.uploadState) {
            secondary.append(upload)
        }
        if snapshot.mainAheadCount > 0 {
            secondary.append("Main has \(Formatting.plural(snapshot.mainAheadCount, "new change"))")
        }
        if let fetched = snapshot.lastFetch {
            secondary.append("Last checked \(Formatting.ago(fetched))")
        }
        footer.set(primary: primary.joined(separator: " · "), secondary: secondary.joined(separator: " · "))
    }

    private func rebuildBranchMenu(_ snapshot: RepoSnapshot) {
        let menu = NSMenu()
        var selected: NSMenuItem?

        if snapshot.currentBranch == nil {
            let item = menu.addItem(withTitle: "(not on a branch)", action: nil, keyEquivalent: "")
            selected = item
            menu.addItem(.separator())
        }

        if !snapshot.branches.isEmpty {
            let header = menu.addItem(withTitle: "Your Branches", action: nil, keyEquivalent: "")
            header.isEnabled = false
            for branch in snapshot.branches {
                let item = menu.addItem(withTitle: branch.name, action: #selector(branchChosen(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = branch.name
                item.image = NSImage(systemSymbolName: "arrow.triangle.branch", accessibilityDescription: nil)
                if branch.name == snapshot.currentBranch { selected = item }
            }
            menu.addItem(.separator())
        }

        let main = menu.addItem(withTitle: snapshot.mainBranch, action: #selector(branchChosen(_:)), keyEquivalent: "")
        main.target = self
        main.representedObject = snapshot.mainBranch
        main.image = NSImage(systemSymbolName: "house", accessibilityDescription: nil)
        main.toolTip = "The shared version everyone's work goes into."
        if snapshot.isOnMain { selected = main }

        branchPopup.menu = menu
        if let selected { branchPopup.select(selected) }
    }

    // MARK: - Actions (placeholders until the git operations exist)

    @objc private func branchChosen(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String, name != repo.snapshot?.currentBranch else { return }
        if let snapshot = repo.snapshot { rebuildBranchMenu(snapshot) } // put the selection back
        notYet("Switching branches", "This will switch to “\(name)”, asking first what to do with any uncommitted changes.")
    }

    @objc func newBranch(_ sender: Any?) {
        notYet("New Branch", "This will ask for a short description of your work and make a fresh branch from the latest main.")
    }

    @objc func commit(_ sender: Any?) {
        if repo.snapshot?.isOnMain == true {
            notYet("Make a Branch for These Changes", "Changes can't be saved to main. This will make a new branch and bring your changes along.")
        } else {
            notYet("Save to Branch", "This will show your uncommitted files with checkboxes and a message box, then save them into this branch.")
        }
    }

    @objc func getLatest(_ sender: Any?) {
        notYet("Get Latest", "This will bring in everyone else's changes from main and update your branches, walking you through any conflicts.")
    }

    @objc func upload(_ sender: Any?) {
        notYet("Upload", "This will get latest, check the repo's rules, then send your branch to the server and offer to open a pull request.")
    }

    @objc func deleteBranch(_ sender: Any?) {
        notYet("Delete Branch", "This will delete this branch after confirming, keeping a backup for 30 days. If it was uploaded, you can also delete it on the server.")
    }

    @objc func refresh(_ sender: Any?) {
        repo.refresh()
    }

    private func notYet(_ title: String, _ detail: String) {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "\(title) isn't hooked up yet"
        alert.informativeText = detail
        alert.beginSheetModal(for: window)
    }

    // MARK: - Toolbar

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.branch, .newBranch, .status, .flexibleSpace, .actions, .deleteBranch]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item: NSToolbarItem
        switch identifier {
        case .branch:
            item = NSToolbarItem(itemIdentifier: identifier)
            item.label = "Branch"
            item.toolTip = "Switch between your branches."
            branchPopup.font = Theme.rounded(13, .medium)
            branchPopup.controlSize = .large
            branchPopup.translatesAutoresizingMaskIntoConstraints = false
            branchPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 200).isActive = true
            branchPopup.widthAnchor.constraint(lessThanOrEqualToConstant: 320).isActive = true
            item.view = branchPopup
        case .status:
            item = NSToolbarItem(itemIdentifier: identifier)
            item.label = "Status"
            item.view = statusPill
        case .newBranch:
            item = button(identifier, "New Branch", "plus", #selector(newBranch(_:)),
                          "Start a new piece of work on its own branch.")
        case .actions:
            // The three main actions share one item so they can be spaced as a group.
            let pills = [
                button(.commit, "Save to Branch", "checkmark", #selector(commit(_:)),
                       "Save your changes into this branch.", tint: .systemOrange),
                button(.getLatest, "Get Latest", "arrow.down", #selector(getLatest(_:)),
                       "Bring in everyone else's changes.", tint: .systemTeal),
                button(.upload, "Upload", "arrow.up", #selector(upload(_:)),
                       "Send this branch to the server for review.", tint: .systemBlue),
            ].compactMap(\.view)
            let group = NSStackView(views: pills)
            group.spacing = 8
            item = NSToolbarItem(itemIdentifier: identifier)
            item.label = "Actions"
            item.view = group
        case .deleteBranch:
            item = button(identifier, nil, "trash", #selector(deleteBranch(_:)), "Delete this branch.")
            item.label = "Delete Branch"
        default:
            return nil
        }
        items[identifier] = item
        return item
    }

    /// A toolbar item holding a real button: plain, or a filled pill when `tint` is given.
    private func button(_ id: NSToolbarItem.Identifier, _ title: String?, _ symbol: String,
                        _ action: Selector, _ toolTip: String, tint: NSColor? = nil) -> NSToolbarItem {
        let button: NSButton
        if let tint, let title {
            button = PillButton(title: title, symbol: symbol, fill: tint, target: self, action: action)
        } else {
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
                .withSymbolConfiguration(.init(pointSize: 13, weight: .bold))
            button = NSButton(title: title ?? "", image: image ?? NSImage(), target: self, action: action)
            button.imagePosition = title == nil ? .imageOnly : .imageLeading
            button.imageHugsTitle = true
            button.bezelStyle = .push
            button.controlSize = .large
            button.font = Theme.rounded(13, .medium)
        }
        button.toolTip = toolTip
        buttons[id] = button

        let item = NSToolbarItem(itemIdentifier: id)
        item.label = title ?? ""
        item.paletteLabel = title ?? ""
        item.toolTip = toolTip
        item.view = button
        return item
    }

    private func setTitle(_ title: String, for id: NSToolbarItem.Identifier) {
        if let pill = buttons[id] as? PillButton {
            pill.text = title
        } else {
            buttons[id]?.title = title
        }
    }
}

private extension NSToolbarItem.Identifier {
    static let branch = Self("branch")
    static let status = Self("status")
    static let actions = Self("actions")
    static let newBranch = Self("newBranch")
    static let commit = Self("commit")
    static let getLatest = Self("getLatest")
    static let upload = Self("upload")
    static let deleteBranch = Self("deleteBranch")
}
