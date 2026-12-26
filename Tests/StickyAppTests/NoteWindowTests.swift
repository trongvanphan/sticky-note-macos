import AppKit
import StickyCore
import Testing
@testable import StickyApp

@MainActor @Suite struct NoteWindowTests {
    let desk: TestDesk
    init() throws { desk = try TestDesk() }
    private let desktopLevel = Int(CGWindowLevelForKey(.desktopIconWindow)) + 1

    // MARK: Layers (F-02)

    @Test func eachLayerHasItsLevelAndSpaces() throws {
        let window = try desk.note()
        #expect(window.level.rawValue == desktopLevel)
        #expect(window.collectionBehavior.isSuperset(of: [.canJoinAllSpaces, .stationary]))
        desk.store.update(window.id) { $0.layer = .normal }
        #expect(window.level == .normal)
        #expect(!window.collectionBehavior.contains(.canJoinAllSpaces))
        desk.store.update(window.id) { $0.layer = .floating }
        #expect(window.level == .floating)
        #expect(window.collectionBehavior.isSuperset(of: [.canJoinAllSpaces, .fullScreenAuxiliary]))
    }

    @Test func aFocusedNoteIsLiftedAndGoesBack() throws {
        let window = try desk.note()
        desk.click(window)
        #expect(window.level == .floating)
        #expect(window.noteView.header.showsControls)
        desk.clickElsewhere()
        #expect(window.level.rawValue == desktopLevel)
        #expect(!window.noteView.header.showsControls)
    }

    @Test func aNoteTakesTheKeyboardWithoutActivatingTheApp() throws {
        let window = try desk.note()
        #expect(!window.canBecomeKey, "AppKit offers the keyboard at launch; a note must not take it")
        desk.click(window)
        #expect(window.canBecomeKey)
        desk.clickElsewhere()
        #expect(!window.canBecomeKey)
        #expect(window.styleMask.isSuperset(of: [.nonactivatingPanel, .resizable]))
        #expect(!window.hidesOnDeactivate)
        #expect(!window.isReleasedWhenClosed)
    }

    @Test func aNormalNoteStaysOnItsLevelWhileItIsEdited() throws {
        let window = try desk.note(layer: .normal)
        desk.click(window)
        #expect(window.isFocused && window.level == .normal, "lowering it afterwards would put it in front of the other app")
    }

    @Test func onlyThePrimaryClickAsksForTheKeyboard() throws {
        func click(_ type: NSEvent.EventType, _ flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(with: type, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                                            context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        }
        #expect(NoteWindow.asksForKeyboard(try click(.leftMouseDown)))
        #expect(!NoteWindow.asksForKeyboard(try click(.rightMouseDown)))
        #expect(!NoteWindow.asksForKeyboard(try click(.otherMouseDown)))
        #expect(!NoteWindow.asksForKeyboard(try click(.leftMouseDown, .control)), "this is a right click")
    }

    @Test func voiceOverGivesTheTextTheKeyboard() throws {
        let one = try desk.note("một"), two = try desk.note("hai")
        one.textView.setAccessibilityFocused(true)
        #expect(one.isFocused && one.firstResponder === one.textView)
        #expect(two.textView.accessibilityPerformPress())
        #expect(two.isFocused && !one.isFocused)
    }

    @Test func aRestingNoteActsOnTheFirstClickAndSaysWhatItsButtonsDo() throws {
        let window = try desk.note("☐ a")
        let header = window.noteView.header
        for view in [header, header.closeButton, header.moreButton, window.textView] as [NSView] {
            #expect(view.acceptsFirstMouse(for: nil))
        }
        #expect(window.allowsToolTipsWhenApplicationIsInactive)
    }

    // MARK: Moving (F-03, F-04)

    @Test func aNoteDraggedOffTheScreenComesBackToTheSamePlace() throws {
        let window = try desk.note(at: CGRect(x: 0, y: 300, width: 260, height: 240))
        window.beginMove(at: CGPoint(x: 100, y: 530))
        window.move(to: CGPoint(x: -140, y: 530), snaps: false)
        #expect(window.frame.minX == -240)
        window.endMove()
        #expect(window.frame == CGRect(x: 0, y: 300, width: 260, height: 240))
    }

    @Test func draggingSnapsUnlessCommandIsHeld() throws {
        let window = try desk.note(at: CGRect(x: 300, y: 300, width: 260, height: 240))
        window.beginMove(at: CGPoint(x: 400, y: 530))
        // Five points from the left edge of the screen.
        window.move(to: CGPoint(x: 105, y: 470), snaps: true)
        #expect(window.frame.origin == CGPoint(x: 0, y: 240))
        window.move(to: CGPoint(x: 105, y: 470), snaps: false)
        #expect(window.frame.origin == CGPoint(x: 5, y: 240))
        #expect(window.note?.frame.origin == CGPoint(x: 300, y: 300), "home changes when the note is let go")
        window.endMove()
        #expect(window.note?.frame == CGRect(x: 5, y: 240, width: 260, height: 240))
    }

    @Test func anUnsteadyClickDoesNotMoveTheNote() throws {
        let window = try desk.note()
        window.beginMove(at: CGPoint(x: 400, y: 530))
        window.move(to: CGPoint(x: 401, y: 531), snaps: true)
        window.endMove()
        #expect(window.frame.origin == CGPoint(x: 300, y: 300))
    }

    @Test func aNoteComesBackWithItsDisplay() throws {
        desk.screens = [TestDesk.main, TestDesk.second]
        let home = CGRect(x: 2000, y: 400, width: 300, height: 200)
        let window = try desk.note(at: home)
        #expect(window.frame == home)
        desk.screens = [TestDesk.main]
        desk.notes.screensChanged()
        #expect(TestDesk.main.contains(window.frame))
        #expect(window.note?.frame == home)
        desk.screens = [TestDesk.main, TestDesk.second]
        desk.notes.screensChanged()
        #expect(window.frame == home)
    }

    @Test func aResizeByTheUserIsKept() throws {
        let window = try desk.note()
        window.setFrame(CGRect(x: 300, y: 250, width: 320, height: 290), display: false)
        window.windowDidEndLiveResize(Notification(name: NSWindow.didEndLiveResizeNotification))
        #expect(window.note?.frame == CGRect(x: 300, y: 250, width: 320, height: 290))
        #expect(window.minSize == NSSize(width: 160, height: 90))
    }

    // MARK: Collapse (F-05)

    @Test func collapsingKeepsTheTopEdgeAndTheExpandedHome() throws {
        let window = try desk.note("☐ Mua đồ\nsữa", at: CGRect(x: 300, y: 300, width: 260, height: 240))
        desk.click(window)
        window.makeFirstResponder(window.textView)
        window.toggleCollapsed(nil)
        #expect(window.frame == CGRect(x: 300, y: 512, width: 260, height: 28))
        #expect(window.note?.frame == CGRect(x: 300, y: 300, width: 260, height: 240))
        #expect(window.noteView.header.text == "Mua đồ")
        #expect(window.firstResponder !== window.textView, "nobody types into text they cannot see")

        // Moved while collapsed: the home hangs from the new top edge.
        window.beginMove(at: CGPoint(x: 400, y: 520))
        window.move(to: CGPoint(x: 500, y: 420), snaps: false)
        window.endMove()
        #expect(window.frame == CGRect(x: 400, y: 412, width: 260, height: 28))
        #expect(window.note?.frame == CGRect(x: 400, y: 200, width: 260, height: 240))

        window.toggleCollapsed(nil)
        #expect(window.frame == CGRect(x: 400, y: 200, width: 260, height: 240))
        #expect(window.noteView.header.text == "0/1")
        #expect(window.firstResponder === window.textView)
    }

    // MARK: Header and menus

    @Test func theCountFollowsTheChecklist() throws {
        let window = try desk.note("☐ a\n☑ b\n☐ c")
        #expect(window.noteView.header.text == "1/3")
        window.textView.selectAll(nil)
        window.textView.type("x")
        #expect(window.noteView.header.text == "")
        #expect(window.title == "x")
    }

    @Test func everyControlHasALabel() throws {
        let header = try desk.note().noteView.header
        for button in [header.closeButton, header.paperButton, header.layerButton, header.moreButton] {
            #expect(button.accessibilityLabel()?.isEmpty == false)
            #expect(button.image != nil)
            #expect(button.action != nil)
        }
    }

    @Test func menusShowAndChangeTheState() throws {
        let window = try desk.note("☑ a")
        let papers = window.paperMenu().items.filter { $0.action == #selector(NoteWindow.choosePaper) }
        #expect(papers.count == 8)
        #expect(window.validateMenuItem(papers[0]) && papers[0].state == .on)
        window.choosePaper(papers[4])
        #expect(window.note?.paper == .sky)
        window.chooseLayer(window.layerMenu().items[2])
        #expect(window.note?.layer == .floating)
        let more = window.moreMenu()
        let collapse = try #require(more.items.first { $0.action == #selector(NoteWindow.toggleCollapsed) })
        let done = try #require(more.items.first { $0.action == #selector(NoteWindow.toggleDone) })
        #expect(window.validateMenuItem(done) && done.state == .on)
        window.toggleCollapsed(nil)
        #expect(window.validateMenuItem(collapse) && collapse.state == .on)
        #expect(!window.validateMenuItem(done), "no text commands without visible text")
    }

    @Test func textSizeStaysInItsRange() throws {
        let window = try desk.note()
        for _ in 0..<30 { window.makeTextBigger(nil) }
        #expect(window.note?.fontSize == 28)
        for _ in 0..<30 { window.makeTextSmaller(nil) }
        #expect(window.note?.fontSize == 11)
        window.resetTextSize(nil)
        #expect(window.note?.fontSize == 14)
        #expect(window.textView.look.fontSize == 14)
    }

    @Test func newNotesHaveTheChosenTextSizeAndOthersKeepTheirs() throws {
        let old = try desk.note("cũ")
        desk.preferences.newNoteFontSize = 18
        let new = try desk.window(desk.notes.newNote(takesFocus: false))
        #expect(new.note?.fontSize == 18 && new.textView.look.fontSize == 18)
        #expect(old.note?.fontSize == 14)
        new.makeTextBigger(nil)
        new.resetTextSize(nil)
        #expect(new.note?.fontSize == 18, "the normal size is the one the user chose")
        desk.preferences.newNoteFontSize = 500
        #expect(desk.preferences.newNoteFontSize == 28)
    }

    /// Other apps scroll to the top (research of 26 December 2026).
    @Test(arguments: ["size", "design", "paper", "width"]) func theLineBeingReadStaysWhereItIs(_ change: String) throws {
        let long = " một câu đủ dài để phải xuống dòng khi tờ giấy hẹp lại và gọn hơn"
        let window = try desk.note((1...80).map { "dòng \($0)" + long }.joined(separator: "\n"))
        window.noteView.layoutSubtreeIfNeeded()
        let text = window.textView, layout = try #require(text.layoutManager), container = try #require(text.textContainer)
        layout.ensureLayout(for: container)
        text.sizeToFit()
        text.setSelectedRange(NSRange(location: 0, length: 0))
        func topLine() -> String {
            layout.ensureLayout(for: container)
            let point = NSPoint(x: 10, y: text.visibleRect.minY - text.textContainerOrigin.y + 8)
            let index = layout.characterIndexForGlyph(at: layout.glyphIndex(for: point, in: container))
            let line = (text.string as NSString).lineRange(for: NSRange(location: index, length: 0))
            return String((text.string as NSString).substring(with: line).prefix(7))
        }
        text.scroll(NSPoint(x: 0, y: text.frame.height / 2))
        #expect(topLine() == "dòng 41")
        switch change {
        case "size": for _ in 0..<5 { window.makeTextBigger(nil) }
        case "design": desk.preferences.textDesign = .serif
        case "paper": desk.store.update(window.id) { $0.paper = .sky }
        default: window.setFrame(NSRect(x: 300, y: 300, width: 460, height: 240), display: true)
        }
        window.noteView.layoutSubtreeIfNeeded()
        #expect(topLine() == "dòng 41")
    }

    // MARK: Command-Delete

    private func commandDelete(_ window: NoteWindow) throws {
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0, context: nil,
            characters: "\u{7F}", charactersIgnoringModifiers: "\u{7F}", isARepeat: false, keyCode: 51))
        _ = window.performKeyEquivalent(with: event)
    }

    @Test func commandDeleteDeletesTheLineOrAtTheStartTheNote() throws {
        let window = try desk.note("một\nhai")
        window.makeFirstResponder(window.textView)
        let id = window.id
        try commandDelete(window)
        #expect(window.textView.string == "một\n")
        window.textView.setSelectedRange(NSRange(location: 0, length: 0))
        try commandDelete(window)
        #expect(desk.store[id]?.deleted != nil)
        #expect(desk.notes.window(for: id) == nil)
    }

    @Test func commandDeleteInTheFindBarLeavesTheNoteAlone() throws {
        let window = try desk.note("một")
        let field = NSTextView(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
        window.noteView.addSubview(field)
        field.string = "tìm"
        window.makeFirstResponder(field)
        try commandDelete(window)
        #expect(field.string.isEmpty)
        #expect(window.note?.deleted == nil)
        #expect(window.textView.string == "một")
    }
}
