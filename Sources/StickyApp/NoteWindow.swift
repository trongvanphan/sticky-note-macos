import AppKit
import StickyCore

/// One note on the screen. Asks the store for every change and draws what the store says.
final class NoteWindow: NSPanel, NSWindowDelegate, KeyboardUser {
    let id: UUID
    let noteView: NoteView
    let store: NoteStore
    private(set) weak var controller: NotesController?
    private(set) lazy var reminders = NoteReminders(window: self)
    var reminderCenter: ReminderCenter? { controller?.reminders }
    var desktop: Desktop? { controller?.desktop }
    /// Has the keyboard.
    private(set) var isFocused = false
    /// The user asked to write here: a click, or a command. AppKit offers the keyboard to any window that can take it when
    /// the app starts, becomes active or closes a window; without this, notes would steal it and jump forward.
    var wantsKeyboard = false
    /// Made by another app and not looked at yet. Lifted until the user has been in it, or puts all notes back.
    var isPresented = false
    /// A file or print window of this note is open. One with an app must not go meanwhile, and has the keyboard afterwards.
    var isAsking = false {
        didSet { if oldValue, !isAsking, let note, note.app != nil, note.deleted == nil, note.isOpen { controller?.show(id) } }
    }
    /// With an app that is not in front, but somebody opened it: it stays until they leave it (F-38).
    var isVisited = false
    /// Ordered in, by the controller.
    var isShown = false
    /// The window follows the store for these; it is not moved again while they stay the same.
    private var placed: (home: CGRect, isCollapsed: Bool, isLocked: Bool)?
    private var isSaving = false
    /// While its menu is open.
    var picker: NSSharingServicePicker?
    private var drag: (mouse: NSPoint, origin: NSPoint, hasMoved: Bool)?

    var note: Note? { store[id] }
    var textView: NoteTextView { noteView.textView }

    init(note: Note, controller: NotesController) {
        id = note.id
        store = controller.store
        self.controller = controller
        let store = controller.store
        noteView = NoteView(
            look: NoteLook(), imageURL: { store.imageURL($0) },
            addImage: { data in
                do { return try store.addImage(data) } catch { store.onError?(error); return nil }
            },
            addFile: { file in
                do { return try store.addFile(file) } catch { store.onError?(error); return nil }
            })
        super.init(contentRect: CGRect(origin: note.frame.origin, size: note.frame.size),
                   styleMask: [.borderless, .resizable, .nonactivatingPanel], backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        // "Hide" in the app menu is for the Library. Notes have Hide All.
        canHide = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
        tabbingMode = .disallowed
        isExcludedFromWindowsMenu = true
        acceptsMouseMovedEvents = true
        // Another app is active nearly always.
        allowsToolTipsWhenApplicationIsInactive = true
        contentView = noteView
        delegate = self
        initialFirstResponder = textView

        noteView.header.mover = self
        connectButtons()
        textView.onEscape = { [weak self] in self?.controller?.endPeek() }
        textView.onKeyboardRequest = { [weak self] in
            guard let self, !isFocused else { return }
            self.controller?.focus(self)
        }
        textView.pastesPlain = { [weak controller] in controller?.preferences.pastesPlain ?? false }
        textView.onOpenFile = { [weak self] in self?.openAttachment($0) }
        textView.onOpenNote = { [weak self] in self?.openNote($0) }
        textView.isCommand = { [weak controller] event in
            controller.map { NoteShortcuts.isChanged(to: event, $0.preferences) } ?? false
        }
        textView.onDeleteNote = { [weak self] in if self?.deletesWithStandardKeys == true { self?.deleteNote(nil) } }
        noteView.onAppearanceChange = { [weak self] in self?.refresh() }
        refresh()
        textView.load(store.body(of: id))
        summarize()
        textView.onChange = { [weak self] in
            self?.save()
            self?.reminders.textChanged()
        }
    }

    override var canBecomeKey: Bool { isFocused || wantsKeyboard }
    static func asksForKeyboard(_ event: NSEvent) -> Bool {
        // With Control it is a right click, which opens a menu and leaves the keyboard where it is.
        event.type == .leftMouseDown && !event.modifierFlags.contains(.control)
    }
    override func sendEvent(_ event: NSEvent) {
        // Answering a reminder leaves the keyboard where it is.
        let asks = Self.asksForKeyboard(event) && !noteView.isFooter(at: event.locationInWindow)
        if asks { wantsKeyboard = true }
        super.sendEvent(event)
        // Else the note would accept the keyboard later, when AppKit offers it and the user is elsewhere.
        if asks, !isFocused { wantsKeyboard = false }
    }
    override var canBecomeMain: Bool { false }
    /// Notes go where the user or `Placement` puts them.
    override func constrainFrameRect(_ frame: NSRect, to screen: NSScreen?) -> NSRect { frame }

    // MARK: - From the store to the screen

    /// Draws the note as the store has it now.
    func refresh(animated: Bool = false) {
        guard let note, let controller else { return }
        noteView.backdrop.show(note.picture.map(store.imageURL), filling: note.frame.size)
        noteView.header.isLocked = note.isLocked
        noteView.header.app = note.app
        if textView.isEditable == note.isLocked { textView.isEditable = !note.isLocked }
        noteView.apply(NoteLook(
            paper: note.paper, isDark: noteView.effectiveAppearance.isDark, isTranslucent: note.isTranslucent && note.picture == nil, pattern: note.pattern, design: controller.preferences.textDesign, fontSize: note.fontSize), layer: note.layer)
        updateLevel()
        if placed?.home != note.frame || placed?.isCollapsed != note.isCollapsed || placed?.isLocked != note.isLocked {
            place(animated: animated || placed.map { $0.isCollapsed != note.isCollapsed } ?? false)
        }
        reminders.refresh()
        invalidateShadow()
    }

    /// The text was changed by something other than this window. With `keepsUndo`, as an edit in it.
    func reloadBody(keepsUndo: Bool = false) {
        guard !isSaving else { return }
        let body = store.body(of: id)
        guard body != textView.content else { return }
        if !keepsUndo || !textView.absorb(body) { textView.load(body) }
        reminders.textReplaced()
        summarize()
    }

    private func save() {
        isSaving = true
        store.setBody(textView.content, of: id)
        isSaving = false
        summarize()
    }

    private func summarize() {
        noteView.updateSummary()
        let name = noteView.title.isEmpty ? L("Empty Note") : noteView.title
        if title != name { title = name }
    }

    // MARK: - Place

    /// Puts the window where the home frame says, on a screen that exists.
    func place(animated: Bool = false) {
        guard let note, let controller else { return }
        let wasCollapsed = placed?.isCollapsed
        placed = (note.frame, note.isCollapsed, note.isLocked)
        let whole = Placement.place(note.frame, on: controller.desktop.screens())
        let height = note.isCollapsed ? Metrics.headerHeight : whole.height
        let target = CGRect(x: whole.minX, y: whole.maxY - height, width: whole.width, height: height)
        minSize = NSSize(width: Metrics.minimumSize.width, height: note.isCollapsed ? height : Metrics.minimumSize.height)
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: note.isCollapsed ? height : .greatestFiniteMagnitude)
        // The edges of a locked note cannot be dragged.
        if note.isLocked { (minSize, maxSize) = (target.size, target.size) }
        noteView.isCollapsed = note.isCollapsed
        noteView.scrollView.isHidden = false

        // Typing into text that nobody can see would be a trap.
        if note.isCollapsed, firstResponder === textView { makeFirstResponder(nil) }
        if !note.isCollapsed, wasCollapsed == true { makeFirstResponder(textView) }

        guard target != frame else { return finishPlacing() }
        guard animated, controller.desktop.animates(), isShown else {
            setFrame(target, display: true)
            return finishPlacing()
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Metrics.animation
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().setFrame(target, display: true)
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.finishPlacing() }
        }
    }

    private func finishPlacing() {
        // Out of reach for the keyboard and VoiceOver too.
        noteView.scrollView.isHidden = note?.isCollapsed ?? false
        invalidateShadow()
    }

    /// The user moved or resized the note: this is its home now.
    private func saveFrame() {
        guard let note, let controller else { return }
        if note.isLocked { return place() }
        var home = frame
        if note.isCollapsed {
            home.size.height = note.frame.height
            home.origin.y = frame.maxY - home.height
        }
        home = Placement.place(home, on: controller.desktop.screens())
        store.update(id) { $0.frame = home }
        // Also when the store saw no change: a note dragged off the screen may come back to the place it had.
        place()
    }

    func windowDidEndLiveResize(_ notification: Notification) { saveFrame() }

    // MARK: - Layer and focus (ADR 0003)

    static let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)

    /// `nil` when the note is gone.
    var presence: Presence? {
        guard let note else { return nil }
        return Presence(
            layer: note.layer, app: note.app,
            frontApp: controller?.frontApp, isPeeking: controller?.isPeeking == true, isHidden: controller?.isHidden == true,
            isFocused: isFocused, isVisited: isVisited, isPresented: isPresented,
            isCalling: reminders.isCalling, isSummoned: reminders.isSummoned, hasForm: reminders.panel != nil,
            isAsking: isAsking, hasSound: controller?.voice.activity(in: id) != nil)
    }

    func updateLevel() {
        guard let presence else { return }
        let target: NSWindow.Level = switch presence.height {
        case .desktop: Self.desktopLevel
        case .normal: .normal
        case .floating: .floating
        }
        if level != target { level = target }
        // With "auxiliary" a lifted note can be seen beside an app that fills the screen.
        let spaces: NSWindow.CollectionBehavior = switch presence.spaces {
        case .desktop: [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        case .normal: [.managed, .participatesInCycle, .fullScreenAuxiliary]
        case .floating: [.canJoinAllSpaces, .ignoresCycle, .fullScreenAuxiliary]
        }
        if collectionBehavior != spaces { collectionBehavior = spaces }
    }

    override func becomeKey() {
        super.becomeKey()
        keyboardCame()
    }

    override func resignKey() {
        super.resignKey()
        keyboardLeft()
    }

    func keyboardCame() {
        isFocused = true
        reminders.isCalling = false
        // Lowered only later, it would land in front of the app the user went to (see `Presence.height`).
        if note?.layer == .normal { isPresented = false }
        noteView.isFocused = true
        reminders.refresh()
        updateLevel()
        // It is not lifted, and AppKit may leave a window of an inactive app behind the one the user is in.
        if note?.layer == .normal { controller?.desktop.show(self) }
    }

    func keyboardLeft() {
        isFocused = false
        wantsKeyboard = false
        isPresented = false
        noteView.isFocused = false
        reminders.refresh()
        updateLevel()
        controller?.keyboardLeft(self)
    }

    /// The menu has Command-Delete for the whole note. Where text is edited, also in the find bar, it is the system's own
    /// command; the note's text view decides when that means the note.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if flags == .command, event.keyCode == 51, deletesWithStandardKeys, let text = firstResponder as? NSTextView {
            text.deleteToBeginningOfLine(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    /// The user may have given the command other keys, or these keys to another command (F-46).
    var deletesWithStandardKeys: Bool { controller.map { NoteShortcuts.deletesWithStandardKeys($0.preferences) } ?? true }

    /// Escape in a collapsed note, where the text does not have the keyboard.
    override func cancelOperation(_ sender: Any?) { controller?.endPeek() }
}

// MARK: - Moving

extension NoteWindow: NoteMover {
    func beginMove(at mouse: NSPoint) { if note?.isLocked == false { drag = (mouse, frame.origin, false) } }

    func move(to mouse: NSPoint, snaps: Bool) {
        guard var drag, let controller else { return }
        let offset = NSPoint(x: mouse.x - drag.mouse.x, y: mouse.y - drag.mouse.y)
        // A double-click with an unsteady hand is not a move.
        guard drag.hasMoved || hypot(offset.x, offset.y) >= 3 else { return }
        drag.hasMoved = true
        self.drag = drag
        var target = frame
        target.origin = NSPoint(x: (drag.origin.x + offset.x).rounded(), y: (drag.origin.y + offset.y).rounded())
        if snaps, let screen = controller.screen(at: mouse) {
            target.origin = Placement.snap(target, to: controller.frames(except: self), in: screen)
        }
        setFrameOrigin(target.origin)
    }

    func endMove() {
        if drag?.hasMoved == true { saveFrame() }
        drag = nil
    }
}

// MARK: - Commands

extension NoteWindow: NoteActions {
    func toggleBold(_ sender: Any?) { textView.toggle(.bold) }
    func toggleItalic(_ sender: Any?) { textView.toggle(.italic) }
    func toggleUnderline(_ sender: Any?) { textView.toggle(.underline) }
    func toggleStrikethrough(_ sender: Any?) { textView.toggle(.strikethrough) }
    func toggleHighlight(_ sender: Any?) { textView.toggle(.highlight) }
    func toggleBullets(_ sender: Any?) { textView.toggleList(.bullet) }
    func toggleChecklist(_ sender: Any?) { textView.toggleList(.todo) }
    func toggleDone(_ sender: Any?) { textView.toggleDone() }
    func makeTextBigger(_ sender: Any?) { setFontSize { $0 + 1 } }
    func makeTextSmaller(_ sender: Any?) { setFontSize { $0 - 1 } }
    func resetTextSize(_ sender: Any?) { setFontSize { [size = controller?.preferences.newNoteFontSize] _ in size ?? Note.defaultFontSize } }

    private func setFontSize(_ change: (CGFloat) -> CGFloat) {
        guard let note else { return }
        let size = min(max(change(note.fontSize), Note.fontSizes.lowerBound), Note.fontSizes.upperBound)
        store.update(id) { $0.fontSize = size }
    }

    func choosePaper(_ sender: NSMenuItem) {
        guard Paper.allCases.indices.contains(sender.tag) else { return }
        store.update(id) { $0.paper = Paper.allCases[sender.tag] }
    }
    func chooseLayer(_ sender: NSMenuItem) {
        guard Layer.allCases.indices.contains(sender.tag) else { return }
        store.update(id) { $0.layer = Layer.allCases[sender.tag] }
    }
    func choosePattern(_ sender: NSMenuItem) {
        let all = PaperPattern.allCases
        store.update(id) { $0.pattern = all.indices.contains(sender.tag) ? all[sender.tag] : nil }
    }
    func choosePicture(_ sender: Any?) {
        isAsking = true
        PicturePanel.ask(for: id, in: store) { [weak self] in self?.isAsking = false }
    }
    func removePicture(_ sender: Any?) { store.update(id) { $0.picture = nil } }
    func toggleTranslucent(_ sender: Any?) { store.update(id) { $0.isTranslucent.toggle() } }
    func toggleLocked(_ sender: Any?) {
        drag = nil
        // A recording still has to get into the text.
        if controller?.voice.isRecording(in: id) == true { controller?.voice.stop() }
        // What an input method still has on the line belongs to the text that is locked.
        textView.commitComposition()
        store.update(id) { $0.isLocked.toggle() }
    }
    func toggleCollapsed(_ sender: Any?) {
        drag = nil
        textView.commitComposition()
        store.update(id) { $0.isCollapsed.toggle() }
    }
    func closeNote(_ sender: Any?) {
        // Before: with a recording in it, the note is not empty.
        if controller?.voice.activity(in: id) != nil { controller?.voice.stop() }
        textView.commitComposition()
        // Whoever closes a note that is calling has seen it. Else it would come back at every launch.
        reminders.finish()
        store.close(id)
    }
    /// Before the note goes: a recording and what an input method still has belong to the text.
    func finishText() {
        if controller?.voice.activity(in: id) != nil { controller?.voice.stop() }
        textView.commitComposition()
    }
    func deleteNote(_ sender: Any?) {
        // Command-Delete comes here without asking the menu.
        guard note?.isLocked == false else { return NSSound.beep() }
        finishText()
        if let controller { controller.delete([id], from: self) } else { store.delete(id) }
    }

    func printNote(_ sender: Any?) {
        isAsking = true
        printer.askAndPrint()
        isAsking = false
    }
    func exportNoteAsPDF(_ sender: Any?) {
        isAsking = true
        printer.askAndExport { [weak self] in self?.isAsking = false }
    }
    var printer: NotePrinter {
        textView.commitComposition()
        let store = store
        return NotePrinter(note: note ?? Note(), body: textView.content, title: store.title(of: id),
                           design: textView.look.design) { store.imageURL($0) }
    }

    private static let refusedWhenLocked: Set<Selector> = [
        #selector(toggleBold), #selector(toggleItalic), #selector(toggleUnderline), #selector(toggleStrikethrough),
        #selector(toggleHighlight), #selector(toggleBullets), #selector(toggleChecklist), #selector(toggleDone),
        #selector(deleteNote), #selector(insertTable), #selector(attachFile), #selector(recordVoice), Selector(("undo:")), Selector(("redo:")),
    ]

    override func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let note else { return false }
        func tick(_ on: Bool) { item.state = on ? .on : .off }
        let line = textView.currentLine.kind
        if note.isLocked, let action = item.action, Self.refusedWhenLocked.contains(action) { return false }
        switch item.action {
        case #selector(toggleBold): tick(textView.currentStyle.contains(.bold))
        case #selector(toggleItalic): tick(textView.currentStyle.contains(.italic))
        case #selector(toggleUnderline): tick(textView.currentStyle.contains(.underline))
        case #selector(toggleStrikethrough): tick(textView.currentStyle.contains(.strikethrough))
        case #selector(toggleHighlight): tick(textView.currentStyle.contains(.highlight))
        case #selector(toggleBullets): tick(line == .bullet)
        case #selector(toggleChecklist): tick(line == .todo || line == .done)
        case #selector(toggleDone):
            tick(line == .done)
            return !note.isCollapsed && (line == .todo || line == .done)
        case #selector(makeTextBigger): return note.fontSize < Note.fontSizes.upperBound
        case #selector(makeTextSmaller): return note.fontSize > Note.fontSizes.lowerBound
        case #selector(choosePaper): tick(Paper.allCases.firstIndex(of: note.paper) == item.tag); return true
        case #selector(chooseLayer): tick(Layer.allCases.firstIndex(of: note.layer) == item.tag); return true
        case #selector(recordVoice):
            tick(controller?.voice.isRecording(in: id) == true)
            return controller?.voice.system.isAvailable() == true && !note.isCollapsed
        case #selector(printNote), #selector(exportNoteAsPDF), #selector(shareNote), #selector(shareNoteAsPDF): return !textView.string.isEmpty
        case #selector(choosePattern):
            tick((note.pattern.flatMap(PaperPattern.allCases.firstIndex) ?? -1) == item.tag)
            // There the lines are not drawn.
            return note.picture == nil
        case #selector(chooseApp), #selector(copyNoteLink): return true
        case #selector(choosePicture): return true
        case #selector(removePicture): return note.picture != nil
        case #selector(toggleTranslucent):
            tick(note.isTranslucent)
            // A picture is never see-through.
            return note.picture == nil
        case #selector(toggleLocked): tick(note.isLocked); return true
        case #selector(deleteNote): return true
        case #selector(toggleCollapsed): tick(note.isCollapsed); return true
        case #selector(remindMe): return true
        case #selector(finishReminder), #selector(snoozeReminder): return reminders.isDue
        case #selector(removeReminder): return note.reminder != nil
        default: return super.validateMenuItem(item)
        }
        return !note.isCollapsed
    }
}
