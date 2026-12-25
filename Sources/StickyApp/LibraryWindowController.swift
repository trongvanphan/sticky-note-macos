import AppKit
import StickyCore

/// The window that lists and searches all notes (F-15). While it is closed it holds no cards and follows no changes.
@MainActor
final class LibraryWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate, NSSearchFieldDelegate,
    NSCollectionViewDelegate, NSMenuItemValidation {
    enum Section: Int { case notes, deleted }

    private let notes: NotesController
    private var store: NoteStore { notes.store }
    private(set) var section = Section.notes
    private(set) var query = ""
    private var isActive = false

    /// Another one in tests, which must not take the user's clipboard.
    var pasteboard = NSPasteboard.general
    let grid = NoteGrid()
    let emptyView = LibraryEmptyView()
    private let sectionItem: NSToolbarItemGroup
    private let searchItem = NSSearchToolbarItem(itemIdentifier: .init("search"))
    private var dataSource: NSCollectionViewDiffableDataSource<Int, UUID>!
    private let thumbnails = NSCache<NSString, NSImage>()

    init(notes: NotesController) {
        self.notes = notes
        sectionItem = NSToolbarItemGroup(itemIdentifier: .init("section"), titles: [L("Notes"), L("Recently Deleted")],
                                         selectionMode: .selectOne, labels: nil, target: nil, action: nil)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: 560),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: true)
        window.title = L("Library")
        window.minSize = NSSize(width: 560, height: 320)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        makeToolbar()
        makeContent()
        store.observe(self) { [weak self] in self?.storeChanged($0) }
        NotificationCenter.default.addObserver(self, selector: #selector(preferencesChanged), name: Preferences.didChange,
                                               object: notes.preferences)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    // MARK: Opening and closing

    func show() {
        guard let window else { return }
        if !isActive {
            if !window.setFrameUsingName("Library") { window.center() }
            window.setFrameAutosaveName("Library")
            activate()
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        if window.firstResponder === window { window.makeFirstResponder(grid) }
    }

    /// Fills the window and follows the store from now on.
    func activate() {
        isActive = true
        refresh()
    }

    func windowWillClose(_ notification: Notification) {
        isActive = false
        dataSource.apply(NSDiffableDataSourceSnapshot(), animatingDifferences: false)
        thumbnails.removeAllObjects()
    }

    /// Dates such as "Today" may be old by now.
    func windowDidBecomeKey(_ notification: Notification) { configureVisibleCards() }

    func focusSearch() { searchItem.beginSearchInteraction() }

    func select(_ section: Section) {
        self.section = section
        sectionItem.selectedIndex = section.rawValue
        grid.deselectAll(nil)
        refresh()
    }

    func search(_ query: String) {
        self.query = query
        if searchItem.searchField.stringValue != query { searchItem.searchField.stringValue = query }
        refresh()
    }

    // MARK: Content

    var ids: [UUID] { dataSource.snapshot().itemIdentifiers }

    private func storeChanged(_ change: NoteStore.Change) {
        guard isActive else { return }
        switch change {
        case .created, .removed: refresh()
        case .state(let id), .body(let id):
            refresh()
            configureCard(id)
        }
    }

    @objc private func preferencesChanged() { if isActive { configureVisibleCards() } }

    /// Puts the cards in order. Touches the grid only when a note came, went or moved.
    private func refresh() {
        guard isActive else { return }
        let new = store.search(query, deleted: section == .deleted).map(\.id)
        if new != ids {
            var snapshot = NSDiffableDataSourceSnapshot<Int, UUID>()
            snapshot.appendSections([0])
            snapshot.appendItems(new)
            dataSource.apply(snapshot, animatingDifferences: false)
        }
        window?.subtitle = new.count == 1 ? L("1 note") : String(format: L("%d notes"), new.count)
        emptyView.isHidden = !new.isEmpty
        if new.isEmpty { describeEmptiness() }
    }

    private func describeEmptiness() {
        if !query.isEmpty {
            emptyView.show("magnifyingglass", L("No Results"), String(format: L("No note contains “%@”."), query))
        } else if section == .deleted {
            emptyView.show("trash", L("No Deleted Notes"), L("Notes you delete stay here for 30 days."))
        } else {
            let hint = notes.preferences.shortcut(for: .newNote).map {
                String(format: L("Press %@ in any app to write one."), $0.glyphs)
            }
            emptyView.show("note.text", L("No Notes"), hint ?? L("Choose New Note in the menu bar to write one."))
        }
    }

    private func configureCard(_ id: UUID) {
        guard let path = dataSource.indexPath(for: id), let item = grid.item(at: path) as? NoteCardItem else { return }
        configure(item, id)
    }

    private func configureVisibleCards() {
        for case let item as NoteCardItem in grid.visibleItems() {
            if let path = grid.indexPath(for: item), let id = dataSource.itemIdentifier(for: path) { configure(item, id) }
        }
    }

    private func configure(_ item: NoteCardItem, _ id: UUID) {
        guard let note = store[id] else { return }
        item.card.image = { [weak self] in self?.thumbnail($0) }
        item.card.content = NoteCardView.Content(
            title: store.title(of: id), body: store.body(of: id), paper: note.paper, design: notes.preferences.textDesign,
            footer: note.deleted.map { Self.timeLeft(deleted: $0) } ?? Self.date(note.modified),
            isOpen: note.isOpen && note.deleted == nil)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter
    }()

    static func date(_ date: Date) -> String { dateFormatter.string(from: date) }

    static func timeLeft(deleted: Date, now: Date = Date()) -> String {
        let days = max(0, Int((deleted.addingTimeInterval(30 * 86_400).timeIntervalSince(now) / 86_400).rounded(.up)))
        return days == 1 ? L("1 day left") : String(format: L("%d days left"), days)
    }

    /// Cards show images small, so a small copy is all that is kept.
    private func thumbnail(_ name: String) -> NSImage? {
        if let image = thumbnails.object(forKey: name as NSString) { return image }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 480]
        guard let source = CGImageSourceCreateWithURL(store.imageURL(name) as CFURL, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let image = NSImage(cgImage: small, size: NSSize(width: small.width, height: small.height))
        thumbnails.setObject(image, forKey: name as NSString)
        return image
    }

    // MARK: Actions

    var selectedIDs: [UUID] { grid.selectionIndexPaths.sorted().compactMap(dataSource.itemIdentifier) }

    /// Opens the selected notes. In Recently Deleted this restores them, as the menu there says.
    @objc func openSelection(_ sender: Any?) { selectedIDs.reversed().forEach(notes.show) }

    @objc func deleteSelection(_ sender: Any?) {
        if section == .deleted { return deleteSelectionNow(sender) }
        selectedIDs.forEach { store.delete($0) }
    }

    @objc func deleteSelectionNow(_ sender: Any?) {
        let ids = selectedIDs
        guard let window, !ids.isEmpty else { return }
        // The only question the app asks: nothing brings these back.
        let alert = NSAlert()
        alert.messageText = ids.count == 1 ? L("Delete this note now?") : String(format: L("Delete %d notes now?"), ids.count)
        alert.informativeText = L("You cannot get the text back.")
        alert.addButton(withTitle: L("Delete Now")).hasDestructiveAction = true
        alert.addButton(withTitle: L("Cancel"))
        alert.beginSheetModal(for: window) { [weak self] in
            if $0 == .alertFirstButtonReturn { self?.remove(ids) }
        }
    }

    func remove(_ ids: [UUID]) { ids.forEach { store.remove($0) } }

    @objc func copySelection(_ sender: Any?) {
        let text = selectedIDs.map { store.body(of: $0).string.replacingOccurrences(of: "\u{FFFC}", with: "") }
        guard !text.isEmpty else { return }
        pasteboard.clearContents()
        pasteboard.setString(text.joined(separator: "\n\n"), forType: .string)
    }

    /// The context menu of the selected cards.
    func makeCardMenu() -> NSMenu {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector) { menu.add(title, action, target: self) }
        if section == .notes {
            add(L("Open"), #selector(openSelection))
            add(L("Copy Text"), #selector(copySelection))
            menu.addItem(.separator())
            add(L("Delete"), #selector(deleteSelection))
        } else {
            add(L("Restore"), #selector(openSelection))
            add(L("Copy Text"), #selector(copySelection))
            menu.addItem(.separator())
            add(L("Delete Now"), #selector(deleteSelectionNow))
        }
        return menu
    }

    /// Edit > Find in this window means the search field.
    @objc override func performTextFinderAction(_ sender: Any?) { focusSearch() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action != #selector(performTextFinderAction) || item.tag == NSTextFinder.Action.showFindInterface.rawValue
    }

    @objc private func changeSection() { select(Section(rawValue: sectionItem.selectedIndex) ?? .notes) }
    @objc private func newNote() { notes.newNote() }

    // MARK: Search field

    func controlTextDidChange(_ notification: Notification) { search(searchItem.searchField.stringValue) }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard command == #selector(NSResponder.moveDown) || command == #selector(NSResponder.insertNewline), !ids.isEmpty
        else { return false }
        let first: Set = [IndexPath(item: 0, section: 0)]
        grid.selectItems(at: first, scrollPosition: .nearestHorizontalEdge)
        if command == #selector(NSResponder.insertNewline), section == .notes { openSelection(nil) }
        else { window?.makeFirstResponder(grid) }
        return true
    }

    // MARK: Parts of the window

    private func makeToolbar() {
        sectionItem.target = self
        sectionItem.action = #selector(changeSection)
        sectionItem.selectedIndex = 0
        sectionItem.label = L("Show")
        searchItem.searchField.delegate = self
        searchItem.searchField.placeholderString = L("Search")
        let toolbar = NSToolbar(identifier: "Library")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        toolbar.centeredItemIdentifiers = [sectionItem.itemIdentifier]
        window?.toolbar = toolbar
        window?.toolbarStyle = .unified
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, sectionItem.itemIdentifier, .flexibleSpace, .init("new"), searchItem.itemIdentifier]
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        if identifier == sectionItem.itemIdentifier { return sectionItem }
        if identifier == searchItem.itemIdentifier { return searchItem }
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.image = NSImage(systemSymbolName: "square.and.pencil", accessibilityDescription: L("New Note"))
        item.label = L("New Note")
        item.toolTip = L("New Note")
        item.isBordered = true
        item.target = self
        item.action = #selector(newNote)
        return item
    }

    private func makeContent() {
        grid.collectionViewLayout = NSCollectionViewCompositionalLayout { _, environment in Self.layout(environment) }
        grid.register(NoteCardItem.self, forItemWithIdentifier: NoteCardItem.identifier)
        grid.isSelectable = true
        grid.allowsMultipleSelection = true
        grid.allowsEmptySelection = true
        grid.backgroundColors = [.clear]
        grid.setAccessibilityLabel(L("Notes"))
        grid.onClick = { [weak self] in if self?.section == .notes { self?.openSelection(nil) } }
        grid.onReturn = { [weak self] in self?.openSelection(nil) }
        grid.onDelete = { [weak self] in self?.deleteSelection(nil) }
        grid.onCopy = { [weak self] in self?.copySelection(nil) }
        grid.makeMenu = { [weak self] in self?.makeCardMenu() }
        dataSource = NSCollectionViewDiffableDataSource(collectionView: grid) { [weak self] grid, path, id in
            let item = grid.makeItem(withIdentifier: NoteCardItem.identifier, for: path)
            if let item = item as? NoteCardItem { self?.configure(item, id) }
            return item
        }

        let scroll = NSScrollView()
        scroll.documentView = grid
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let content = NSView()
        for view in [scroll, emptyView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        window?.contentView = content
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: content.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            emptyView.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            emptyView.centerYAnchor.constraint(equalTo: content.safeAreaLayoutGuide.centerYAnchor),
            emptyView.widthAnchor.constraint(lessThanOrEqualToConstant: 320),
        ])
        window?.initialFirstResponder = grid
    }

    private static func layout(_ environment: NSCollectionLayoutEnvironment) -> NSCollectionLayoutSection {
        let (edge, gap, narrowest): (CGFloat, CGFloat, CGFloat) = (20, 16, 200)
        let width = environment.container.effectiveContentSize.width - 2 * edge
        let columns = max(1, Int((width + gap) / (narrowest + gap)))
        let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .fractionalHeight(1)))
        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(176)), subitem: item, count: columns)
        group.interItemSpacing = .fixed(gap)
        let section = NSCollectionLayoutSection(group: group)
        section.interGroupSpacing = gap
        section.contentInsets = .init(top: 12, leading: edge, bottom: edge, trailing: edge)
        return section
    }
}

/// The grid of cards: a click opens, Command and Shift select.
@MainActor
final class NoteGrid: NSCollectionView, NSMenuItemValidation {
    var onClick: () -> Void = {}
    var onReturn: () -> Void = {}
    var onDelete: () -> Void = {}
    var onCopy: () -> Void = {}
    var makeMenu: () -> NSMenu? = { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        // A recognizer, because it knows a click from the start of a selection drag.
        let click = NSClickGestureRecognizer(target: self, action: #selector(clicked))
        click.delaysPrimaryMouseButtonEvents = false
        addGestureRecognizer(click)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    @objc private func clicked(_ recognizer: NSClickGestureRecognizer) {
        let modifiers = NSApp.currentEvent?.modifierFlags ?? []
        guard modifiers.isDisjoint(with: [.command, .shift, .control]),
              let path = indexPathForItem(at: recognizer.location(in: self)) else { return }
        selectionIndexPaths = [path]
        onClick()
    }

    override func keyDown(with event: NSEvent) {
        let isPlain = event.modifierFlags.isDisjoint(with: [.command, .control, .option])
        switch event.specialKey {
        case .carriageReturn? where isPlain, .enter? where isPlain: onReturn()
        case .delete? where isPlain, .deleteForward? where isPlain: onDelete()
        default: super.keyDown(with: event)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let path = indexPathForItem(at: convert(event.locationInWindow, from: nil)) else { return nil }
        if !selectionIndexPaths.contains(path) { selectionIndexPaths = [path] }
        return makeMenu()
    }

    /// Command-Delete and Command-C from the main menu.
    @objc func deleteNote(_ sender: Any?) { onDelete() }
    @objc func copy(_ sender: Any?) { onCopy() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action == #selector(selectAll(_:)) || !selectionIndexPaths.isEmpty
    }
}

@MainActor
final class NoteCardItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("card")
    let card = NoteCardView()
    override func loadView() { view = card }
    override var isSelected: Bool { didSet { updateSelection() } }
    override var highlightState: NSCollectionViewItem.HighlightState { didSet { updateSelection() } }
    private func updateSelection() {
        card.isSelected = isSelected && highlightState != .forDeselection || highlightState == .forSelection
    }
}

/// A note as a small paper: its first lines in its own look, and when it was edited.
@MainActor
final class NoteCardView: NSView {
    struct Content: Equatable {
        var title = "", body = RichText(), paper = Paper.yellow, design = TextDesign.system
        var footer = "", isOpen = false
    }

    var content = Content() { didSet { if content != oldValue { contentChanged() } } }
    var image: (String) -> NSImage? = { _ in nil }
    var isSelected = false { didSet { updateColors() } }

    private var text: (isDark: Bool, width: CGFloat, string: NSAttributedString)?
    private static let inset: CGFloat = 14
    private static let footerHeight: CGFloat = 34

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        layer?.cornerRadius = Metrics.cornerRadius
        layer?.cornerCurve = .continuous
        layer?.shadowOpacity = 0.16
        layer?.shadowRadius = 4
        layer?.shadowOffset = CGSize(width: 0, height: -1.5)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        updateColors()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    private var tone: Paper.Tone { content.paper.tone(dark: effectiveAppearance.isDark) }

    private func contentChanged() {
        text = nil
        needsDisplay = true
        updateColors()
        setAccessibilityLabel([content.title, content.footer, content.isOpen ? L("Open on the desktop") : ""]
            .filter { !$0.isEmpty }.joined(separator: ", "))
    }

    private func updateColors() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = NSColor(tone.background).cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance { layer?.borderColor = NSColor.controlAccentColor.cgColor }
        layer?.borderWidth = isSelected ? 3 : 0
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.shadowPath = CGPath(roundedRect: bounds, cornerWidth: Metrics.cornerRadius, cornerHeight: Metrics.cornerRadius, transform: nil)
        CATransaction.commit()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let tone = tone
        let width = bounds.width - 2 * Self.inset
        let area = NSRect(x: Self.inset, y: 12, width: width, height: bounds.height - 12 - Self.footerHeight)
        excerpt(tone, width).draw(with: area, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])

        let ink = NSColor(tone.secondaryInk)
        let footer = NSAttributedString(string: content.footer, attributes: [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: ink,
        ])
        let baseline = bounds.height - 12
        footer.draw(with: NSRect(x: Self.inset, y: baseline - 14, width: width - 22, height: 16),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        guard content.isOpen else { return }
        let configuration = NSImage.SymbolConfiguration(pointSize: 11, weight: .regular).applying(.init(paletteColors: [ink]))
        if let mark = NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)?.withSymbolConfiguration(configuration) {
            mark.draw(in: NSRect(x: bounds.width - Self.inset - mark.size.width, y: baseline - 13,
                                 width: mark.size.width, height: mark.size.height),
                      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
    }

    // MARK: Text

    private func excerpt(_ tone: Paper.Tone, _ width: CGFloat) -> NSAttributedString {
        let isDark = effectiveAppearance.isDark
        if let text, text.isDark == isDark, text.width == width { return text.string }
        let string = makeExcerpt(tone, width)
        text = (isDark, width, string)
        return string
    }

    private func makeExcerpt(_ tone: Paper.Tone, _ width: CGFloat) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let body = content.body
        let source = body.string as NSString
        let hasTitle = !ListEditing.title(of: body.string).isEmpty
        if !hasTitle {
            result.append(NSAttributedString(string: content.title, attributes: [
                .font: content.design.font(ofSize: 13, weight: .semibold), .foregroundColor: NSColor(tone.secondaryInk),
            ]))
        }
        var isTitle = hasTitle
        var count = 0
        // More lines than a card can hold are never looked at.
        for line in ListEditing.lines(in: body.string, covering: NSRange(location: 0, length: min(source.length, 1500))) {
            let range = NSRange(location: line.range.location + line.prefixLength, length: line.range.length - line.prefixLength)
            let words = source.substring(with: range)
            guard !words.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            let isImageOnly = words.trimmingCharacters(in: CharacterSet(charactersIn: "\u{FFFC} ")).isEmpty
            let style = isTitle && !isImageOnly ? LineKind.plain : line.kind
            let font = content.design.font(ofSize: isTitle && !isImageOnly ? 13 : 12, weight: isTitle && !isImageOnly ? .semibold : .regular)
            let isDone = style == .done
            let piece = NSMutableAttributedString(string: words, attributes: [
                .font: font, .foregroundColor: NSColor(isDone ? tone.secondaryInk : tone.ink),
            ])
            let whole = NSRange(location: 0, length: piece.length)
            if isDone { piece.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: whole) }
            for span in body.spans {
                guard let part = span.range.intersection(range), part.length > 0 else { continue }
                add(span, to: piece, NSRange(location: part.location - range.location, length: part.length), tone, font, width)
            }

            let paragraph = NSMutableParagraphStyle()
            paragraph.lineHeightMultiple = 1.08
            paragraph.paragraphSpacing = isTitle && !isImageOnly ? 4 : 2
            if style != .plain {
                let indent = CGFloat(line.level) * 12
                paragraph.firstLineHeadIndent = indent
                paragraph.headIndent = indent + Self.markerWidth
                piece.insert(marker(style, tone, font), at: 0)
            }
            piece.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: piece.length))
            if result.length > 0 { result.append(NSAttributedString(string: "\n")) }
            result.append(piece)
            if !isImageOnly { isTitle = false }
            count += 1
            if count == 10 { break }
        }
        return result
    }

    private func add(_ span: RichText.Span, to text: NSMutableAttributedString, _ range: NSRange, _ tone: Paper.Tone,
                     _ font: NSFont, _ width: CGFloat) {
        if let name = span.image, let picture = image(name) {
            let scale = min(1, width / picture.size.width, 84 / picture.size.height)
            let size = NSSize(width: picture.size.width * scale, height: picture.size.height * scale)
            let attachment = NSTextAttachment()
            attachment.image = NSImage(size: size, flipped: false) { rect in
                NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).addClip()
                picture.draw(in: rect)
                return true
            }
            attachment.bounds = NSRect(origin: .zero, size: size)
            return text.addAttribute(.attachment, value: attachment, range: range)
        }
        var traits: NSFontDescriptor.SymbolicTraits = font.fontDescriptor.symbolicTraits
        if span.style.contains(.bold) { traits.insert(.bold) }
        if span.style.contains(.italic) { traits.insert(.italic) }
        if let styled = NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(traits), size: font.pointSize) {
            text.addAttribute(.font, value: styled, range: range)
        }
        if span.style.contains(.underline) || span.link != nil {
            text.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        }
        if span.style.contains(.strikethrough) {
            text.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        }
        if span.style.contains(.highlight) { text.addAttribute(.backgroundColor, value: NSColor(tone.highlight), range: range) }
    }

    /// As wide as the indent. Not a tab: the last line loses its tabs when it is shortened.
    private func marker(_ kind: LineKind, _ tone: Paper.Tone, _ font: NSFont) -> NSAttributedString {
        let attachment = NSTextAttachment()
        attachment.image = NSImage(size: NSSize(width: Self.markerWidth, height: 12), flipped: true) { _ in
            if kind == .bullet {
                NSColor(tone.secondaryInk).setFill()
                NSBezierPath(ovalIn: NSRect(x: 4, y: 4, width: 4, height: 4)).fill()
            } else {
                drawCheckbox(in: NSRect(x: 0, y: 0, width: 12, height: 12), isDone: kind == .done, tone: tone)
            }
            return true
        }
        attachment.bounds = NSRect(x: 0, y: (font.capHeight - 12) / 2, width: Self.markerWidth, height: 12)
        return NSAttributedString(attachment: attachment)
    }
    private static let markerWidth: CGFloat = 18
}

/// The checkbox of the design system, for a flipped context.
@MainActor
func drawCheckbox(in rect: NSRect, isDone: Bool, tone: Paper.Tone) {
    let box = NSBezierPath(roundedRect: rect.insetBy(dx: 0.8, dy: 0.8), xRadius: rect.width * 0.25, yRadius: rect.width * 0.25)
    guard isDone else {
        box.lineWidth = 1.2
        NSColor(tone.secondaryInk).setStroke()
        return box.stroke()
    }
    NSColor(tone.ink).setFill()
    box.fill()
    let tick = NSBezierPath()
    tick.move(to: NSPoint(x: rect.minX + rect.width * 0.28, y: rect.minY + rect.height * 0.52))
    tick.line(to: NSPoint(x: rect.minX + rect.width * 0.44, y: rect.minY + rect.height * 0.68))
    tick.line(to: NSPoint(x: rect.minX + rect.width * 0.73, y: rect.minY + rect.height * 0.34))
    tick.lineWidth = rect.width * 0.12
    tick.lineCapStyle = .round
    tick.lineJoinStyle = .round
    NSColor(tone.background).setStroke()
    tick.stroke()
}

/// What the Library says when it has nothing to show.
@MainActor
final class LibraryEmptyView: NSStackView {
    private let icon = NSImageView()
    let title = NSTextField(labelWithString: "")
    let detail = NSTextField(wrappingLabelWithString: "")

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
        for view in [icon, title, detail] { addArrangedSubview(view) }
        setCustomSpacing(12, after: icon)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func show(_ symbol: String, _ title: String, _ detail: String) {
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        self.title.stringValue = title
        self.detail.stringValue = detail
    }
}
