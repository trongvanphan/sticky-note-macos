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

extension NoteOrder {
    var title: String {
        switch self {
        case .edited: L("Date Edited")
        case .created: L("Date Created")
        case .title: L("Title")
        }
    }
}
