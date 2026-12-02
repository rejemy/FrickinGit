import AppKit

/// A thin bar under the toolbar for situations that need the user's attention.
final class BannerView: NSView {
    enum Style {
        case info, warning, error

        var color: NSColor {
            switch self {
            case .info: .systemBlue
            case .warning: .systemOrange
            case .error: .systemRed
            }
        }

        var symbol: String {
            switch self {
            case .info: "info.circle.fill"
            case .warning: "exclamationmark.triangle.fill"
            case .error: "xmark.octagon.fill"
            }
        }
    }

    private let iconView = NSImageView()
    private let label = NSTextField(wrappingLabelWithString: "")
    private let button = NSButton(title: "", target: nil, action: nil)
    private var buttonHandler: (() -> Void)?
    private var style = Style.info

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        label.font = .systemFont(ofSize: NSFont.systemFontSize)
        label.maximumNumberOfLines = 2
        button.bezelStyle = .push
        button.controlSize = .small
        button.target = self
        button.action = #selector(buttonClicked)

        let stack = NSStackView(views: [iconView, label, button])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        addSubview(stack)

        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(separator)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: separator.topAnchor),
            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func show(_ message: String, style: Style, buttonTitle: String? = nil, action: (() -> Void)? = nil) {
        self.style = style
        label.stringValue = message
        iconView.image = NSImage(systemSymbolName: style.symbol, accessibilityDescription: nil)
        iconView.contentTintColor = style.color
        button.title = buttonTitle ?? ""
        button.isHidden = buttonTitle == nil
        buttonHandler = action
        isHidden = false
        needsDisplay = true
    }

    func hide() {
        isHidden = true
    }

    override func updateLayer() {
        layer?.backgroundColor = style.color.withAlphaComponent(0.12).cgColor
    }

    override var wantsUpdateLayer: Bool { true }

    @objc private func buttonClicked() {
        buttonHandler?()
    }
}
