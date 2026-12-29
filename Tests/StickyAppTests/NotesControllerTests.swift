import AppKit
import StickyCore
import Testing
@testable import StickyApp

@MainActor @Suite struct NotesControllerTests {
    let desk: TestDesk
    init() throws { desk = try TestDesk() }
    private let desktopLevel = Int(CGWindowLevelForKey(.desktopIconWindow)) + 1

    // MARK: New, show, close (F-01, F-08)

    @Test func aNewNoteOpensOnThePointersScreenWithTheCursorInIt() throws {
        desk.screens = [TestDesk.main, TestDesk.second]
        desk.pointer = CGPoint(x: 2000, y: 500)
        desk.preferences.newNotePaper = .mint
        let first = try desk.window(desk.notes.newNote()), second = try desk.window(desk.notes.newNote())
        #expect(TestDesk.second.contains(first.frame))
        #expect(first.frame.origin != second.frame.origin)
        #expect(second.isFocused && !first.isFocused)
        #expect(second.firstResponder === second.textView)
        #expect(second.level == .floating)
        #expect(second.note?.paper == .mint)
    }

    @Test func aNoteToReadLeavesTheKeyboardAlone() throws {
        let window = try desk.window(desk.notes.newNote(body: RichText("Chào"), takesFocus: false))
        #expect(!window.isFocused)
        #expect(desk.isVisible(window))
        #expect(window.level.rawValue == desktopLevel)
    }

    @Test func startOpensOnlyOpenNotes() throws {
        let open = desk.store.create(Note(), body: RichText("mở"))
        let closed = desk.store.create(Note(isOpen: false), body: RichText("đóng"))
        let second = NotesController(store: desk.store, preferences: desk.preferences, desktop: desk.notes.desktop)
        second.start()
        #expect(second.window(for: open.id)?.textView.string == "mở")
        #expect(second.window(for: closed.id) == nil)
    }

    @Test func closingKeepsANoteWithTextAndRemovesAnEmptyOne() throws {
        let kept = try desk.note("giữ").id, empty = desk.notes.newNote()
        try desk.window(kept).closeNote(nil)
        try desk.window(empty).closeNote(nil)
        #expect(desk.notes.window(for: kept) == nil)
        #expect(desk.store[kept]?.isOpen == false)
        #expect(desk.store[empty] == nil)
        desk.notes.show(kept)
        #expect(try desk.window(kept).textView.string == "giữ")
        #expect(try desk.window(kept).isFocused)
    }

    @Test func showingADeletedNoteRestoresIt() throws {
        let window = try desk.note("xóa nhầm")
        let id = window.id
        window.deleteNote(nil)
        #expect(desk.notes.window(for: id) == nil)
        desk.notes.show(id)
        #expect(desk.store[id]?.deleted == nil)
        #expect(try desk.window(id).isFocused)
    }

    @Test func aClosedNoteFreesItsWindowAndText() async throws {
        weak var window: NoteWindow?
        weak var text: NoteTextView?
        weak var storage: NSTextStorage?
        try autoreleasepool {
            let id = try desk.note("☐ một").id
            window = desk.notes.window(for: id)
            text = window?.textView
            storage = text?.textStorage
            text?.type(" hai\nba")
            window.map(desk.click)
            window?.toggleBold(nil)
            window?.toggleCollapsed(nil)
            window?.closeNote(nil)
        }
        // AppKit itself keeps a new window and text view until a block of its own has run, at most half a second later.
        // Other tests keep the main thread busy meanwhile, for more than a minute on a slow machine in CI. Only a leak waits this long.
        let limit = ContinuousClock.now + .seconds(240)
        while window != nil || text != nil || storage != nil, ContinuousClock.now < limit { try await Task.sleep(for: .milliseconds(20)) }
        #expect(window == nil)
        #expect(text == nil)
        #expect(storage == nil)
    }

    @Test func aChangeFromElsewhereShowsInTheNote() throws {
        let window = try desk.note("cũ")
        desk.store.setBody(RichText("☐ mới"), of: window.id)
        #expect(window.textView.string == "☐ mới")
        #expect(window.noteView.header.text == "0/1")
    }

    @Test func ofSeveralNotesOpenedAtOnceOnlyTheOneWithTheKeyboardIsLifted() throws {
        let one = try desk.note("một"), two = try desk.note("hai")
        desk.notes.show([one.id, two.id])
        #expect(two.isFocused && two.level == .floating)
        #expect(desk.isVisible(one) && one.level.rawValue == desktopLevel)
    }

    // MARK: Peek, hide

    @Test func peekLiftsEveryNoteAndEscapePutsThemBack() throws {
        let one = try desk.note("một"), two = try desk.note("hai")
        desk.notes.togglePeek()
        #expect(desk.notes.isPeeking)
        #expect(one.level == .floating && two.level == .floating)
        let focused = try #require(one.isFocused ? one : two.isFocused ? two : nil)
        focused.textView.cancelOperation(nil)
        #expect(!desk.notes.isPeeking)
        #expect(one.level.rawValue == desktopLevel && two.level.rawValue == desktopLevel)
        #expect(!one.isFocused && !two.isFocused, "the keyboard goes back to the app the user was in")
        #expect(desk.isVisible(one) && desk.isVisible(two))
    }

    @Test func peekShowsHiddenNotesAndHidesThemAgain() throws {
        let window = try desk.note("một")
        desk.notes.hideAll()
        #expect(!desk.isVisible(window))
        desk.notes.togglePeek()
        #expect(desk.isVisible(window) && window.level == .floating)
        desk.notes.togglePeek()
        #expect(!desk.isVisible(window))
        desk.notes.showAll()
        #expect(desk.isVisible(window) && window.level.rawValue == desktopLevel)
    }

    @Test func notesMadeOrClosedDuringPeek() throws {
        let old = try desk.note("cũ")
        desk.notes.hideAll()
        desk.notes.togglePeek()
        let new = try desk.window(desk.notes.newNote(body: RichText("mới")))
        #expect(new.level == .floating && new.isFocused)
        old.closeNote(nil)
        #expect(desk.notes.isPeeking)
        desk.notes.togglePeek()
        #expect(new.level.rawValue == desktopLevel)
        #expect(desk.isVisible(new), "a new note brings hidden notes back for good")

        desk.notes.togglePeek()
        new.closeNote(nil)
        #expect(!desk.notes.isPeeking, "nothing is left to peek at")
        desk.notes.togglePeek()
        #expect(!desk.notes.isPeeking)
    }

    @Test func aNoteThatHadTheKeyboardBeforePeekKeepsIt() throws {
        let window = try desk.note("một")
        desk.click(window)
        desk.notes.togglePeek()
        desk.notes.togglePeek()
        #expect(window.isFocused && window.level == .floating)
        desk.clickElsewhere()
        #expect(window.level.rawValue == desktopLevel)
    }

    @Test func hidingEndsPeekAndANewNoteBringsAllBack() throws {
        let window = try desk.note("một")
        desk.notes.togglePeek()
        desk.notes.hideAll()
        #expect(!desk.notes.isPeeking && desk.notes.isHidden)
        #expect(!desk.isVisible(window) && !window.isFocused)
        desk.notes.newNote()
        #expect(!desk.notes.isHidden && desk.isVisible(window))
    }

    /// 1, 2 and 3 are windows of other apps.
    @Test func peekPutsNormalNotesBackBehindTheWindowsThatCoveredThem() throws {
        let one = try desk.note("một", layer: .normal), two = try desk.note("hai", layer: .normal)
        for other in [3, 2] { desk.raiseOther(other) }
        let front = try desk.note("ba", layer: .normal)
        desk.raiseOther(1)
        let before = [1, desk.number(front), 2, 3, desk.number(two), desk.number(one)]
        #expect(desk.normalWindows == before)

        desk.notes.togglePeek()
        #expect(desk.normalWindows == [1, 2, 3], "all notes are above")
        desk.notes.togglePeek()
        #expect(desk.normalWindows == before)

        // The window directly above is gone when Peek ends: the next one counts.
        desk.notes.togglePeek()
        #expect(desk.normalWindows == [1, 2, 3])
        desk.closeOther(3)
        desk.notes.togglePeek()
        #expect(desk.normalWindows == [1, desk.number(front), 2, desk.number(two), desk.number(one)])
    }

    @Test func aNormalNoteInUseAfterPeekStaysInFront() throws {
        let window = try desk.note("một", layer: .normal)
        desk.click(window)
        desk.raiseOther(1)
        desk.notes.togglePeek()
        #expect(desk.normalWindows == [1])
        desk.notes.togglePeek()
        #expect(window.isFocused)
        #expect(desk.normalWindows == [desk.number(window), 1])
    }

    // MARK: Arrange (F-16)

    @Test func tidyUpUsesTheScreenEachNoteIsOnAndMovesItsHome() throws {
        desk.screens = [TestDesk.main, TestDesk.second]
        let notes = try [CGPoint(x: 100, y: 100), CGPoint(x: 120, y: 110), CGPoint(x: 2000, y: 100)].map {
            try desk.note("x", at: CGRect(origin: $0, size: CGSize(width: 260, height: 240)))
        }
        notes[1].toggleCollapsed(nil)
        desk.notes.tidyUp()
        #expect(TestDesk.main.contains(notes[0].frame) && TestDesk.main.contains(notes[1].frame))
        #expect(!notes[0].frame.intersects(notes[1].frame))
        #expect(notes[2].frame.maxX == TestDesk.second.maxX - 16)
        #expect(notes[1].frame.height == 28)
        #expect(notes[1].note?.frame.height == 240)
        #expect(notes[1].note?.frame.maxY == notes[1].frame.maxY)
        let before = notes.map(\.frame)
        desk.notes.tidyUp()
        #expect(notes.map(\.frame) == before)
    }

    @Test func gatherBringsEveryOpenNoteToThePointersScreen() throws {
        desk.screens = [TestDesk.main, TestDesk.second]
        let size = CGSize(width: 260, height: 240)
        let here = try desk.note("đây", at: CGRect(origin: CGPoint(x: 100, y: 100), size: size))
        let there = try desk.note("kia", at: CGRect(origin: CGPoint(x: 2000, y: 100), size: size), layer: .normal)
        // Its display is gone.
        let lost = try desk.note("xa", at: CGRect(origin: CGPoint(x: -3000, y: 100), size: size), layer: .floating)
        lost.toggleCollapsed(nil)
        desk.notes.hideAll()
        desk.pointer = CGPoint(x: 700, y: 400)
        desk.notes.gather()
        let windows = [here, there, lost]
        for window in windows {
            #expect(TestDesk.main.contains(window.frame) && desk.isVisible(window))
            #expect(window.note?.frame.height == 240 && window.note?.frame.maxY == window.frame.maxY)
            #expect(!windows.contains { $0 !== window && $0.frame.intersects(window.frame) })
        }
        #expect(desk.gathered.count == 3, "also from other spaces")
        desk.pointer = CGPoint(x: 2000, y: 500)
        desk.notes.gather()
        #expect(windows.allSatisfy { TestDesk.second.contains($0.frame) })
    }

    // MARK: Services (F-25)

    @Test func aNoteFromAnotherAppIsSeenButLeavesTheKeyboardAlone() throws {
        let rtf = NSMutableAttributedString(string: "Hẹn đậm")
        rtf.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: 12), range: NSRange(location: 4, length: 3))
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.clearContents()
        board.setData(rtf.rtf(from: NSRange(location: 0, length: rtf.length)), forType: .rtf)
        board.setString("Hẹn đậm", forType: .string)

        var problem: NSString = ""
        SelectionService(notes: desk.notes).newNoteFromSelection(board, userData: "", error: &problem)
        #expect(problem == "")
        let window = try desk.window(try #require(desk.store.notes.first).id)
        #expect(desk.store.body(of: window.id) == RichText("Hẹn đậm", spans: [.init(range: NSRange(location: 4, length: 3), style: .bold)]))
        #expect(desk.isVisible(window) && !window.isFocused)
        #expect(window.level == .floating, "a new note rests under the window of the other app, where nobody would see it")

        desk.click(window)
        desk.clickElsewhere()
        #expect(window.level.rawValue == desktopLevel)
    }

    @Test func nothingSelectedMakesNoNote() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.clearContents()
        board.setString(" \n", forType: .string)
        var problem: NSString = ""
        SelectionService(notes: desk.notes).newNoteFromSelection(board, userData: "", error: &problem)
        #expect(desk.store.notes.isEmpty)
        #expect(problem != "")
    }

    @Test func stackPutsTheLastEditedNoteInFront() throws {
        let one = try desk.note("một"), two = try desk.note("hai")
        one.textView.type("!")
        desk.notes.stack()
        #expect(desk.frontWindow == ObjectIdentifier(one))
        #expect(abs(one.frame.maxY - two.frame.maxY) == 28)
    }
}
