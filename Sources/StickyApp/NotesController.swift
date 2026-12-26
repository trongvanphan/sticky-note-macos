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
    /// Notes of the normal layer that other windows were in front of when Peek began, with those windows. Nearest first.
    private var covered: [(id: UUID, by: [Int])] = []
    private var windows: [UUID: NoteWindow] = [:]
    /// The app in front. Our own windows do not count: the one before them stays (F-38).
    private(set) var frontApp: String?
    private var isHiding = false
    private var animatesPlacing = false
    var reminders: ReminderCenter?
    let voice: VoiceNotes
    /// For sync, which leaves a note alone while somebody writes in it.
    var onKeyboardLeft: (() -> Void)?
    /// What changes in the store now came from another Mac.
    var isSyncing: () -> Bool = { false }
    /// The same for a note of the normal layer that a reminder brought forward.
    private var coveredBeforeCall: [UUID: [Int]] = [:]
    /// What the user deleted since the launch, the last at the end (F-50).
    private var deletions: [[Deletion]] = []
    private struct Deletion { let id: UUID, date: Date, wasOpen: Bool }
    private(set) var strip: DeletedStrip?
    private var stripEnd: Timer?

    init(store: NoteStore, preferences: Preferences, desktop: Desktop = Desktop()) {
        self.store = store
        self.preferences = preferences
        self.desktop = desktop
        voice = VoiceNotes(store: store)
        voice.onChange = { [weak self] in
            self?.windows[$0]?.reminders.refresh()
            // One with an app stays until the recording ends, and goes then.
            if self?.windows[$0]?.note?.app != nil { self?.updateWindows() }
        }
        voice.insert = { [weak self] text, id in
            guard let view = self?.windows[id]?.textView, view.isEditable else { return false }
            view.commitComposition()
            // Behind what is selected, never in its place: nobody pressed a key.
            view.setSelectedRange(NSRange(location: view.selectedRange().upperBound, length: 0))
            view.insert(text)
            return true
        }
        frontApp = desktop.frontApp()
        store.observe(self) { [weak self] in self?.storeChanged($0) }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(looksChanged), name: Preferences.didChange, object: preferences)
        center.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(looksChanged), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(frontAppChanged), name: NSWorkspace.didActivateApplicationNotification, object: nil)
    }

    func window(for id: UUID) -> NoteWindow? { windows[id] }
    /// It has the keyboard, or a recording is on its way into the text.
    func isBeingWritten(_ id: UUID) -> Bool { windows[id]?.isFocused == true || voice.activity(in: id) != nil }

    // MARK: - Commands

    /// Opens windows for all open notes. Called once at launch.
    func start() {
        for note in store.notes where note.isOpen { windows[note.id] = NoteWindow(note: note, controller: self) }
        updateWindows()
    }

    /// `takesFocus` false is for a note that is there to be read, such as the welcome.
    @discardableResult
    func newNote(body: RichText = RichText(), takesFocus: Bool = true) -> UUID {
        let frame = frameForNewNote()
        let note = store.create(
            Note(paper: preferences.newNotePaper, layer: preferences.newNoteLayer, frame: frame, fontSize: preferences.newNoteFontSize), body: body)
        isHidden = false
        updateWindows()
        if takesFocus { windows[note.id].map(focus) }
        return note.id
    }

    /// A new note from another app: to be seen now, above the window the user is in, which keeps the keyboard.
    @discardableResult
    func present(_ body: RichText, paper: Paper? = nil) -> UUID {
        let id = newNote(body: body, takesFocus: false)
        if let paper { store.update(id) { $0.paper = paper } }
        present(id)
        return id
    }

    /// The same for a note that is there already.
    func present(_ id: UUID) {
        store.update(id) {
            $0.isOpen = true
            $0.isCollapsed = false
        }
        isHidden = false
        windows[id]?.isVisited = true
        updateWindows()
        guard let window = windows[id] else { return }
        window.isPresented = true
        window.updateLevel()
        desktop.show(window)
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
        covered.removeAll { $0.id == id }
        windows[id]?.isVisited = true
        updateWindows()
        windows[id].map(focus)
    }

    /// The keyboard goes to the last one, but all were asked for and stay until the user goes to an app.
    func show(_ ids: [UUID]) {
        ids.forEach { show($0) }
        ids.forEach { windows[$0]?.isVisited = true }
        updateWindows()
    }

    // MARK: Deleting, and back

    /// `window` is the note in which the user asked for it.
    func delete(_ ids: [UUID], from window: NoteWindow? = nil) {
        dismissStrip()
        let strip = window.map { window in
            DeletedStrip(id: window.id, look: window.textView.look, over: window) { [weak self] in self?.undoDelete() }
        }
        let open = Set(ids.filter { store[$0]?.isOpen == true })
        ids.forEach { store.delete($0) }
        // An empty note is gone at once and nothing to miss.
        let deleted = ids.compactMap { id in store[id]?.deleted.map { Deletion(id: id, date: $0, wasOpen: open.contains(id)) } }
        guard !deleted.isEmpty else { return }
        deletions.append(deleted)
        if let strip { show(strip) }
    }

    /// One that was restored or removed meanwhile is no longer what the user deleted then.
    private func isUndoable(_ deletion: Deletion) -> Bool { store[deletion.id]?.deleted == deletion.date }
    var canUndoDelete: Bool { deletions.contains { $0.contains(where: isUndoable) } }

    /// The notes of the last deletion are where they were. The keyboard stays where it is.
    /// `lifts` them above the window the user is in, where the strip was; not from the Library, which is what they look at.
    func undoDelete(lifts: Bool = true) {
        dismissStrip()
        while let last = deletions.popLast() {
            let back = last.filter(isUndoable)
            guard !back.isEmpty else { continue }
            if back.contains(where: \.wasOpen) { isHidden = false }
            for deletion in back { store.restore(deletion.id, isOpen: deletion.wasOpen) }
            // Also one that belongs to an app which is not in front.
            for deletion in back {
                windows[deletion.id]?.isVisited = true
                windows[deletion.id]?.isPresented = lifts
            }
            updateWindows()
            for deletion in back.reversed() { windows[deletion.id].map(desktop.show) }
            return
        }
    }

    private func show(_ strip: DeletedStrip) {
        self.strip = strip
        desktop.show(strip)
        NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested, userInfo: [
            .announcement: L("Note deleted"), .priority: NSAccessibilityPriorityLevel.medium.rawValue,
        ])
        let timer = Timer(timeInterval: DeletedStrip.duration, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.dismissStrip(fades: true) }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        stripEnd = timer
    }

    /// It goes at once when something else takes its place, and `fades` when its time is up.
    func dismissStrip(fades: Bool = false) {
        stripEnd?.invalidate()
        stripEnd = nil
        guard let strip else { return }
        self.strip = nil
        guard fades, desktop.animates() else { return desktop.hide(strip) }
        strip.fadeOut { [desktop] in desktop.hide(strip) }
    }

    func togglePeek() { isPeeking ? endPeek() : beginPeek() }

    private func beginPeek() {
        guard !windows.isEmpty else { return }
        // One that a reminder lifted is not on the normal level now, but was covered before.
        covered = coveredNotes() + coveredBeforeCall.filter { windows[$0.key]?.reminders.isCalling == true }.map { ($0.key, $0.value) }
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
        dismissStrip()
        windows.values.forEach { $0.isPresented = false }
        // The keyboard goes back to where it was before Peek: a note, or another app.
        closeForms(returnsFocus: !peekTookFocus)
        if peekTookFocus, let focused = windows.values.first(where: \.isFocused) {
            // A panel gives up the keyboard only by leaving the screen for a moment.
            hide(focused)
        }
        peekTookFocus = false
        updateWindows()
        // A note that is due stays in front, and goes back when it has its answer.
        for note in covered where windows[note.id]?.reminders.isCalling == true { coveredBeforeCall[note.id] = note.by }
        coverAgain(covered.filter { windows[$0.id]?.reminders.isCalling != true })
        covered = []
    }

    /// A window that comes down to the normal level lands in front of the windows there, so Peek has to remember more than
    /// the level (ADR 0003).
    // shortcut: a note in another space is not in the list and comes back in front of its neighbours there. Peek does not
    // show it either; look again if Peek ever reaches other spaces.
    private func coveredNotes() -> [(id: UUID, by: [Int])] {
        let order = desktop.normalWindows()
        return windows.compactMap { id, window -> (id: UUID, by: [Int])? in
            guard window.isShown, window.note?.layer == .normal,
                  let place = order.firstIndex(of: desktop.number(window)), place > 0 else { return nil }
            return (id, order[..<place].reversed())
        }.sorted { $0.by.count < $1.by.count }
    }

    /// Front note first, because it may be the window that covers the next one.
    private func coverAgain(_ covered: [(id: UUID, by: [Int])]) {
        guard !covered.isEmpty else { return }
        let normal = windows.values.filter { $0.isShown && $0.note?.layer == .normal }
        let present = Set(desktop.normalWindows() + normal.map(desktop.number))
        for (id, by) in covered {
            // A window that went away meanwhile was behind the next one in the list.
            guard let window = windows[id], normal.contains(window), !window.isFocused,
                  let front = by.first(where: present.contains) else { continue }
            desktop.putBehind(window, front)
        }
    }

    private func closeForms(returnsFocus: Bool) {
        guard let window = windows.values.first(where: { $0.reminders.panel != nil }) else { return }
        window.reminders.closeForm(returnsFocus: returnsFocus)
        if !returnsFocus { desktop.giveBack() }
    }

    func hideAll() {
        dismissStrip()
        closeForms(returnsFocus: false)
        isPeeking = false
        peekTookFocus = false
        isHidden = true
        windows.values.forEach {
            $0.isPresented = false
            $0.reminders.isSummoned = false
        }
        updateWindows()
    }

    func showAll() {
        isHidden = false
        updateWindows()
    }

    /// Newest note first, by creation: tidying again after some writing leaves every note where it is.
    func tidyUp() {
        let locked = store.notes.filter(\.isLocked).compactMap { windows[$0.id]?.frame }
        arrange(newestFirst.filter { !$0.isLocked }) { Placement.tidy($0, on: $1, avoiding: locked) }
    }

    /// Every open note, also a locked one, wherever it is, in columns on the screen with the pointer (F-27).
    func gather() { arrange(newestFirst, on: screen(at: desktop.pointer())) { Placement.tidy($0, on: $1) } }

    private var newestFirst: [Note] { store.notes.sorted { ($0.created, $0.id.uuidString) > ($1.created, $1.id.uuidString) } }

    /// Newest edit on top.
    func stack() { arrange(store.notes.filter { !$0.isLocked }) { Placement.stack($0, on: $1) } }

    /// Each note stays on its screen unless there is a `target` for all.
    private func arrange(_ notes: [Note], on target: CGRect? = nil, _ layOut: ([CGSize], CGRect) -> [CGRect]) {
        showAll()
        animatesPlacing = true
        defer { animatesPlacing = false }
        let screens = desktop.screens()
        let groups = Dictionary(grouping: notes.compactMap { windows[$0.id] }.filter(\.isShown)) { window in
            screens.firstIndex(of: target ?? screen(at: CGPoint(x: window.frame.midX, y: window.frame.midY)) ?? .null) ?? 0
        }
        for (index, group) in groups where screens.indices.contains(index) {
            for (window, frame) in zip(group, layOut(group.map(\.frame.size), screens[index])).reversed() {
                store.update(window.id) { note in
                    // The home frame is the expanded one, hanging from the same top edge.
                    let height = note.isCollapsed ? note.frame.height : frame.height
                    note.frame = CGRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height)
                }
                if target == nil { desktop.show(window) } else { desktop.gather(window) }
            }
        }
    }

    /// A reminder is due: the note opens and comes in front of every window, also while the notes are hidden. The
    /// keyboard stays with the app the user is in.
    func summon(_ id: UUID) {
        if !isPeeking, windows[id]?.reminders.isCalling != true { coveredBeforeCall[id] = coveredNotes().first { $0.id == id }?.by }
        store.update(id) {
            $0.isOpen = true
            $0.isCollapsed = false
        }
        guard let window = windows[id] else { return }
        window.reminders.isCalling = !window.isFocused
        window.reminders.isSummoned = true
        updateWindows()
        desktop.show(window)
        window.reminders.panel.map(desktop.show)
    }

    /// The reminder has its answer: back to where the note rests.
    func dismiss(_ id: UUID) {
        let by = coveredBeforeCall.removeValue(forKey: id)
        guard let window = windows[id] else { return }
        // Where the user has clicked into it, it is in front by their wish.
        let goesBack = window.reminders.isCalling
        window.reminders.isCalling = false
        window.reminders.isSummoned = false
        updateWindows()
        guard goesBack, let by else { return }
        if isPeeking { covered.append((id, by)) } else { coverAgain([(id, by)]) }
    }

    // MARK: - Windows

    private func storeChanged(_ change: NoteStore.Change) {
        // Restored in the Library, for example.
        if let strip, store[strip.id]?.deleted == nil { dismissStrip() }
        switch change {
        case .created(let id), .state(let id):
            guard let note = store[id], note.isOpen, note.deleted == nil else { return closeWindow(id) }
            if let window = windows[id] {
                window.refresh(animated: animatesPlacing)
                // It belongs to another app now, or to none.
                if window.isShown != isWanted(window) { updateWindows() }
            } else {
                windows[id] = NoteWindow(note: note, controller: self)
                updateWindows()
            }
        case .body(let id): windows[id]?.reloadBody(keepsUndo: isSyncing())
        case .removed(let id): closeWindow(id)
        }
    }

    private func closeWindow(_ id: UUID) {
        guard let window = windows.removeValue(forKey: id) else { return }
        // From the Library, for example. The window is gone, so a recording goes to the end of the text.
        if voice.activity(in: id) != nil { voice.stop() }
        window.reminders.closeForm(returnsFocus: false)
        hide(window)
        window.undoManager?.removeAllActions()
        window.delegate = nil
        window.close()
        if windows.isEmpty { isPeeking = false }
    }

    private func hide(_ window: NoteWindow) {
        let hadKeyboard = window.isFocused
        isHiding = true
        desktop.hide(window)
        isHiding = false
        window.isShown = false
        // The pointer may be elsewhere when the note comes back, and nothing would tell it.
        window.noteView.pointerLeft()
        if hadKeyboard { desktop.giveBack() }
    }

    func focus(_ window: NoteWindow) {
        window.wantsKeyboard = true
        desktop.focus(window)
        if window.note?.isCollapsed == false { window.makeFirstResponder(window.textView) }
    }

    /// Whether it should be on the screen now.
    private func isWanted(_ window: NoteWindow) -> Bool {
        if isPeeking || window.reminders.isSummoned { return true }
        guard !isHidden, let app = window.note?.app else { return !isHidden }
        if app == frontApp || window.isFocused || window.isVisited || window.isPresented { return true }
        // Its form or file window is open, or it records or plays: the button that stops the sound is on the note.
        return window.reminders.panel != nil || window.isAsking || voice.activity(in: window.id) != nil
    }

    /// The user went from this note to something else.
    func keyboardLeft(_ window: NoteWindow) {
        window.isVisited = false
        if window.note?.app != nil, !isHiding { updateWindows() }
        onKeyboardLeft?()
    }

    @objc private func frontAppChanged() {
        // Asked instead of taken from the notification: when two come at once, only the last one counts.
        // The same app as before counts too: the user comes back to it from a window of ours.
        guard let app = desktop.frontApp() else { return }
        frontApp = app
        let tied = windows.values.filter { $0.note?.app != nil }
        guard !tied.isEmpty else { return }
        for window in tied where !window.isFocused { (window.isVisited, window.isPresented) = (false, false) }
        updateWindows()
    }

    /// Makes every window as high and as visible as it should be. The last edited note ends up in front.
    private func updateWindows() {
        for note in store.notes.reversed() {
            guard let window = windows[note.id] else { continue }
            let isVisible = isWanted(window)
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

    func frameForNewNote(avoiding others: [CGRect] = []) -> CGRect {
        let screen = screen(at: desktop.pointer()) ?? CGRect(origin: .zero, size: CGSize(width: 1280, height: 800))
        return Placement.newFrame(size: Note.defaultSize, on: screen, avoiding: windows.values.map(\.frame) + others)
    }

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
