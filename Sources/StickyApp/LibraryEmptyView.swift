import AppKit

/// What the Library says when it has nothing to show.
@MainActor
final class LibraryEmptyView: NSStackView {
    private let icon = NSImageView()
    let title = NSTextField(labelWithString: "")
    let detail = NSTextField(wrappingLabelWithString: "")
    /// Without a target: the app delegate is the end of the responder chain.
    private let importButton = NSButton(title: L("Import…"), target: nil, action: #selector(AppActions.importNotes))

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        spacing = 6
        icon.symbolConfiguration = .init(pointSize: 34, weight: .light)
        icon.contentTintColor = .tertiaryLabelColor
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        detail.textColor = .secondaryLabelColor
        detail.alignment = .center
        detail.isSelectable = false
        for view in [icon, title, detail, importButton] { addArrangedSubview(view) }
        setCustomSpacing(12, after: icon)
        setCustomSpacing(14, after: detail)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func show(_ symbol: String, _ title: String, _ detail: String, offersImport: Bool = false) {
        importButton.isHidden = !offersImport
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        self.title.stringValue = title
        self.detail.stringValue = detail
    }
}
