import AppKit
import Quartz
import UniformTypeIdentifiers

/// A row in the file list: either a folder (tree mode) or a changed file.
final class FileNode {
    let name: String
    let path: String
    let file: ChangedFile?
    var children: [FileNode] = []

    init(name: String, path: String, file: ChangedFile?) {
        self.name = name
        self.path = path
        self.file = file
    }

    var isFolder: Bool { file == nil }

    var fileCount: Int {
        isFolder ? children.reduce(0) { $0 + $1.fileCount } : 1
    }
}

/// The middle of the repo window: every file this branch has touched, as a tree or a flat list.
final class FileListViewController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate, NSMenuDelegate {
    enum Mode: Int {
        case tree = 0, flat = 1
    }

    let repoURL: URL
    var onSelectionChange: ((ChangedFile?) -> Void)?
    var onNotYet: ((String, String) -> Void)?

    private var mode: Mode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "FileListMode") }
    }
    private var files: [ChangedFile] = []
    private var roots: [FileNode] = []
    private var collapsedFolders = Set<String>()
    private var isReloading = false

    private let outlineView = FileOutlineView()
    private let modeControl = NSSegmentedControl()
    private let summaryLabel = NSTextField(labelWithString: "")
    private let emptyLabel = NSTextField(wrappingLabelWithString: "")

    init(repoURL: URL) {
        self.repoURL = repoURL
        self.mode = Mode(rawValue: UserDefaults.standard.integer(forKey: "FileListMode")) ?? .tree
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // MARK: - View

    override func loadView() {
        let container = NSView()

        // Top bar: view-mode toggle and a summary.
        modeControl.segmentCount = 2
        modeControl.setImage(NSImage(systemSymbolName: "list.bullet.indent", accessibilityDescription: "Folders"), forSegment: 0)
        modeControl.setImage(NSImage(systemSymbolName: "list.bullet", accessibilityDescription: "List"), forSegment: 1)
        modeControl.setToolTip("Show files in their folders", forSegment: 0)
        modeControl.setToolTip("Show all files in one list", forSegment: 1)
        modeControl.trackingMode = .selectOne
        modeControl.segmentStyle = .automatic
        modeControl.controlSize = .small
        modeControl.selectedSegment = mode.rawValue
        modeControl.target = self
        modeControl.action = #selector(modeChanged(_:))

        summaryLabel.font = Theme.rounded(NSFont.smallSystemFontSize, .medium)
        summaryLabel.textColor = .secondaryLabelColor

        let legend = NSStackView(views: [
            legendItem("Uncommitted", .systemOrange),
            legendItem("Committed", .systemBlue),
        ])
        legend.spacing = 12

        let topBar = NSStackView(views: [modeControl, summaryLabel, NSView(), legend])
        topBar.orientation = .horizontal
        topBar.alignment = .centerY
        topBar.spacing = 10
        topBar.edgeInsets = NSEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        topBar.translatesAutoresizingMaskIntoConstraints = false

        let topSeparator = NSBox()
        topSeparator.boxType = .separator
        topSeparator.translatesAutoresizingMaskIntoConstraints = false

        // Outline view.
        configureOutlineView()
        let scrollView = NSScrollView()
        scrollView.documentView = outlineView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        emptyLabel.alignment = .center
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.font = Theme.rounded(16, .medium)
        emptyLabel.stringValue = "No changes on this branch yet.\nEdit files in the project folder and they'll show up here."
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyLabel.isHidden = true

        container.addSubview(topBar)
        container.addSubview(topSeparator)
        container.addSubview(scrollView)
        container.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: container.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            topSeparator.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            topSeparator.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            topSeparator.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topSeparator.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            emptyLabel.widthAnchor.constraint(lessThanOrEqualTo: scrollView.widthAnchor, constant: -40),
        ])
        view = container
    }

    private func legendItem(_ title: String, _ color: NSColor) -> NSView {
        let dot = NSImageView(image: Self.dotImage)
        dot.contentTintColor = color
        let label = NSTextField(labelWithString: title)
        label.font = Theme.rounded(NSFont.smallSystemFontSize, .medium)
        label.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [dot, label])
        stack.spacing = 4
        return stack
    }

    private func configureOutlineView() {
        let columns: [(NSUserInterfaceItemIdentifier, String, CGFloat, CGFloat)] = [
            (.nameColumn, "Name", 320, 160),
            (.stateColumn, "Status", 120, 90),
            (.changeColumn, "Change", 90, 70),
            (.modifiedColumn, "Date Modified", 170, 100),
            (.sizeColumn, "Size", 80, 60),
        ]
        for (id, title, width, minWidth) in columns {
            let column = NSTableColumn(identifier: id)
            column.title = title
            column.width = width
            column.minWidth = minWidth
            if id == .sizeColumn { column.headerCell.alignment = .right }
            outlineView.addTableColumn(column)
        }
        outlineView.outlineTableColumn = outlineView.tableColumns.first
        outlineView.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        outlineView.style = .fullWidth
        outlineView.usesAlternatingRowBackgroundColors = true
        outlineView.allowsMultipleSelection = true
        outlineView.autosaveName = "FileList"
        outlineView.autosaveTableColumns = true
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.target = self
        outlineView.doubleAction = #selector(doubleClicked(_:))
        outlineView.onSpace = { [weak self] in self?.toggleQuickLook() }

        let menu = NSMenu()
        menu.delegate = self
        outlineView.menu = menu
    }

    // MARK: - Data

    func update(files newFiles: [ChangedFile]) {
        guard newFiles != files || roots.isEmpty else { return }
        files = newFiles
        rebuild()
    }

    private func rebuild() {
        let selectedPaths = Set(selectedNodes().map(\.path))
        roots = mode == .tree ? Self.buildTree(files) : files.map { FileNode(name: $0.name, path: $0.path, file: $0) }

        isReloading = true
        outlineView.reloadData()
        if mode == .tree { expandFolders(roots) }
        isReloading = false

        let rows = IndexSet((0..<outlineView.numberOfRows).filter { row in
            (outlineView.item(atRow: row) as? FileNode).map { selectedPaths.contains($0.path) } ?? false
        })
        outlineView.selectRowIndexes(rows, byExtendingSelection: false)

        emptyLabel.isHidden = !files.isEmpty
        let uncommitted = files.filter { $0.state == .uncommitted }.count
        summaryLabel.stringValue = files.isEmpty ? "" :
            Formatting.plural(files.count, "changed file") + (uncommitted > 0 ? ", \(uncommitted) uncommitted" : "")
        notifySelection()
    }

    private func expandFolders(_ nodes: [FileNode]) {
        for node in nodes where node.isFolder {
            if !collapsedFolders.contains(node.path) {
                outlineView.expandItem(node)
            }
            expandFolders(node.children)
        }
    }

    private static func buildTree(_ files: [ChangedFile]) -> [FileNode] {
        let root = FileNode(name: "", path: "", file: nil)
        var folders: [String: FileNode] = ["": root]

        func folder(for path: String) -> FileNode {
            if let existing = folders[path] { return existing }
            let parent = folder(for: (path as NSString).deletingLastPathComponent)
            let node = FileNode(name: (path as NSString).lastPathComponent, path: path, file: nil)
            parent.children.append(node)
            folders[path] = node
            return node
        }

        for file in files {
            folder(for: file.directory).children.append(FileNode(name: file.name, path: file.path, file: file))
        }

        func sort(_ node: FileNode) {
            node.children.sort { a, b in
                if a.isFolder != b.isFolder { return a.isFolder }
                return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
            node.children.forEach(sort)
        }
        sort(root)
        return root.children
    }

    private func selectedNodes() -> [FileNode] {
        outlineView.selectedRowIndexes.compactMap { outlineView.item(atRow: $0) as? FileNode }
    }

    /// Files the context menu should act on: the clicked row (plus the selection if it's part of it).
    private func targetFiles() -> [ChangedFile] {
        let clicked = outlineView.clickedRow
        let rows: IndexSet = if clicked >= 0 && !outlineView.selectedRowIndexes.contains(clicked) {
            IndexSet(integer: clicked)
        } else {
            outlineView.selectedRowIndexes
        }
        var result: [ChangedFile] = []
        func collect(_ node: FileNode) {
            if let file = node.file { result.append(file) } else { node.children.forEach(collect) }
        }
        rows.compactMap { outlineView.item(atRow: $0) as? FileNode }.forEach(collect)
        return result
    }

    private func url(for file: ChangedFile) -> URL {
        repoURL.appendingPathComponent(file.path)
    }

    private func notifySelection() {
        let selected = selectedNodes()
        onSelectionChange?(selected.count == 1 ? selected[0].file : nil)
        if let panel = QLPreviewPanel.shared(), QLPreviewPanel.sharedPreviewPanelExists(), panel.isVisible {
            panel.reloadData()
        }
    }

    // MARK: - Actions

    @objc private func modeChanged(_ sender: NSSegmentedControl) {
        mode = Mode(rawValue: sender.selectedSegment) ?? .tree
        rebuild()
    }

    @objc private func doubleClicked(_ sender: Any?) {
        let row = outlineView.clickedRow
        guard row >= 0, let node = outlineView.item(atRow: row) as? FileNode else { return }
        if node.isFolder {
            outlineView.isItemExpanded(node) ? outlineView.collapseItem(node) : outlineView.expandItem(node)
        } else if let file = node.file {
            openFiles([file])
        }
    }

    private func openFiles(_ files: [ChangedFile]) {
        for file in files where FileManager.default.fileExists(atPath: url(for: file).path) {
            NSWorkspace.shared.open(url(for: file))
        }
    }

    @objc private func openClicked(_ sender: Any?) { openFiles(targetFiles()) }

    @objc private func revealClicked(_ sender: Any?) {
        let urls = targetFiles().map { url(for: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
        NSWorkspace.shared.activateFileViewerSelecting(urls.isEmpty ? [repoURL] : urls)
    }

    @objc private func quickLookClicked(_ sender: Any?) { toggleQuickLook() }

    @objc private func discardClicked(_ sender: Any?) {
        onNotYet?("Discard Changes", "This will put the selected files back the way they are in your branch. Your version is backed up first, and new files go to the Trash.")
    }

    @objc private func removeFromBranchClicked(_ sender: Any?) {
        onNotYet?("Remove from Branch", "This will put the selected files back to main's version, so they're no longer part of this branch.")
    }

    @objc private func ignoreClicked(_ sender: Any?) {
        onNotYet?("Ignore", "This will hide the selected files from FrickinGit so they never get saved to a branch.")
    }

    // MARK: - Context menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let targets = targetFiles()
        guard !targets.isEmpty else { return }
        let hasUncommitted = targets.contains { $0.state == .uncommitted }
        let hasCommitted = targets.contains { $0.state == .committed || $0.alsoCommitted }

        func add(_ title: String, _ action: Selector, enabled: Bool = true) {
            let item = menu.addItem(withTitle: title, action: enabled ? action : nil, keyEquivalent: "")
            item.target = self
        }
        add("Open", #selector(openClicked(_:)))
        add("Reveal in Finder", #selector(revealClicked(_:)))
        add("Quick Look", #selector(quickLookClicked(_:)))
        menu.addItem(.separator())
        add("Discard Changes…", #selector(discardClicked(_:)), enabled: hasUncommitted)
        add("Remove from Branch…", #selector(removeFromBranchClicked(_:)), enabled: hasCommitted)
        add("Ignore", #selector(ignoreClicked(_:)), enabled: hasUncommitted)
    }

    // MARK: - Quick Look

    private func toggleQuickLook() {
        guard let panel = QLPreviewPanel.shared() else { return }
        if QLPreviewPanel.sharedPreviewPanelExists() && panel.isVisible {
            panel.orderOut(nil)
        } else {
            panel.makeKeyAndOrderFront(nil)
        }
    }

    fileprivate var previewURLs: [URL] {
        targetFiles().map { url(for: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = self
        panel.delegate = self
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = nil
        panel.delegate = nil
    }

    // MARK: - NSOutlineViewDataSource

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        (item as? FileNode)?.children.count ?? roots.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        (item as? FileNode)?.children[index] ?? roots[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? FileNode)?.isFolder ?? false
    }

    // MARK: - NSOutlineViewDelegate

    func outlineViewSelectionDidChange(_ notification: Notification) {
        notifySelection()
    }

    func outlineViewItemDidCollapse(_ notification: Notification) {
        guard !isReloading, let node = notification.userInfo?["NSObject"] as? FileNode else { return }
        collapsedFolders.insert(node.path)
    }

    func outlineViewItemDidExpand(_ notification: Notification) {
        guard !isReloading, let node = notification.userInfo?["NSObject"] as? FileNode else { return }
        collapsedFolders.remove(node.path)
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? FileNode, let column = tableColumn else { return nil }
        let cell = cellView(for: column.identifier, in: outlineView)
        let text = cell.textField!
        text.textColor = .labelColor
        text.font = Theme.rounded(13)
        text.alignment = column.identifier == .sizeColumn ? .right : .left
        cell.imageView?.image = nil
        cell.imageView?.contentTintColor = nil

        guard let file = node.file else {
            // Folder row.
            if column.identifier == .nameColumn {
                cell.imageView?.image = NSImage(named: NSImage.folderName)
                text.attributedStringValue = nameWithDetail(node.name, detail: "\(node.fileCount)")
            } else {
                text.stringValue = ""
            }
            return cell
        }

        switch column.identifier {
        case .nameColumn:
            cell.imageView?.image = icon(for: file)
            let detail = mode == .flat && !file.directory.isEmpty ? file.directory : nil
            text.attributedStringValue = nameWithDetail(file.name, detail: detail, struckThrough: file.kind == .deleted)
        case .stateColumn:
            cell.imageView?.image = Self.dotImage
            cell.imageView?.contentTintColor = Formatting.stateColor(file)
            text.stringValue = Formatting.stateName(file)
        case .changeColumn:
            text.stringValue = file.kind.displayName
            text.textColor = file.kind == .conflicted ? .systemRed : .secondaryLabelColor
        case .modifiedColumn:
            text.stringValue = file.modified.map { Formatting.fileDate.string(from: $0) } ?? "—"
            text.textColor = .secondaryLabelColor
        case .sizeColumn:
            text.stringValue = file.size.map { Formatting.byteCount.string(fromByteCount: $0) } ?? "—"
            text.textColor = .secondaryLabelColor
        default:
            text.stringValue = ""
        }
        return cell
    }

    private func nameWithDetail(_ name: String, detail: String?, struckThrough: Bool = false) -> NSAttributedString {
        let result = NSMutableAttributedString(string: name, attributes: [
            .font: Theme.rounded(13),
            .foregroundColor: struckThrough ? NSColor.secondaryLabelColor : NSColor.labelColor,
            .strikethroughStyle: struckThrough ? NSUnderlineStyle.single.rawValue : 0,
        ])
        if let detail {
            result.append(NSAttributedString(string: "   " + detail, attributes: [
                .font: Theme.rounded(12),
                .foregroundColor: NSColor.tertiaryLabelColor,
            ]))
        }
        return result
    }

    private func icon(for file: ChangedFile) -> NSImage {
        let path = url(for: file).path
        if FileManager.default.fileExists(atPath: path) {
            return NSWorkspace.shared.icon(forFile: path)
        }
        let type = UTType(filenameExtension: (file.name as NSString).pathExtension) ?? .data
        return NSWorkspace.shared.icon(for: type)
    }

    private func cellView(for identifier: NSUserInterfaceItemIdentifier, in outlineView: NSOutlineView) -> NSTableCellView {
        if let reused = outlineView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView {
            return reused
        }
        let cell = NSTableCellView()
        cell.identifier = identifier

        let text = NSTextField(labelWithString: "")
        text.lineBreakMode = .byTruncatingMiddle
        text.translatesAutoresizingMaskIntoConstraints = false
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        cell.addSubview(text)
        cell.textField = text

        let usesImage = identifier == .nameColumn || identifier == .stateColumn
        if usesImage {
            let image = NSImageView()
            image.imageScaling = .scaleProportionallyUpOrDown
            image.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(image)
            cell.imageView = image
            let size: CGFloat = identifier == .nameColumn ? 16 : 10
            NSLayoutConstraint.activate([
                image.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                image.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                image.widthAnchor.constraint(equalToConstant: size),
                image.heightAnchor.constraint(equalToConstant: size),
                text.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: identifier == .nameColumn ? 6 : 5),
            ])
        } else {
            text.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2).isActive = true
        }
        NSLayoutConstraint.activate([
            text.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    fileprivate static let dotImage: NSImage = {
        let config = NSImage.SymbolConfiguration(pointSize: 8, weight: .regular)
        return NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)!.withSymbolConfiguration(config)!
    }()
}

extension FileListViewController: QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        previewURLs.count
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        previewURLs[index] as NSURL
    }

    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        // Let arrow keys move the selection while the panel is open.
        if event.type == .keyDown, [125, 126].contains(event.keyCode) {
            outlineView.keyDown(with: event)
            return true
        }
        return false
    }
}

/// Outline view that turns the space bar into Quick Look, like Finder.
final class FileOutlineView: NSOutlineView {
    var onSpace: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        if event.charactersIgnoringModifiers == " " {
            onSpace?()
        } else {
            super.keyDown(with: event)
        }
    }
}

private extension NSUserInterfaceItemIdentifier {
    static let nameColumn = Self("name")
    static let stateColumn = Self("state")
    static let changeColumn = Self("change")
    static let modifiedColumn = Self("modified")
    static let sizeColumn = Self("size")
}
