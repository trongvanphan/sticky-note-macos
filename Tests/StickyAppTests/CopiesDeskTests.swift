import AppKit
import StickyCore
import Testing
@testable import StickyApp

@MainActor @Suite struct CopiesDeskTests {
    @Test func settingsShowTheCopiesAndTheSecondFolder() async throws {
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("StickyCopiesDesk-" + UUID().uuidString)
        let disk = work.appendingPathComponent("Ổ ngoài")
        try FileManager.default.createDirectory(at: disk, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let name = "test." + UUID().uuidString
        let preferences = Preferences(defaults: try #require(UserDefaults(suiteName: name)))
        defer { UserDefaults().removePersistentDomain(forName: name) }
        let store = try NoteStore(home: work.appendingPathComponent("home"))
        let desk = CopiesDesk(store: store, preferences: preferences)
        let settings = SettingsWindowController(
            preferences: preferences, hotKeys: HotKeyCenter(preferences: preferences) { _ in }, home: store.home,
            loginItem: LoginItem(status: { .enabled }, setEnabled: { _ in }), copies: desk)
        #expect(settings.copiesMessage.stringValue == "The first copy is made when a note changes.")
        #expect(!settings.copiesShowButton.isEnabled && !settings.copiesOffButton.isEnabled)

        store.create(Note(), body: RichText("Có gì đó"))
        store.flush()
        await desk.copies.finish()
        await desk.choose(store.home)
        #expect(preferences.copiesFolder == nil && settings.copiesFolderMessage.stringValue == "Choose a folder outside the notes folder.")
        await desk.choose(disk.appendingPathComponent("Sticky Note Copies"))
        await desk.copies.finish()
        #expect(preferences.copiesFolder?.path == disk.path)
        #expect(settings.copiesFolderMessage.stringValue == "Also in “Ổ ngoài”." && settings.copiesOffButton.isEnabled)
        let days = await desk.copies.days()
        #expect(CopiesDesk.report(.init()).title == "No note is missing" && CopiesDesk.report(.init(restored: 2, unreadable: 1)).title == "2 notes are back")
        #expect(CopiesDesk.report(.init(unreadable: 1)).text.hasPrefix("Notes that could not be read: 1."))
        #expect(days.count == 1 && desk.summary(last: days.first) == "Last copy: Today. The last 14 are kept.")
        let (alert, menu) = CopiesDesk.question(days)
        #expect(menu.titleOfSelectedItem == "Today – 1 note" && alert.buttons.map(\.title) == ["Bring Back", "Show in Finder", "Cancel"])
        await desk.choose(nil)
        #expect(preferences.copiesFolder == nil && !settings.copiesOffButton.isEnabled)
    }
}
