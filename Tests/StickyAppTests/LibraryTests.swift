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

extension Desktop {
    /// Shows nothing: the notes of these tests must not appear on the screen of whoever runs them.
    static let none = Desktop(screens: { [TestDesk.main] }, show: { _ in }, gather: { _ in }, focus: { _ in }, hide: { _ in }, animates: { false })
}

@MainActor @Suite struct LibraryTests {
    private func library(_ store: NoteStore, _ body: @MainActor (LibraryWindowController) throws -> Void) throws {
        try withPreferences { preferences in
            let library = LibraryWindowController(notes: NotesController(store: store, preferences: preferences, desktop: .none))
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
        return try #require(library.grid.item(at: IndexPath(item: index, section: 0)) as? NoteCardItem).card
    }

    @Test func theToolbarMenuSortsAndLeavesOutOtherPapers() throws {
        try withStore { store in
            let ids = add(store, "Cam", "Bưởi", "Chanh")
            store.update(ids[1]) { $0.paper = .sky }
            try library(store) { library in
                @MainActor func choose(_ title: String) throws {
                    let menu = NSMenu()
                    library.menuNeedsUpdate(menu)
                    let index = try #require(menu.items.firstIndex { $0.title == title })
                    menu.performActionForItem(at: index)
                    library.menuNeedsUpdate(menu)
                    #expect(menu.items[index].state == .on)
                }
                try choose("Title")
                #expect(library.ids == [ids[1], ids[0], ids[2]])
                try choose("Sky")
                #expect(library.ids == [ids[1]])
                try choose("Mint")
                #expect(library.ids.isEmpty)
                #expect(library.emptyView.detail.stringValue.contains("Mint"))
                library.search("Cam")
                #expect(library.emptyView.detail.stringValue.contains("Mint"))
                #expect(library.emptyView.detail.stringValue.contains("Cam"))
                library.search("")
                try choose("All Papers")
                try choose("Date Edited")
                #expect(library.ids == ids)
            }
        }
    }

    @Test func theFilterIsSeenAndForgottenButTheOrderIsKept() throws {
        try withStore { store in
            let ids = add(store, "Cam", "Bưởi")
            store.update(ids[1]) { $0.paper = .sky }
            try withPreferences { preferences in
                let notes = NotesController(store: store, preferences: preferences, desktop: .none)
                let library = LibraryWindowController(notes: notes)
                library.activate()
                let plain = library.sortItem.image?.tiffRepresentation
                library.sort(by: .title)
                library.show(only: .sky)
                #expect(library.ids == [ids[1]])
                #expect(library.sortItem.image?.tiffRepresentation != plain)
                library.windowWillClose(Notification(name: NSWindow.willCloseNotification))
                library.activate()
                #expect(library.ids == [ids[1], ids[0]])
                #expect(library.sortItem.image?.tiffRepresentation == plain)
                // As after the next launch.
                let next = LibraryWindowController(notes: notes)
                next.activate()
                #expect(next.ids == [ids[1], ids[0]])
            }
        }
    }

    @Test func theDatesBelongToTheOrder() throws {
        try withStore { store in
            let ids = add(store, "Cam")
            store.setBody(RichText("Cam sành"), of: ids[0])
            let note = try #require(store[ids[0]])
            try library(store) { library in
                let edited = try card(library, 0).content.footer
                #expect(edited == LibraryWindowController.date(note.modified))
                library.sort(by: .created)
                let created = try card(library, 0).content.footer
                #expect(created == LibraryWindowController.date(note.created))
                let menu = NSMenu()
                library.menuNeedsUpdate(menu)
                #expect(menu.items.contains { $0.title == "Date Edited" })
                library.select(.deleted)
                library.menuNeedsUpdate(menu)
                #expect(menu.items.contains { $0.title == "Date Deleted" } && !menu.items.contains { $0.title == "Date Edited" })
            }
        }
    }

    @Test(.timeLimit(.minutes(1))) func aCardShowsThePictureAndTheLock() async throws {
        let desk = try TestDesk(), window = try desk.note("có hình")
        let name = try desk.store.addImage(samplePNG(width: 400, height: 300))
        desk.store.update(window.id) { $0.picture = name; $0.isLocked = true }
        let library = LibraryWindowController(notes: desk.notes)
        library.activate()
        let card = try card(library, 0)
        #expect(card.accessibilityLabel()?.contains("Locked") == true)
        // Read in the background: the Library opens without waiting for it.
        #expect(card.picture == nil)
        while card.picture == nil { try await Task.sleep(for: .milliseconds(5)) }
        desk.store.update(window.id) { $0.picture = nil; $0.isLocked = false }
        #expect(card.picture == nil)
        #expect(card.accessibilityLabel()?.contains("Locked") == false)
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

    // MARK: Upcoming (F-53)

    private func headings(_ library: LibraryWindowController) -> [String] {
        library.window?.contentView?.layoutSubtreeIfNeeded()
        return (0..<library.grid.numberOfSections).compactMap {
            (library.grid.supplementaryView(forElementKind: LibraryHeading.kind, at: [$0, 0]) as? LibraryHeading)?.label.stringValue
        }
    }

    @Test func whatIsComingIsUnderItsDay() throws {
        let desk = try ReminderDesk()
        try withPreferences { _ in
            _ = desk.note("Không nhắc")
            let later = desk.note("Giỗ ông", due: "2027-04-16 09:00", repeats: .lunarYearly(day: 10, month: 3), isOpen: false)
            let tomorrow = desk.note("Họp", due: "2026-12-26 09:00"), today = desk.note("Uống thuốc", due: "2026-12-25 23:00")
            let library = LibraryWindowController(notes: desk.desk.notes)
            library.activate()
            library.select(.upcoming)
            library.window?.setContentSize(NSSize(width: 880, height: 900))
            #expect(library.ids == [today, tomorrow, later])
            #expect(headings(library) == ["Today  Friday, 25 December", "Tomorrow  Saturday, 26 December", "Later"])
            #expect(try card(library, 0).content.footer == "23:00")
            library.grid.selectionIndexPaths = [[2, 0]]
            #expect(library.selectedIDs == [later])
            let last = try #require(library.grid.item(at: IndexPath(item: 0, section: 2)) as? NoteCardItem).card
            #expect(last.content.footer == "Fri 16/4, 09:00 · lunar 10/3" && last.content.reminder.isEmpty)
            #expect(last.accessibilityLabel() == "Giỗ ông, Reminder, Friday, 16 April 2027, 09:00, lunar 10/3")

            // The clock moves the cards, though no note has changed until somebody answers.
            desk.wait(until: "2026-12-25 23:00")
            #expect(headings(library).first == "Due Now")
            desk.center.done(today)
            #expect(library.ids == [tomorrow, later] && headings(library).first == "Tomorrow  Saturday, 26 December")
            desk.sleep(until: "2026-12-26 00:01")
            #expect(headings(library).first == "Today  Saturday, 26 December")

            // One order only, and a search as elsewhere.
            let menu = NSMenu()
            library.menuNeedsUpdate(menu)
            #expect(!menu.items.contains { $0.title == "Title" } && menu.items.contains { $0.title == "Sky" })
            library.search("gio ong")
            #expect(library.ids == [later])
            library.search("")
            [tomorrow, later].forEach(desk.center.remove)
            #expect(library.ids.isEmpty && library.emptyView.title.stringValue == "No Reminders")
            library.select(.notes)
            #expect(library.ids.count == 4 && headings(library).isEmpty)
        }
    }

    @Test func daysLeftCountDown() {
        let deleted = Date(timeIntervalSince1970: 0)
        #expect(LibraryWindowController.timeLeft(deleted: deleted, now: Date(timeIntervalSince1970: 60)) == "30 days left")
        #expect(LibraryWindowController.timeLeft(deleted: deleted, now: Date(timeIntervalSince1970: 29.5 * 86_400)) == "1 day left")
        #expect(LibraryWindowController.timeLeft(deleted: deleted, now: Date(timeIntervalSince1970: 30 * 86_400)) == "0 days left")
        #expect(LibraryWindowController.timeLeft(deleted: deleted, now: Date(timeIntervalSince1970: 31 * 86_400)) == "0 days left")
    }

    @Test func openingACardShowsTheNoteAndRestoresADeletedOne() throws {
        let desk = try TestDesk()
        let note = try desk.note("one")
        desk.store.close(note.id)
        let library = LibraryWindowController(notes: desk.notes)
        library.activate()
        library.grid.selectionIndexPaths = [[0, 0]]
        library.openSelection(nil)
        #expect(desk.isVisible(try desk.window(note.id)))
        library.deleteSelection(nil)
        #expect(desk.notes.window(for: note.id) == nil)
        library.select(.deleted)
        library.grid.selectionIndexPaths = [[0, 0]]
        library.openSelection(nil)
        #expect(desk.store[note.id]?.deleted == nil)
        #expect(desk.isVisible(try desk.window(note.id)))
    }

    @Test func voiceOverOpensACard() throws {
        let desk = try TestDesk()
        let id = try desk.note("one").id
        desk.store.close(id)
        let library = LibraryWindowController(notes: desk.notes)
        library.activate()
        #expect(try card(library, 0).accessibilityPerformPress())
        #expect(desk.isVisible(try desk.window(id)))
    }

    @Test func anEmptyLibraryOffersToImport() throws {
        try withStore { store in
            try library(store) { library in
                @MainActor func button() -> NSButton? { library.emptyView.arrangedSubviews.compactMap { $0 as? NSButton }.first }
                #expect(button()?.title == "Import…" && button()?.isHidden == false)
                #expect(button()?.action == #selector(AppActions.importNotes))
                library.search("x")
                #expect(button()?.isHidden != false, "not an answer to a search without results")
                library.search("")
                library.select(.deleted)
                #expect(button()?.isHidden != false)
            }
        }
    }

    @Test func aCardLeavesOutEmptyLinesAndKeepsStyles() {
        let body = RichText("\n☐ gạo\n\n\u{FFFC}\ntrứng 🥚 ngon", spans: [
            .init(range: NSRange(location: 8, length: 1), image: "a.png"), .init(range: NSRange(location: 16, length: 7), style: .bold),
        ])
        #expect(NoteCardView.excerpt(of: body) == RichText("☐ gạo\n\u{FFFC}\ntrứng 🥚 ngon", spans: [
            .init(range: NSRange(location: 6, length: 1), image: "a.png"), .init(range: NSRange(location: 14, length: 7), style: .bold),
        ]))
        #expect(NoteCardView.excerpt(of: RichText("a\nb\nc"), maximumLines: 2).string == "a\nb")
    }
}
