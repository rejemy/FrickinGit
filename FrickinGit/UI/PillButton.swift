import AppKit

/// A filled, capsule-shaped button drawn by us, so it looks the same on every macOS version
/// (system toolbar buttons ignore tint colors on newer releases).
final class PillButton: NSButton {
    var fillColor: NSColor = .controlAccentColor {
        didSet { needsDisplay = true }
    }

    /// The button's label. (Use this rather than `title`, which would lose the white styling.)
    var text: String = "" {
        didSet { refreshTitle() }
    }

    private var isPressed = false

    convenience init(title: String, symbol: String, fill: NSColor, target: AnyObject?, action: Selector) {
        self.init(frame: .zero)
        self.text = title
        self.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .bold))
        self.fillColor = fill
        self.target = target
        self.action = action
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        wantsLayer = true
        imagePosition = .imageLeading
        imageHugsTitle = true
        font = Theme.rounded(13, .bold)
        contentTintColor = .white
        setButtonType(.momentaryPushIn)
        // Labels stay on one line and the pill never squeezes them; the toolbar makes room instead.
        cell?.lineBreakMode = .byClipping
        cell?.usesSingleLineMode = true
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isEnabled: Bool {
        didSet { needsDisplay = true; refreshTitle() }
    }

    override var intrinsicContentSize: NSSize {
        let base = super.intrinsicContentSize
        return NSSize(width: base.width + 30, height: 30)
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        guard let layer else { return }
        layer.cornerRadius = bounds.height / 2
        effectiveAppearance.performAsCurrentDrawingAppearance {
            var color = fillColor.usingColorSpace(.sRGB) ?? fillColor
            if isPressed { color = color.blended(withFraction: 0.2, of: .black) ?? color }
            // Disabled pills go neutral grey so the eye lands on what you can actually do.
            layer.backgroundColor = (isEnabled ? color : NSColor.quaternaryLabelColor).cgColor
            layer.shadowColor = color.cgColor
        }
        layer.shadowOpacity = isEnabled ? 0.35 : 0
        layer.shadowRadius = 3
        layer.shadowOffset = CGSize(width: 0, height: -1)
        layer.masksToBounds = false
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        isPressed = true
        needsDisplay = true
        super.mouseDown(with: event) // tracks until mouse up, then sends the action
        isPressed = false
        needsDisplay = true
    }

    private func refreshTitle() {
        let color: NSColor = isEnabled ? .white : .tertiaryLabelColor
        contentTintColor = color
        let attributed = NSAttributedString(string: text, attributes: [
            .foregroundColor: color,
            .font: font ?? Theme.rounded(13, .bold),
        ])
        if attributedTitle != attributed { attributedTitle = attributed }
    }
}
