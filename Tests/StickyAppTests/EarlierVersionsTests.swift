import AppKit
import StickyCore
import Testing
@testable import StickyApp

/// F-23. What the store keeps is tested in RevisionTests.
@MainActor @Suite struct EarlierVersionsTests {
    let desk: TestDesk
    init() throws { desk = try TestDesk() }

    /// What a person gets when the submenu opens.
    private func open(_ menu: NSMenu) throws -> NSMenu {
        let submenu = try #require(menu.items.first { $0.title == "Earlier Versions" }?.submenu)
        submenu.delegate?.menuNeedsUpdate?(submenu)
        return submenu
    }
    private func choose(_ words: String, in menu: NSMenu) throws {
        let index = try #require(menu.items.firstIndex { $0.title.hasSuffix(words) })
        menu.performActionForItem(at: index)
    }
    /// "☐ gạo nếp" was replaced by "muối".
    private func changedNote() throws -> NoteWindow {
        let window = try desk.note("☐ gạo nếp\nhai cân")
        desk.store.flush()
        window.textView.selectAll(nil)
        window.textView.type("muối")
        return window
    }

    @Test func theMenuListsWhenAndWhatAndRestores() throws {
        let window = try changedNote()
        let menu = try open(window.moreMenu())
        #expect(menu.items.count == 1)
        let title = try #require(menu.items.first?.title)
        #expect(title.hasSuffix("  gạo nếp"))
        #expect(title.hasPrefix(LibraryWindowController.date(Date()).prefix(5)))
        try choose("gạo nếp", in: menu)
        #expect(window.textView.string == "☐ gạo nếp\nhai cân")
        #expect(window.noteView.header.text == "0/1")

        // And back, from the same menu.
        try choose("muối", in: try open(window.moreMenu()))
        #expect(window.textView.string == "muối")
    }

    @Test func undoAfterRestoringTouchesOnlyWhatCameLater() throws {
        let window = try changedNote()
        let text = window.textView
        try choose("gạo nếp", in: try open(window.moreMenu()))
        #expect(text.undoManager?.canUndo == false)
        text.type("!")
        #expect(text.string == "☐ gạo nếp\nhai cân!")
        text.undo()
        #expect(text.string == "☐ gạo nếp\nhai cân")
        text.undo()
        #expect(text.string == "☐ gạo nếp\nhai cân")
        text.undoManager?.redo()
        #expect(text.string == "☐ gạo nếp\nhai cân!")
        #expect(desk.store.body(of: window.id).string == "☐ gạo nếp\nhai cân!")
    }

    @Test func aWordBeingComposedIsKeptBeforeRestoring() throws {
        let window = try changedNote()
        window.textView.setMarkedText(" tiêu", selectedRange: NSRange(location: 5, length: 0),
                                      replacementRange: NSRange(location: NSNotFound, length: 0))
        try choose("gạo nếp", in: try open(window.moreMenu()))
        #expect(!window.textView.hasMarkedText())
        #expect(window.textView.string == "☐ gạo nếp\nhai cân")
        #expect(desk.store.revisions(of: window.id).first?.preview == "muối tiêu")
    }

    @Test func aNoteWithoutVersionsSaysSo() throws {
        let menu = try open(try desk.note("mới").moreMenu())
        #expect(menu.items.map(\.title) == ["No Earlier Versions"])
        #expect(menu.items.first?.isEnabled == false && menu.items.first?.action == nil)
    }

    /// The menu bar asks every menu for shortcuts on each key press. This one would read the disk.
    @Test func lookingForAShortcutDoesNotReadTheDisk() throws {
        let submenu = try #require(try desk.note("mới").moreMenu().items.first { $0.title == "Earlier Versions" }?.submenu)
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0, context: nil,
            characters: "§", charactersIgnoringModifiers: "§", isARepeat: false, keyCode: 10))
        #expect(!submenu.performKeyEquivalent(with: event))
        #expect(submenu.items.isEmpty)
    }

    @Test func theLibraryRestoresAnEmptiedNoteFromRecentlyDeleted() throws {
        let window = try desk.note("Mật khẩu wifi")
        let id = window.id
        desk.store.flush()
        window.textView.selectAll(nil)
        window.textView.deleteBackward(nil)
        window.closeNote(nil)
        #expect(desk.store[id]?.deleted != nil)

        let library = LibraryWindowController(notes: desk.notes)
        library.activate()
        library.select(.deleted)
        #expect(library.ids == [id])
        library.grid.selectionIndexPaths = [[0, 0]]
        try choose("Mật khẩu wifi", in: try open(library.makeCardMenu()))
        #expect(desk.store.body(of: id).string == "Mật khẩu wifi")
        #expect(desk.store[id]?.deleted == nil && desk.store[id]?.isOpen == true)
        #expect(try desk.window(id).textView.string == "Mật khẩu wifi")
    }

    @Test func versionsAreOfOneNote() throws {
        _ = try desk.note("một")
        _ = try desk.note("hai")
        let library = LibraryWindowController(notes: desk.notes)
        library.activate()
        library.grid.selectionIndexPaths = [[0, 0], [0, 1]]
        #expect(!library.makeCardMenu().items.contains { $0.title == "Earlier Versions" })
    }
}
