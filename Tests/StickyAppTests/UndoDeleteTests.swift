import AppKit
import StickyCore
import Testing
@testable import StickyApp

@MainActor @Suite struct UndoDeleteTests {
    private let desk: TestDesk
    init() throws { desk = try TestDesk() }

    @Test func aDeletedNoteLeavesAStripThatBringsItBack() throws {
        let window = try desk.note("Quan trọng"), frame = window.frame, id = window.id
        desk.click(window)
        let level = window.level
        window.deleteNote(nil)
        let strip = try #require(desk.notes.strip)
        #expect(desk.isVisible(strip) && desk.notes.window(for: id) == nil)
        #expect(!strip.canBecomeKey && !strip.canBecomeMain, "what is typed next is for the app of the user")
        #expect(frame.contains(strip.frame) && strip.level == level)
        strip.button.performClick(nil)
        #expect(desk.store[id]?.deleted == nil && desk.store.body(of: id).string == "Quan trọng")
        let back = try desk.window(id)
        #expect(desk.isVisible(back) && back.frame == frame && !back.isFocused)
        #expect(back.level == level, "not behind the window the user is looking at")
        #expect(desk.notes.strip == nil && !desk.isVisible(strip) && !desk.notes.canUndoDelete)
    }

    @Test(arguments: [false, true]) func theStripStaysWithinTheNarrowestNote(isVietnamese: Bool) throws {
        let strings = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../Resources/vi.lproj").standardizedFileURL
        try Localization.$current.withValue(Localization(strings: isVietnamese ? strings : nil)) {
            let window = try desk.note("hẹp", at: CGRect(origin: CGPoint(x: 0, y: 300), size: Metrics.minimumSize)), frame = window.frame
            window.deleteNote(nil)
            let strip = try #require(desk.notes.strip), content = try #require(strip.contentView)
            #expect(frame.contains(strip.frame) && strip.frame.maxY == frame.maxY)
            let label = try #require(content.subviews.first { $0 is NSTextField } as? NSTextField)
            #expect(label.stringValue == (isVietnamese ? "Đã xóa" : "Note deleted"))
            #expect(label.frame.maxX < strip.button.frame.minX && content.bounds.contains(strip.button.frame))
            desk.notes.dismissStrip(fades: true)
            #expect(desk.notes.strip == nil && !desk.isVisible(strip), "without animation it is gone at once")
        }
    }

    @Test func anEmptyNoteLeavesNoStrip() throws {
        try desk.note("").deleteNote(nil)
        #expect(desk.notes.strip == nil && !desk.notes.canUndoDelete)
    }

    @Test func theLibraryTakesBackOneDeletionAfterTheOther() throws {
        let ids = try ["một", "hai", "ba"].map { try desk.note($0).id }
        desk.store.close(ids[0])
        let library = LibraryWindowController(notes: desk.notes)
        library.activate()
        let undo = NSMenuItem(title: "", action: #selector(NoteGrid.undo), keyEquivalent: "")
        #expect(!library.grid.validateMenuItem(undo))
        for selected in [ids.prefix(2), ids.suffix(1)] {
            library.grid.selectionIndexPaths = Set(library.ids.indices.filter { selected.contains(library.ids[$0]) }.map { [0, $0] })
            library.deleteSelection(nil)
        }
        #expect(desk.store.notes.isEmpty && desk.notes.strip == nil && library.grid.validateMenuItem(undo))
        library.grid.undo(nil)
        #expect(desk.store.notes.map(\.id) == [ids[2]])
        #expect(try desk.window(ids[2]).isPresented == false, "not above the Library")
        library.grid.undo(nil)
        #expect(Set(desk.store.notes.map(\.id)) == Set(ids))
        #expect(desk.store[ids[0]]?.isOpen == false && desk.store[ids[1]]?.isOpen == true)
        #expect(!library.grid.validateMenuItem(undo))
    }

    /// Restored by hand and deleted from another Mac, for example.
    @Test func onlyWhatIsStillDeletedThatWayComesBack() throws {
        let first = try desk.note("một"), second = try desk.note("hai")
        first.deleteNote(nil)
        second.deleteNote(nil)
        desk.store.restore(second.id)
        #expect(desk.notes.strip == nil, "it lay where the note is again")
        desk.store.delete(second.id)
        desk.notes.undoDelete()
        #expect(desk.store[first.id]?.deleted == nil && desk.store[second.id]?.deleted != nil)
        #expect(!desk.notes.canUndoDelete)
    }

    @Test func hidingAllNotesHidesTheStrip() throws {
        try desk.note("một").deleteNote(nil)
        desk.notes.hideAll()
        #expect(desk.notes.strip == nil && desk.notes.canUndoDelete)
        desk.notes.undoDelete()
        #expect(!desk.notes.isHidden)
    }

    @Test func theStripGoesWithPeek() throws {
        let window = try desk.note("một")
        _ = try desk.note("hai")
        desk.notes.togglePeek()
        window.deleteNote(nil)
        #expect(desk.notes.strip != nil)
        desk.notes.endPeek()
        #expect(desk.notes.strip == nil)
    }

    @Test func theMenuOffersItOnlyThen() throws {
        let menu = NSMenu(), bar = MenuBarController(notes: desk.notes, target: AppDelegate(preferences: desk.preferences))
        bar.menuNeedsUpdate(menu)
        #expect(!menu.items.contains { $0.title == "Undo Delete" })
        try desk.note("một").deleteNote(nil)
        bar.menuNeedsUpdate(menu)
        #expect(menu.items.contains { $0.title == "Undo Delete" })
    }

    // MARK: A translucent note steps back (F-49)

    private func paperAlpha(_ window: NoteWindow) throws -> CGFloat {
        let paper = window.noteView.subviews[window.noteView.subviews.firstIndex(of: window.noteView.scrollView)! - 1]
        return try #require(paper.layer?.backgroundColor).alpha
    }

    @Test func aTranslucentNoteIsSolidWhileItIsUsed() throws {
        let window = try desk.note("Đọc rõ")
        #expect(try paperAlpha(window) == 1)
        window.noteView.reducesTransparency = { true }
        desk.store.update(window.id) { $0.isTranslucent = true }
        #expect(try paperAlpha(window) == 1, "as the user asked macOS")
        window.noteView.reducesTransparency = { false }
        window.refresh()
        #expect(try abs(paperAlpha(window) - NoteView.glassTint) < 0.01)
        desk.click(window)
        #expect(try paperAlpha(window) == 1)
        desk.store.update(window.id) { $0.paper = .mint }
        #expect(try paperAlpha(window) == 1, "a new look keeps the state")
        desk.clickElsewhere()
        #expect(try abs(paperAlpha(window) - NoteView.glassTint) < 0.01)
        let event = try #require(NSEvent.enterExitEvent(
            with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0,
            trackingNumber: 0, userData: nil))
        window.noteView.mouseEntered(with: event)
        #expect(try paperAlpha(window) == 1)
        desk.notes.hideAll()
        desk.notes.showAll()
        #expect(try paperAlpha(window) < 1, "the pointer went elsewhere meanwhile")
        window.noteView.mouseEntered(with: event)
        window.noteView.mouseExited(with: event)
        #expect(try paperAlpha(window) < 1)
    }
}
