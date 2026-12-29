import AppKit
import StickyCore
import Testing
@testable import StickyApp

@MainActor @Suite struct AppTests {
    private let target = AppDelegate()

    /// F-56: two numbers, and nothing else about the user.
    @Test func aReportSaysOnlyTheVersions() {
        let page = AppDelegate.problemPage(app: "1.8.0", system: OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0))
        #expect(page.absoluteString
            == "https://github.com/trongvanphan/sticky-note-macos/issues/new?template=problem.yml&version=1.8.0&macos=27.3.0")
    }

    @Test func theMenuBarListsOpenNotesByTitle() throws {
        try withStore { store in
            try withPreferences { preferences in
                store.create(Note(created: Date(timeIntervalSince1970: 3), paper: .sky), body: RichText("☐ trứng 🥚\nx"))
                store.create(Note(created: Date(timeIntervalSince1970: 2)))
                store.create(Note(created: Date(timeIntervalSince1970: 1), isOpen: false), body: RichText("closed"))
                preferences.setShortcut(GlobalAction.newNote.defaultShortcut, for: .newNote)
                let menu = NSMenu()
                MenuBarController(notes: NotesController(store: store, preferences: preferences, desktop: .none), target: target).menuNeedsUpdate(menu)
                #expect(menu.items.map(\.title) == [
                    "New Note", "Peek", "Hide All Notes", "", "Tidy Up", "Stack", "Bring Notes to This Screen", "", "Open Notes", "trứng 🥚", "Empty Note", "",
                    "Library", "Settings…", "", "More", "Quit Sticky Note",
                ])
                let more = try #require(menu.items.first { $0.title == "More" }?.submenu)
                #expect(more.items.map(\.title) == ["Import…", "Export All Notes…", "Bring Back Notes…", "", "Report a Problem…", "About Sticky Note"])
                #expect(more.items.allSatisfy { $0.isSeparatorItem || $0.target === target })
                #expect(menu.items[0].keyEquivalentModifierMask == [.control, .option] && !menu.items[0].keyEquivalent.isEmpty)
                #expect(menu.items[1].keyEquivalent.isEmpty)
                #expect(menu.items[9].image != nil)
            }
        }
    }

    @Test func theMenuBarListsAtMostFifteenNotes() throws {
        try withStore { store in
            try withPreferences { preferences in
                for number in 1...20 { store.create(Note(), body: RichText("note \(number)")) }
                let menu = NSMenu()
                MenuBarController(notes: NotesController(store: store, preferences: preferences, desktop: .none), target: target).menuNeedsUpdate(menu)
                #expect(menu.items.filter { $0.title.hasPrefix("note ") }.count == 15)
            }
        }
    }

    @Test func openingTheAppAgainShowsTheNotesAboveEverything() throws {
        let desk = try TestDesk()
        let window = try desk.note("một")
        desk.notes.hideAll()
        target.notes = desk.notes
        _ = target.applicationShouldHandleReopen(.shared, hasVisibleWindows: false)
        #expect(desk.notes.isPeeking && desk.isVisible(window))
        _ = target.applicationShouldHandleReopen(.shared, hasVisibleWindows: false)
        #expect(desk.notes.isPeeking, "opening it once more does not put them away")
        desk.notes.endPeek()
        #expect(desk.isVisible(window), "the earlier Hide All is over")
    }

    @Test func theWelcomeNoteIsAChecklistWithTheShortcuts() throws {
        try withPreferences { preferences in
            preferences.setShortcut(Shortcut(keyCode: 80, modifiers: 0x1800), for: .peek)
            let text = welcomeText(preferences).string
            #expect(text.hasPrefix("Welcome to Sticky Note\n☑ "))
            #expect(text.contains("⌃⌥F19"))
            #expect(ListEditing.progress(in: text).map { [$0.done, $0.total] } == [1, 5])
        }
    }

    @Test func onlyAFolderThatWasNeverUsedIsAFirstLaunch() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("StickyTests-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        #expect(AppDelegate.isFirstLaunch(home: home))
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        #expect(AppDelegate.isFirstLaunch(home: home))
        _ = try NoteStore(home: home)
        #expect(!AppDelegate.isFirstLaunch(home: home))
    }

    @Test func measuringNeedsTheEnvironmentVariable() throws {
        try withStore { store in
            try withPreferences { preferences in
                #expect(Measurement(notes: NotesController(store: store, preferences: preferences, desktop: .none), environment: [:]) == nil)
            }
        }
        let start = try #require(Measurement.processStart)
        #expect(start < Date() && start > Date().addingTimeInterval(-3600))
    }
}
