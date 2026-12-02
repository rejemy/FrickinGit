import AppKit

/// Status bar at the bottom of the repo window: details on the selection, or a branch summary.
final class FooterView: NSView {
    private let primaryLabel = NSTextField(labelWithString: "")
    private let secondaryLabel = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)

        for label in [primaryLabel, secondaryLabel] {
            label.font = Theme.rounded(NSFont.smallSystemFontSize, .medium)
            label.lineBreakMode = .byTruncatingMiddle
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
        }
        primaryLabel.textColor = .labelColor
        secondaryLabel.textColor = .secondaryLabelColor
        secondaryLabel.alignment = .right
        primaryLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        secondaryLabel.setContentCompressionResistancePriority(.defaultLow - 1, for: .horizontal)

        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(separator)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 28),
            separator.topAnchor.constraint(equalTo: topAnchor),
            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            primaryLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            primaryLabel.centerYAnchor.constraint(equalTo: centerYAnchor, constant: 0.5),
            secondaryLabel.leadingAnchor.constraint(greaterThanOrEqualTo: primaryLabel.trailingAnchor, constant: 16),
            secondaryLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            secondaryLabel.centerYAnchor.constraint(equalTo: primaryLabel.centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func set(primary: String, secondary: String = "") {
        primaryLabel.stringValue = primary
        secondaryLabel.stringValue = secondary
    }
}
