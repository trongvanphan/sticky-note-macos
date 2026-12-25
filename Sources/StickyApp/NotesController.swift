import AppKit
import StickyCore

/// Owns the note windows and keeps them in step with the store. Everything outside the notes talks to this.
///
/// Whether a note can be seen, and how high, follows from two facts here (`isPeeking`, `isHidden`) and one in each window
/// (`isFocused`). A note that is created, closed or focused during Peek therefore needs no bookkeeping.
@MainActor
final class NotesController {
    let store: NoteStore
    let preferences: Preferences
    let desktop: Desktop
    private(set) var isPeeking = false
    private(set) var isHidden = false
    /// Peek took the keyboard from another app, so it gives it back.
    private var peekTookFocus = false
    private var windows: [UUID: NoteWindow] = [:]
    private var animatesPlacing = false
    var reminders: ReminderCenter?

    init(store: NoteStore, preferences: Preferences, desktop: Desktop = Desktop()) {
        self.store = store
        self.preferences = preferences
        self.desktop = desktop
        store.observe(self) { [weak self] in self?.storeChanged($0) }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(looksChanged), name: Preferences.didChange, object: preferences)
        center.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(looksChanged), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    func window(for id: UUID) -> NoteWindow? { windows[id] }

    // MARK: - Commands

    /// Opens windows for all open notes. Called once at launch.
    func start() {
        for note in store.notes where note.isOpen { windows[note.id] = NoteWindow(note: note, controller: self) }
        updateWindows()
    }

    /// `takesFocus` false is for a note that is there to be read, such as the welcome.
    @discardableResult
    func newNote(body: RichText = RichText(), takesFocus: Bool = true) -> UUID {
        let screen = screen(at: desktop.pointer()) ?? CGRect(origin: .zero, size: CGSize(width: 1280, height: 800))
        let frame = Placement.newFrame(size: Note.defaultSize, on: screen, avoiding: windows.values.map(\.frame))
        let note = store.create(
            Note(paper: preferences.newNotePaper, layer: preferences.newNoteLayer, frame: frame), body: body)
        isHidden = false
        updateWindows()
        if takesFocus { windows[note.id].map(focus) }
        return note.id
    }

    /// Opens (or restores) the note, brings it forward and gives it the keyboard.
    func show(_ id: UUID) {
        guard let note = store[id] else { return }
        if note.deleted != nil { store.restore(id) }
        store.update(id) {
            $0.isOpen = true
            $0.isCollapsed = false
        }
        isHidden = false
        updateWindows()
        windows[id].map(focus)
    }

    func togglePeek() { isPeeking ? endPeek() : beginPeek() }

    private func beginPeek() {
        guard !windows.isEmpty else { return }
        isPeeking = true
        peekTookFocus = !windows.values.contains(where: \.isFocused)
        updateWindows()
        // The keyboard comes along: Escape has to reach us, and the last note is ready to write in.
        let open = store.notes.compactMap { windows[$0.id] }
        if peekTookFocus { (open.first { $0.note?.isCollapsed == false } ?? open.first).map(focus) }
    }

    func endPeek() {
        guard isPeeking else { return }
        isPeeking = false
        if peekTookFocus, let focused = windows.values.first(where: \.isFocused) {
            // A panel gives up the keyboard only by leaving the screen for a moment.
            hide(focused)
        }
        peekTookFocus = false
        updateWindows()
    }

    func hideAll() {
        isPeeking = false
        peekTookFocus = false
        isHidden = true
        windows.values.forEach { $0.reminders.isSummoned = false }
        updateWindows()
    }

    func showAll() {
        isHidden = false
        updateWindows()
    }

    /// Newest note first, by creation: tidying again after some writing leaves every note where it is.
    func tidyUp() {
        arrange(store.notes.sorted { ($0.created, $0.id.uuidString) > ($1.created, $1.id.uuidString) }, Placement.tidy)
    }

    /// Newest edit on top.
    func stack() { arrange(store.notes, Placement.stack) }

    private func arrange(_ notes: [Note], _ layOut: ([CGSize], CGRect) -> [CGRect]) {
        showAll()
        animatesPlacing = true
        defer { animatesPlacing = false }
        let screens = desktop.screens()
        let groups = Dictionary(grouping: notes.compactMap { windows[$0.id] }) { window in
            screens.firstIndex(of: screen(at: CGPoint(x: window.frame.midX, y: window.frame.midY)) ?? .null) ?? 0
        }
        for (index, group) in groups where screens.indices.contains(index) {
            for (window, frame) in zip(group, layOut(group.map(\.frame.size), screens[index])).reversed() {
                store.update(window.id) { note in
                    // The home frame is the expanded one, hanging from the same top edge.
                    let height = note.isCollapsed ? note.frame.height : frame.height
                    note.frame = CGRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height)
                }
                desktop.show(window)
            }
        }
    }

    /// A reminder is due: the note opens and comes in front of every window, also while the notes are hidden. The
    /// keyboard stays with the app the user is in.
    func summon(_ id: UUID) {
        store.update(id) {
            $0.isOpen = true
            $0.isCollapsed = false
        }
        guard let window = windows[id] else { return }
        window.reminders.isCalling = !window.isFocused
        window.reminders.isSummoned = true
        updateWindows()
        desktop.show(window)
    }

    /// The reminder has its answer: back to where the note rests.
    func dismiss(_ id: UUID) {
        guard let window = windows[id] else { return }
        window.reminders.isCalling = false
        window.reminders.isSummoned = false
        updateWindows()
    }

    // MARK: - Windows

    private func storeChanged(_ change: NoteStore.Change) {
        switch change {
        case .created(let id), .state(let id):
            guard let note = store[id], note.isOpen, note.deleted == nil else { return closeWindow(id) }
            if let window = windows[id] {
                window.refresh(animated: animatesPlacing)
            } else {
                windows[id] = NoteWindow(note: note, controller: self)
                updateWindows()
            }
        case .body(let id): windows[id]?.reloadBody()
        case .removed(let id): closeWindow(id)
        }
    }

    private func closeWindow(_ id: UUID) {
        guard let window = windows.removeValue(forKey: id) else { return }
        window.reminders.closeForm(returnsFocus: false)
        hide(window)
        window.undoManager?.removeAllActions()
        window.delegate = nil
        window.close()
        if windows.isEmpty { isPeeking = false }
    }

    private func hide(_ window: NoteWindow) {
        desktop.hide(window)
        window.isShown = false
    }

    private func focus(_ window: NoteWindow) {
        window.wantsKeyboard = true
        desktop.focus(window)
        if window.note?.isCollapsed == false { window.makeFirstResponder(window.textView) }
    }

    /// Makes every window as high and as visible as it should be. The last edited note ends up in front.
    private func updateWindows() {
        for note in store.notes.reversed() {
            guard let window = windows[note.id] else { continue }
            let isVisible = isPeeking || !isHidden || window.reminders.isSummoned
            window.updateLevel()
            if isVisible, !window.isShown {
                window.isShown = true
                desktop.show(window)
            } else if !isVisible, window.isShown {
                hide(window)
            }
        }
    }

    @objc private func looksChanged() { windows.values.forEach { $0.refresh() } }

    /// Displays came, went or changed. Home frames stay what they are, so a note returns with its display.
    @objc func screensChanged() { windows.values.forEach { $0.place() } }

    // MARK: - Geometry

    /// The screen with this point, or the nearest one.
    func screen(at point: CGPoint) -> CGRect? {
        func distance(_ screen: CGRect) -> CGFloat {
            hypot(max(screen.minX - point.x, 0, point.x - screen.maxX), max(screen.minY - point.y, 0, point.y - screen.maxY))
        }
        return desktop.screens().min { distance($0) < distance($1) }
    }

    func frames(except window: NoteWindow) -> [CGRect] {
        windows.values.filter { $0 !== window && $0.isShown }.map(\.frame)
    }
}
