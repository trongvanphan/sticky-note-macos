import AppKit

/// "Today", and which day that is.
@MainActor
final class LibraryHeading: NSView, NSCollectionViewElement {
    static let kind = "heading"
    static let identifier = NSUserInterfaceItemIdentifier("heading")
    let label = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor), label.trailingAnchor.constraint(equalTo: trailingAnchor),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
        ])
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func show(_ title: String, _ day: String) {
        let text = NSMutableAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.labelColor])
        text.append(NSAttributedString(string: day.isEmpty ? "" : "  " + day, attributes: [
            .font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor]))
        label.attributedStringValue = text
    }
}
