import AppKit
import StickyCore
import Testing
@testable import StickyApp

@MainActor func withStore(_ body: @MainActor (NoteStore) throws -> Void) throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent("StickyTests-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    let store = try NoteStore(home: home)
    try body(store)
    store.flush()
}

@MainActor @Suite struct LibraryTests {
    private func library(_ store: NoteStore, _ body: @MainActor (LibraryWindowController) throws -> Void) throws {
        try withPreferences { preferences in
            let library = LibraryWindowController(notes: NotesController(store: store, preferences: preferences))
            library.activate()
            library.window?.contentView?.layoutSubtreeIfNeeded()
            try body(library)
        }
    }
    /// The first is the newest.
    private func add(_ store: NoteStore, _ texts: String...) -> [UUID] {
        texts.enumerated().map { index, text in
            store.create(Note(created: Date(timeIntervalSince1970: 1_000_000 - Double(index) * 60)), body: RichText(text)).id
        }
    }
    private func card(_ library: LibraryWindowController, _ index: Int) throws -> NoteCardView {
        library.window?.contentView?.layoutSubtreeIfNeeded()
        return try #require(library.grid.item(at: index) as? NoteCardItem).card
    }

    @Test func cardsAreInOrderOfTheLastEdit() throws {
        try withStore { store in
            let ids = add(store, "one", "two", "three")
            try library(store) { library in
                #expect(library.ids == ids)
                store.setBody(RichText("two, changed"), of: ids[1])
                #expect(library.ids == [ids[1], ids[0], ids[2]])
                let content1 = try card(library, 0).content
                #expect(content1.title == "two, changed")
                #expect(library.window?.subtitle == "3 notes")
            }
        }
    }

    @Test func typingInTheNewestNoteChangesOnlyItsCard() throws {
        try withStore { store in
            let ids = add(store, "one", "two")
            try library(store) { library in
                let (first, second) = (try card(library, 0), try card(library, 1))
                store.setBody(RichText("one more word"), of: ids[0])
                let (firstNow, secondNow) = (try card(library, 0), try card(library, 1))
                #expect(firstNow === first && secondNow === second)
                #expect(first.content.title == "one more word")
            }
        }
    }

    @Test func searchFindsWithoutAccents() throws {
        try withStore { store in
            let ids = add(store, "Mua đồ ăn tối", "Call the bank")
            try library(store) { library in
                library.search("do an")
                #expect(library.ids == [ids[0]])
                library.search("xyz")
                #expect(library.ids.isEmpty && !library.emptyView.isHidden)
                #expect(library.emptyView.title.stringValue == "No Results")
                library.search("")
                #expect(library.ids == ids && library.emptyView.isHidden)
            }
        }
    }

    @Test func deletedNotesMoveToRecentlyDeleted() throws {
        try withStore { store in
            let ids = add(store, "one", "two", "three")
            try library(store) { library in
                library.grid.selectionIndexPaths = [[0, 0], [0, 2]]
                library.deleteSelection(nil)
                #expect(library.ids == [ids[1]])
                library.select(.deleted)
                #expect(Set(library.ids) == [ids[0], ids[2]])
                let content2 = try card(library, 0).content
                #expect(content2.footer == "30 days left")
                #expect(library.makeCardMenu().items.map(\.title) == ["Restore", "Copy Text", "", "Delete Now"])
                library.remove([ids[0]])
                #expect(library.ids == [ids[2]])
                store.restore(ids[2])
                #expect(library.ids.isEmpty && library.emptyView.title.stringValue == "No Deleted Notes")
            }
        }
    }

    @Test func aClosedLibraryHoldsNothing() throws {
        try withStore { store in
            let ids = add(store, "one")
            try library(store) { library in
                library.windowWillClose(Notification(name: NSWindow.willCloseNotification))
                store.setBody(RichText("changed"), of: ids[0])
                #expect(library.ids.isEmpty)
                library.activate()
                #expect(library.ids == ids)
                let content3 = try card(library, 0).content
                #expect(content3.title == "changed")
            }
        }
    }

    @Test func aCardShowsWhetherTheNoteIsOpen() throws {
        try withStore { store in
            let ids = add(store, "one")
            try library(store) { library in
                let content4 = try card(library, 0).content
                #expect(content4.isOpen)
                store.close(ids[0])
                let content5 = try card(library, 0).content
                #expect(!content5.isOpen)
            }
        }
    }

    @Test func theTextOfSelectedNotesCanBeCopied() throws {
        try withStore { store in
            _ = add(store, "Mua đồ\n☐ trứng 🥚", "two")
            try library(store) { library in
                let pasteboard = NSPasteboard.withUniqueName()
                defer { pasteboard.releaseGlobally() }
                library.pasteboard = pasteboard
                library.grid.selectionIndexPaths = [[0, 0], [0, 1]]
                library.copySelection(nil)
                #expect(pasteboard.string(forType: .string) == "Mua đồ\n☐ trứng 🥚\n\ntwo")
            }
        }
    }

    @Test func daysLeftCountDown() {
        let deleted = Date(timeIntervalSince1970: 0)
        #expect(LibraryWindowController.timeLeft(deleted: deleted, now: Date(timeIntervalSince1970: 60)) == "30 days left")
        #expect(LibraryWindowController.timeLeft(deleted: deleted, now: Date(timeIntervalSince1970: 29.5 * 86_400)) == "1 day left")
        #expect(LibraryWindowController.timeLeft(deleted: deleted, now: Date(timeIntervalSince1970: 31 * 86_400)) == "0 days left")
    }
}
