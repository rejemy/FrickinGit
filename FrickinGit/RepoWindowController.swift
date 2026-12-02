import AppKit

/// One window per repository: header (controls), middle (changed files), footer (status).
final class RepoWindowController: NSWindowController, NSWindowDelegate {
    let repoURL: URL
    var onClose: ((RepoWindowController) -> Void)?

    init(repoURL: URL) {
        self.repoURL = repoURL
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = repoURL.lastPathComponent
        window.representedURL = repoURL
        window.minSize = NSSize(width: 600, height: 400)
        window.setFrameAutosaveName("RepoWindow:\(repoURL.path)")
        if !window.setFrameUsingName(window.frameAutosaveName) {
            window.center()
        }
        super.init(window: window)
        window.delegate = self
        window.contentView = makeContentView()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func windowWillClose(_ notification: Notification) {
        onClose?(self)
    }

    // Placeholder layout; each section gets its own view controller later.
    private func makeContentView() -> NSView {
        let header = placeholder("Header: branch menu · New Branch · Get Latest · Upload Changes")
        let files = placeholder("Changed files on this branch")
        let footer = placeholder("Status")

        let stack = NSStackView(views: [header, files, footer])
        stack.orientation = .vertical
        stack.spacing = 0
        stack.distribution = .fill
        header.heightAnchor.constraint(equalToConstant: 52).isActive = true
        footer.heightAnchor.constraint(equalToConstant: 28).isActive = true
        files.setContentHuggingPriority(.defaultLow, for: .vertical)
        return stack
    }

    private func placeholder(_ text: String) -> NSView {
        let label = NSTextField(labelWithString: text)
        label.textColor = .secondaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        let box = NSView()
        box.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: box.centerYAnchor),
        ])
        return box
    }
}
