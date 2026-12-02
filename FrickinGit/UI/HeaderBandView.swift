import AppKit

/// Paints the window's title bar and toolbar area in a color that reflects the repo's mood.
/// Sits behind the (transparent) title bar; the window uses a full-size content view.
final class HeaderBandView: NSView {
    var mood: RepoMood = .caughtUp {
        didSet { if mood != oldValue { applyColors(animated: true) } }
    }

    private let gradient = CAGradientLayer()
    private let hairline = CALayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.addSublayer(gradient)
        layer?.addSublayer(hairline)
        applyColors(animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = bounds
        hairline.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 1)
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors(animated: false)
    }

    // Let clicks and window dragging pass through to the title bar.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func applyColors(animated: Bool) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(animated ? 0.4 : 0)
        CATransaction.setDisableActions(!animated)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let colors = Theme.bandColors(for: mood)
            // Layer coordinates start at the bottom, so list bottom color first.
            gradient.colors = [colors.bottom.cgColor, colors.top.cgColor]
            hairline.backgroundColor = mood.color.withAlphaComponent(0.35).cgColor
        }
        CATransaction.commit()
    }
}

/// A capsule in the toolbar that names the mood: "3 uncommitted", "All caught up"…
final class StatusPillView: NSView {
    private let icon = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var mood: RepoMood = .caughtUp

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        label.font = Theme.rounded(13, .semibold)
        icon.symbolConfiguration = .init(pointSize: 13, weight: .semibold)

        let stack = NSStackView(views: [icon, label])
        stack.spacing = 5
        stack.edgeInsets = NSEdgeInsets(top: 5, left: 10, bottom: 5, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        set(mood: .caughtUp)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func set(mood: RepoMood) {
        self.mood = mood
        label.stringValue = mood.title
        icon.image = NSImage(systemSymbolName: mood.symbol, accessibilityDescription: nil)
        icon.contentTintColor = mood.color
        needsDisplay = true
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.cornerRadius = bounds.height / 2
        layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.7).cgColor
        layer?.borderWidth = 1
        layer?.borderColor = mood.color.withAlphaComponent(0.5).cgColor
    }

    override func layout() {
        super.layout()
        needsDisplay = true
    }
}
