import AppKit
import StickyCore

/// The window that lists and searches all notes (F-15). While it is closed it holds no cards and follows no changes.
@MainActor
final class LibraryWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate, NSSearchFieldDelegate,
    NSCollectionViewDelegate, NSMenuItemValidation, NSMenuDelegate {
    enum Section: Int { case notes, upcoming, deleted }

    private let notes: NotesController
    private var store: NoteStore { notes.store }
    private(set) var section = Section.notes
    private(set) var query = ""
    /// Only notes on this paper. Not kept when the window closes: notes that are left out next week look lost.
    private(set) var paper: Paper?
    private var isActive = false

    /// Another one in tests, which must not take the user's clipboard.
    var pasteboard = NSPasteboard.general
    let grid = NoteGrid()
    let emptyView = LibraryEmptyView()
    private let sectionItem: NSToolbarItemGroup
    let sortItem = NSMenuToolbarItem(itemIdentifier: .init("sort"))
    private let searchItem = NSSearchToolbarItem(itemIdentifier: .init("search"))
    private var dataSource: NSCollectionViewDiffableDataSource<Int, UUID>!
    private let thumbnails = NSCache<NSString, NSImage>()
    private final class Backdrop { let image: BackdropImage; init(_ image: BackdropImage) { self.image = image } }
    private let backdrops = NSCache<NSString, Backdrop>()
    private var decoding: Set<String> = []
    /// Drawn windows cannot wait for pictures.
    var loadsAtOnce = false

    init(notes: NotesController) {
        self.notes = notes
        sectionItem = NSToolbarItemGroup(itemIdentifier: .init("section"), titles: [L("Notes"), L("Upcoming"), L("Recently Deleted")],
                                         selectionMode: .selectOne, labels: nil, target: nil, action: nil)
        // In less than this the search field shrinks to an icon.
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 880, height: 560),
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
        // A search of all notes for each picture would be felt while typing.
        notes.pictures.onRead = { [weak self] name in
            guard let self, name.map({ self.store.image($0, hasWordOf: self.query) }) ?? true else { return }
            refresh()
        }
        NotificationCenter.default.addObserver(self, selector: #selector(preferencesChanged), name: Preferences.didChange,
                                               object: notes.preferences)
        NotificationCenter.default.addObserver(self, selector: #selector(timeHasPassed), name: ReminderCenter.timeHasPassed, object: nil)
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
        Activation.shared.open(window)
        if window.firstResponder === window { window.makeFirstResponder(grid) }
    }

    /// Fills the window and follows the store from now on.
    func activate() {
        isActive = true
        refresh()
        // The search of before is still in the field, and closing the window stopped it.
        if !query.isEmpty { notes.pictures.readAll() }
    }

    func windowWillClose(_ notification: Notification) {
        isActive = false
        notes.pictures.stopReading()
        dataSource.apply(NSDiffableDataSourceSnapshot(), animatingDifferences: false)
        thumbnails.removeAllObjects()
        backdrops.removeAllObjects()
        show(only: nil)
    }

    /// Dates such as "Today" may be old by now.
    func windowDidBecomeKey(_ notification: Notification) { timeHasPassed() }

    @objc private func timeHasPassed() {
        guard isActive else { return }
        refresh()
        configureVisibleCards()
    }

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
        // The cards come at once, and those with the words in a picture when it is read.
        if isActive { if query.isEmpty { notes.pictures.stopReading() } else { notes.pictures.readAll() } }
        refresh()
    }

    func show(only paper: Paper?) {
        self.paper = paper
        updateSortItem()
        refresh()
    }

    func sort(by order: NoteOrder) {
        notes.preferences.libraryOrder = order
        refresh()
        configureVisibleCards()
    }

    // MARK: Content

    var ids: [UUID] { dataSource.snapshot().itemIdentifiers }

    private func storeChanged(_ change: NoteStore.Change) {
        guard isActive else { return }
        // A picture that came while somebody looks for something.
        if !query.isEmpty { notes.pictures.readAll() }
        switch change {
        case .created, .removed: refresh()
        case .state(let id), .body(let id):
            refresh()
            configureCard(id)
        }
    }

    @objc private func preferencesChanged() { if isActive { configureVisibleCards() } }

    private var reminders: ReminderSystem { notes.reminders?.system ?? ReminderSystem() }
    private func part(of date: Date) -> UpcomingPart { UpcomingPart(of: date, now: reminders.now(), calendar: reminders.calendar()) }

    /// Puts the cards in order. Touches the grid only when a note came, went or moved.
    private func refresh() {
        guard isActive else { return }
        let shown = section == .upcoming ? store.upcoming(query, paper: paper)
            : store.search(query, deleted: section == .deleted, paper: paper, order: notes.preferences.libraryOrder)
        let new = shown.map(\.id)
        var snapshot = NSDiffableDataSourceSnapshot<Int, UUID>()
        if section == .upcoming {
            for (part, notes) in Dictionary(grouping: shown, by: { part(of: $0.remindsAt!).rawValue }).sorted(by: { $0.key < $1.key }) {
                snapshot.appendSections([part])
                snapshot.appendItems(notes.map(\.id), toSection: part)
            }
        } else {
            snapshot.appendSections([Self.plain])
            snapshot.appendItems(new)
        }
        let old = dataSource.snapshot()
        if new != ids || snapshot.sectionIdentifiers != old.sectionIdentifiers
            || snapshot.sectionIdentifiers.contains(where: { snapshot.numberOfItems(inSection: $0) != old.numberOfItems(inSection: $0) }) {
            dataSource.apply(snapshot, animatingDifferences: false)
        }
        // "Tomorrow" is another day after midnight.
        for index in snapshot.sectionIdentifiers.indices {
            let path = IndexPath(item: 0, section: index)
            if let heading = grid.supplementaryView(forElementKind: LibraryHeading.kind, at: path) as? LibraryHeading { fill(heading, index) }
        }
        let count = new.count == 1 ? L("1 note") : String(format: L("%d notes"), new.count)
        window?.subtitle = !query.isEmpty && notes.pictures.isReading ? count + " · " + L("Reading pictures…") : count
        emptyView.isHidden = !new.isEmpty
        if new.isEmpty { describeEmptiness() }
    }

    /// The one section of cards without headings.
    private static let plain = -1

    private func fill(_ heading: LibraryHeading, _ index: Int) {
        let sections = dataSource.snapshot().sectionIdentifiers
        guard sections.indices.contains(index), let part = UpcomingPart(rawValue: sections[index]) else { return heading.show("", "") }
        let system = reminders, now = system.now()
        switch part {
        case .due: heading.show(L("Due Now"), "")
        case .today: heading.show(L("Today"), system.text.day(now))
        case .tomorrow: heading.show(L("Tomorrow"), system.calendar().date(byAdding: .day, value: 1, to: now).map(system.text.day) ?? "")
        case .week: heading.show(L("Next 7 Days"), "")
        case .later: heading.show(L("Later"), "")
        }
    }

    private func describeEmptiness() {
        if !query.isEmpty, let paper {
            // Without the paper it would sound as if the note were gone.
            emptyView.show("magnifyingglass", L("No Results"),
                           String(format: L("No note on “%@” paper contains “%@”."), paper.title, query))
        } else if !query.isEmpty {
            emptyView.show("magnifyingglass", L("No Results"), String(format: L("No note contains “%@”."), query))
        } else if let paper {
            emptyView.show("paintpalette", L("No Results"), String(format: L("No note here is on “%@” paper."), paper.title))
        } else if section == .upcoming {
            emptyView.show("bell", L("No Reminders"), L("Write a line such as “remind me tomorrow at 9pm” in a note."))
        } else if section == .deleted {
            emptyView.show("trash", L("No Deleted Notes"), L("Notes you delete stay here for 30 days."))
        } else {
            let hint = notes.preferences.shortcut(for: .newNote).map {
                String(format: L("Press %@ in any app to write one."), $0.glyphs)
            }
            emptyView.show("note.text", L("No Notes"), hint ?? L("Choose New Note in the menu bar to write one."), offersImport: true)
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
        item.card.backdrop = { [weak self] in self?.backdrop($0) }
        item.card.onPress = { [weak self] in
            // As a click: a deleted note is not opened by accident.
            guard let self, section != .deleted else { return false }
            notes.show(id)
            return true
        }
        let system = reminders
        var footer = note.deleted.map { Self.timeLeft(deleted: $0) }
            ?? Self.date(notes.preferences.libraryOrder == .created ? note.created : note.modified)
        // In what is coming, the time is what the card is there for.
        let isUpcoming = section == .upcoming && note.remindsAt != nil
        var spoken = ""
        if isUpcoming, let date = note.remindsAt {
            let part = part(of: date), isLunar = note.reminder?.recurrence?.isLunar == true
            footer = system.text.upcoming(date, in: part, isLunar: isLunar)
            spoken = system.text.upcomingInFull(date, in: part, isLunar: isLunar)
        }
        item.card.content = NoteCardView.Content(
            title: store.title(of: id), body: store.body(of: id), paper: note.paper, picture: note.picture, design: notes.preferences.textDesign,
            footer: footer,
            isOpen: note.isOpen && note.deleted == nil, isLocked: note.isLocked,
            reminder: isUpcoming ? "" : note.remindsAt.map(system.text.short) ?? "",
            spokenReminder: spoken)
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
        let days = max(0, Int((deleted.addingTimeInterval(Note.keptAfterDeletion).timeIntervalSince(now) / 86_400).rounded(.up)))
        return days == 1 ? L("1 day left") : String(format: L("%d days left"), days)
    }

    /// Cards show images small, so a small copy is all that is kept.
    private func thumbnail(_ name: String) -> NSImage? {
        if let image = thumbnails.object(forKey: name as NSString) { return image }
        guard let small = ImageFile.thumbnail(of: store.imageURL(name), side: 480) else { return nil }
        let image = NSImage(cgImage: small, size: NSSize(width: small.width, height: small.height))
        thumbnails.setObject(image, forKey: name as NSString)
        return image
    }

    private func backdrop(_ name: String) -> BackdropImage? {
        if let known = backdrops.object(forKey: name as NSString) { return known.image }
        let url = store.imageURL(name), size = CGSize(width: 260, height: 176)
        if loadsAtOnce {
            let image = BackdropImage.load(url, filling: size, scale: 2)
            if let image { backdrops.setObject(Backdrop(image), forKey: name as NSString) }
            return image
        }
        // The card is plain paper until its picture is there.
        guard decoding.insert(name).inserted else { return nil }
        Task { [weak self] in
            let image = await Decoder.shared.load(url, filling: size, scale: 2)
            guard let self else { return }
            decoding.remove(name)
            guard isActive, let image else { return }
            backdrops.setObject(Backdrop(image), forKey: name as NSString)
            for case let item as NoteCardItem in grid.visibleItems() where item.card.content.picture == name { item.card.picture = image }
        }
        return nil
    }

    // MARK: Actions

    var selectedIDs: [UUID] { grid.selectionIndexPaths.sorted().compactMap(dataSource.itemIdentifier) }

    /// Opens the selected notes. In Recently Deleted this restores them, as the menu there says.
    @objc func openSelection(_ sender: Any?) { notes.show(selectedIDs.reversed()) }

    @objc func deleteSelection(_ sender: Any?) {
        if section == .deleted { return deleteSelectionNow(sender) }
        let ids = selectedIDs
        // First: with a recording in it, a note is not empty and is kept for 30 days.
        if ids.contains(where: notes.voice.isRecording) { notes.voice.stop() }
        notes.delete(ids)
    }

    @objc func deleteSelectionNow(_ sender: Any?) {
        let ids = selectedIDs
        guard let window, !ids.isEmpty else { return }
        // The only question the app asks: nothing brings these back.
        let alert = NSAlert()
        alert.messageText = ids.count == 1 ? L("Delete this note now?") : String(format: L("Delete %d notes now?"), ids.count)
        alert.informativeText = L("Only a daily copy may still have the text.")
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

    @objc func copySelectionLink(_ sender: Any?) {
        if let id = selectedIDs.first { store.copyLink(to: id, on: pasteboard) }
    }

    /// The selected notes in the order shown, as they are now: one can be deleted while the panel asks for a place.
    func selectionAsPDF(_ info: NSPrintInfo = .shared) -> (title: String, pdf: @MainActor () throws -> Data) {
        let store = store, design = notes.preferences.textDesign
        let selected = selectedIDs.compactMap { id in store[id].map { (note: $0, body: store.body(of: id), title: store.title(of: id)) } }
        let title = selected.count == 1 ? selected[0].title : String(format: L("%d notes"), selected.count)
        return (title, {
            try NotePrinter.joined(selected.map { part in
                // Each has a text view of its own, which goes before the next one comes.
                try autoreleasepool {
                    try NotePrinter(note: part.note, body: part.body, title: part.title, design: design) { store.imageURL($0) }.pdf(info)
                }
            })
        })
    }

    @objc func exportSelection(_ sender: Any?) {
        guard !selectedIDs.isEmpty else { return }
        let (title, pdf) = selectionAsPDF()
        NotePrinter.askAndExport(title, pdf)
    }

    /// The form lies on the note, so the note opens first.
    @objc func remindSelection(_ sender: Any?) {
        guard let id = selectedIDs.first else { return }
        notes.show(id)
        notes.window(for: id)?.reminders.openForm(fromBell: true)
    }

    /// The context menu of the selected cards.
    func makeCardMenu() -> NSMenu {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector) { menu.add(title, action, target: self) }
        func addVersions() {
            let ids = selectedIDs
            if ids.count == 1 { menu.add(EarlierVersionsMenu { [notes] in (notes, ids[0]) }) }
        }
        if section != .deleted {
            add(L("Open"), #selector(openSelection))
            add(L("Copy Text"), #selector(copySelection))
            add(L("Export as PDF…"), #selector(exportSelection))
            if selectedIDs.count == 1 {
                add(L("Copy Link to Note"), #selector(copySelectionLink))
                add(L("Remind Me…"), #selector(remindSelection))
            }
            addVersions()
            menu.addItem(.separator())
            add(L("Delete"), #selector(deleteSelection))
        } else {
            add(L("Restore"), #selector(openSelection))
            add(L("Copy Text"), #selector(copySelection))
            addVersions()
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

    // MARK: Order and paper

    @objc private func chooseOrder(_ sender: NSMenuItem) { sort(by: NoteOrder.allCases[sender.tag]) }
    /// `tag` is the index in `Paper.allCases`, or -1 for all.
    @objc private func choosePaperFilter(_ sender: NSMenuItem) {
        show(only: Paper.allCases.indices.contains(sender.tag) ? Paper.allCases[sender.tag] : nil)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        // What is coming has one order.
        if section != .upcoming { menu.addItem(.sectionHeader(title: L("Sort By"))) }
        for (index, order) in NoteOrder.allCases.enumerated() where section != .upcoming {
            // Recently Deleted has the newest deletion first.
            let title = order == .edited && section == .deleted ? L("Date Deleted") : order.title
            let item = menu.add(title, #selector(chooseOrder), target: self)
            item.tag = index
            item.state = order == notes.preferences.libraryOrder ? .on : .off
        }
        menu.addItem(.sectionHeader(title: L("Paper")))
        let all = menu.add(L("All Papers"), #selector(choosePaperFilter), target: self)
        all.tag = -1
        all.state = paper == nil ? .on : .off
        for (index, paper) in Paper.allCases.enumerated() {
            let item = menu.add(paper.title, #selector(choosePaperFilter), target: self)
            item.tag = index
            item.image = NoteWindow.swatch(paper)
            item.state = paper == self.paper ? .on : .off
        }
    }

    /// Filled while notes are left out, so that nobody looks for them in vain. Only then has it a circle: the toolbar draws
    /// one around its buttons already.
    private func updateSortItem() {
        sortItem.image = NSImage(systemSymbolName: "line.3.horizontal.decrease" + (paper == nil ? "" : ".circle.fill"),
                                 accessibilityDescription: L("Sort and Filter"))
    }

    // MARK: Search field

    func controlTextDidChange(_ notification: Notification) { search(searchItem.searchField.stringValue) }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard command == #selector(NSResponder.moveDown) || command == #selector(NSResponder.insertNewline), !ids.isEmpty
        else { return false }
        let first: Set = [IndexPath(item: 0, section: 0)]
        grid.selectItems(at: first, scrollPosition: .nearestHorizontalEdge)
        if command == #selector(NSResponder.insertNewline), section != .deleted { openSelection(nil) }
        else { window?.makeFirstResponder(grid) }
        return true
    }

    // MARK: Parts of the window

    private func makeToolbar() {
        sectionItem.target = self
        sectionItem.action = #selector(changeSection)
        sectionItem.selectedIndex = 0
        sectionItem.label = L("Show")
        sortItem.label = L("Sort and Filter")
        sortItem.toolTip = L("Sort and Filter")
        sortItem.isBordered = true
        sortItem.showsIndicator = false
        sortItem.menu = NSMenu()
        sortItem.menu.delegate = self
        updateSortItem()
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
        [.flexibleSpace, sectionItem.itemIdentifier, .flexibleSpace, .init("new"), sortItem.itemIdentifier, searchItem.itemIdentifier]
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        if identifier == sectionItem.itemIdentifier { return sectionItem }
        if identifier == searchItem.itemIdentifier { return searchItem }
        if identifier == sortItem.itemIdentifier { return sortItem }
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
        grid.collectionViewLayout = NSCollectionViewCompositionalLayout { [weak self] _, environment in
            Self.layout(environment, hasHeading: self?.section == .upcoming)
        }
        grid.register(LibraryHeading.self, forSupplementaryViewOfKind: LibraryHeading.kind, withIdentifier: LibraryHeading.identifier)
        grid.register(NoteCardItem.self, forItemWithIdentifier: NoteCardItem.identifier)
        grid.isSelectable = true
        grid.allowsMultipleSelection = true
        grid.allowsEmptySelection = true
        grid.backgroundColors = [.clear]
        grid.setAccessibilityLabel(L("Notes"))
        grid.onClick = { [weak self] in if self?.section != .deleted { self?.openSelection(nil) } }
        grid.onReturn = { [weak self] in self?.openSelection(nil) }
        grid.onDelete = { [weak self] in self?.deleteSelection(nil) }
        grid.onUndo = { [weak self] in self?.notes.undoDelete(lifts: false) }
        grid.canUndo = { [weak self] in self?.notes.canUndoDelete == true }
        grid.onCopy = { [weak self] in self?.copySelection(nil) }
        grid.makeMenu = { [weak self] in self?.makeCardMenu() }
        dataSource = NSCollectionViewDiffableDataSource(collectionView: grid) { [weak self] grid, path, id in
            let item = grid.makeItem(withIdentifier: NoteCardItem.identifier, for: path)
            if let item = item as? NoteCardItem { self?.configure(item, id) }
            return item
        }
        dataSource.supplementaryViewProvider = { [weak self] grid, kind, path in
            let heading = grid.makeSupplementaryView(ofKind: kind, withIdentifier: LibraryHeading.identifier, for: path) as? LibraryHeading
            if let heading { self?.fill(heading, path.section) }
            return heading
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

    private static func layout(_ environment: NSCollectionLayoutEnvironment, hasHeading: Bool) -> NSCollectionLayoutSection {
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
        if hasHeading {
            section.contentInsets.top = 6
            section.contentInsets.bottom = 14
            section.boundarySupplementaryItems = [NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(28)),
                elementKind: LibraryHeading.kind, alignment: .top)]
        }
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
    var onUndo: () -> Void = {}
    var canUndo: () -> Bool = { false }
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
    /// Command-Z.
    @objc func undo(_ sender: Any?) { onUndo() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action == #selector(undo) ? canUndo() : item.action == #selector(selectAll(_:)) || !selectionIndexPaths.isEmpty
    }
}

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
        var title = "", body = RichText(), paper = Paper.yellow, picture: String?, design = TextDesign.system
        var footer = "", isOpen = false, isLocked = false
        /// When the note reminds of itself, or empty.
        var reminder = ""
        /// For VoiceOver in place of a `footer` that says when, because the heading above gives the day.
        var spokenReminder = ""
    }

    var content = Content() { didSet { if content != oldValue { contentChanged() } } }
    var image: (String) -> NSImage? = { _ in nil }
    var backdrop: (String) -> BackdropImage? = { _ in nil }
    var picture: BackdropImage? { didSet { needsDisplay = true; updateColors() } }
    var isSelected = false { didSet { updateColors() } }
    /// VoiceOver presses the card. Says whether that did something.
    var onPress: () -> Bool = { false }
    override func accessibilityPerformPress() -> Bool { onPress() }

    private let storage = NSTextStorage()
    private let layoutManager = NoteLayoutManager()
    private let container = NSTextContainer()
    /// What the text is laid out for; `nil` when the text itself changed.
    private var laidOut: (look: NoteLook, size: NSSize)?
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
        storage.addLayoutManager(layoutManager)
        layoutManager.addTextContainer(container)
        container.lineFragmentPadding = 0
        layoutManager.usesFontLeading = false
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        updateColors()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    private var look: NoteLook {
        var look = NoteLook(paper: content.paper, isDark: effectiveAppearance.isDark, design: content.design, fontSize: 12)
        look.veil = picture.map { look.tone.veil(over: $0) }
        return look
    }

    private func contentChanged() {
        laidOut = nil
        picture = content.picture.flatMap(backdrop)
        needsDisplay = true
        updateColors()
        let reminder = content.spokenReminder.isEmpty ? content.reminder : content.spokenReminder
        setAccessibilityLabel([content.title, content.spokenReminder.isEmpty ? content.footer : "", content.isOpen ? L("Open on the desktop") : "", content.isLocked ? L("Locked") : "",
                               reminder.isEmpty ? "" : String(format: L("Reminder, %@"), reminder)]
            .filter { !$0.isEmpty }.joined(separator: ", "))
    }

    private func updateColors() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = look.background.cgColor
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
        let look = look
        let ink = look.secondaryInk
        if let picture, let veil = look.veil { draw(picture.image, strength: 1 - veil) }
        let width = bounds.width - 2 * Self.inset
        layOutText(look, NSSize(width: width, height: bounds.height - 12 - Self.footerHeight))
        let glyphs = layoutManager.glyphRange(for: container)
        layoutManager.drawBackground(forGlyphRange: glyphs, at: NSPoint(x: Self.inset, y: 12))
        layoutManager.drawGlyphs(forGlyphRange: glyphs, at: NSPoint(x: Self.inset, y: 12))

        let footer = NSAttributedString(string: content.footer, attributes: [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: ink,
        ])
        let baseline = bounds.height - 12
        // The bell stands before the mark of an open note, and gives up its time before the date is cut.
        let right = bounds.width - Self.inset - (content.isOpen ? 22 : 0) - (content.isLocked ? 18 : 0)
        let hasTime = Self.inset + footer.size().width + 8 + ReminderBadge.width(of: content.reminder) <= right
        let reminder = content.reminder.isEmpty ? 0 : (hasTime ? ReminderBadge.width(of: content.reminder) : 12) + 6
        if reminder > 0 {
            ReminderBadge.drawBell("bell", hasTime ? content.reminder : "", ink, at: NSPoint(x: right - reminder + 6, y: baseline - 7),
                                   font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular))
        }
        footer.draw(with: NSRect(x: Self.inset, y: baseline - 14, width: right - reminder - Self.inset, height: 16),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        let configuration = NSImage.SymbolConfiguration(pointSize: 11, weight: .regular).applying(.init(paletteColors: [ink]))
        func drawMark(_ symbol: String, endingAt x: CGFloat) {
            guard let mark = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) else { return }
            mark.draw(in: NSRect(x: x - mark.size.width, y: baseline - 6 - mark.size.height / 2, width: mark.size.width, height: mark.size.height),
                      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        if content.isOpen { drawMark("macwindow", endingAt: bounds.width - Self.inset) }
        if content.isLocked { drawMark("lock.fill", endingAt: bounds.width - Self.inset - (content.isOpen ? 22 : 0)) }
    }

    /// On the paper that the layer has drawn, as on the note.
    private func draw(_ picture: CGImage, strength: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(roundedRect: bounds, xRadius: Metrics.cornerRadius, yRadius: Metrics.cornerRadius).addClip()
        let natural = NSSize(width: picture.width, height: picture.height)
        let scale = max(bounds.width / natural.width, bounds.height / natural.height)
        let size = NSSize(width: natural.width * scale, height: natural.height * scale)
        NSImage(cgImage: picture, size: size).draw(
            in: NSRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height),
            from: .zero, operation: .sourceOver, fraction: strength, respectFlipped: true, hints: nil)
    }

    // MARK: Text

    /// Lays the text out with the styler and layout manager of the notes, so that a card looks like its note.
    private func layOutText(_ look: NoteLook, _ size: NSSize) {
        guard laidOut?.look != look || laidOut?.size != size else { return }
        laidOut = (look, size)
        let excerpt = Self.excerpt(of: content.body)
        let text = RichTextBridge.attributed(excerpt, imageURL: { URL(fileURLWithPath: $0) })
        for span in excerpt.spans {
            guard let name = span.image, let picture = image(name) else { continue }
            text.addAttribute(.attachment, value: Self.attachment(picture, width: size.width), range: span.range)
        }
        if ListEditing.title(of: excerpt.string).isEmpty, excerpt.spans.isEmpty { text.mutableString.setString(content.title) }

        storage.setAttributedString(text)
        layoutManager.look = look
        container.size = size
        var styler = NoteStyler(look: look)
        styler.setTextWidth(size.width)
        styler.style(storage, in: NSRange(location: 0, length: storage.length))
        // The first line with words is what the note is called everywhere else.
        for line in ListEditing.lines(in: storage.string, covering: NSRange(location: 0, length: storage.length))
        where !ListEditing.title(of: (storage.string as NSString).substring(with: line.range)).isEmpty {
            let title = NSRange(location: line.range.location + line.prefixLength, length: line.range.length - line.prefixLength)
            storage.addAttribute(.font, value: look.font(.bold).font, range: title)
            break
        }
        // A text view would replace AppKit's blue with ink; here nothing does. The underline stays.
        storage.removeAttribute(.link, range: NSRange(location: 0, length: storage.length))
        shorten()
    }

    /// Ends the text with "…" where the card is full.
    private func shorten() {
        // AppKit counts lines that did not fit as part of the container, but gives them no room.
        func visibleLength() -> Int {
            var end = 0
            layoutManager.enumerateLineFragments(forGlyphRange: layoutManager.glyphRange(for: container)) { rect, _, _, glyphs, _ in
                if rect.height > 0 { end = max(end, NSMaxRange(glyphs)) }
            }
            return NSMaxRange(layoutManager.characterRange(forGlyphRange: NSRange(location: 0, length: end), actualGlyphRange: nil))
        }
        var end = visibleLength()
        guard end < storage.length else { return }
        storage.deleteCharacters(in: NSRange(location: end, length: storage.length - end))
        while end > 0, (storage.string as NSString).character(at: end - 1) == 0x0A { end -= 1 }
        storage.replaceCharacters(in: NSRange(location: end, length: storage.length - end), with: "…")
        // The last line may have been full already.
        while visibleLength() < storage.length, end > 0 {
            let last = (storage.string as NSString).rangeOfComposedCharacterSequence(at: end - 1)
            storage.deleteCharacters(in: last)
            end = last.location
        }
    }

    /// The first lines that have something in them. More than a card can hold is never looked at.
    static func excerpt(of body: RichText, maximumLines: Int = 9) -> RichText {
        let source = body.string as NSString
        var result = RichText()
        var count = 0
        for line in ListEditing.lines(in: body.string, covering: NSRange(location: 0, length: min(source.length, 2000))) {
            let words = source.substring(with: NSRange(location: line.range.location + line.prefixLength,
                                                       length: line.range.length - line.prefixLength))
            guard !words.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            if count > 0 { result.string += "\n" }
            let offset = (result.string as NSString).length - line.range.location
            result.string += source.substring(with: line.range)
            for span in body.spans {
                guard let part = span.range.intersection(line.range), part.length > 0 else { continue }
                var span = span
                span.range = NSRange(location: part.location + offset, length: part.length)
                result.spans.append(span)
            }
            count += 1
            if count == maximumLines { break }
        }
        return result
    }

    private static func attachment(_ picture: NSImage, width: CGFloat) -> NSTextAttachment {
        let scale = min(1, width / picture.size.width, 84 / picture.size.height)
        let size = NSSize(width: (picture.size.width * scale).rounded(), height: (picture.size.height * scale).rounded())
        let attachment = NSTextAttachment()
        attachment.image = NSImage(size: size, flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).addClip()
            picture.draw(in: rect)
            return true
        }
        attachment.bounds = NSRect(origin: .zero, size: size)
        return attachment
    }
}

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

extension NoteOrder {
    var title: String {
        switch self {
        case .edited: L("Date Edited")
        case .created: L("Date Created")
        case .title: L("Title")
        }
    }
}
