import AppKit
import StickyCore
import Testing
@testable import StickyApp

@MainActor @Suite struct SyncDeskTests {
    private func chosen() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("StickySyncDeskTests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func settingsShowTheFolderAndHowItIsDoing() async throws {
        let desk = try TestDesk(), chosen = try chosen()
        defer { try? FileManager.default.removeItem(at: chosen) }
        let sync = SyncDesk(notes: desk.notes)
        let settings = SettingsWindowController(
            preferences: desk.preferences, hotKeys: HotKeyCenter(preferences: desk.preferences) { _ in }, home: desk.home,
            loginItem: LoginItem(status: { .notRegistered }, setEnabled: { _ in }), sync: sync)
        #expect(settings.syncMessage.stringValue == "Off" && !settings.syncOffButton.isEnabled)

        // The folder inside the one to choose is an easy mistake.
        await sync.choose(chosen.appendingPathComponent("Sticky Notes"))
        #expect(desk.preferences.syncFolder?.path == chosen.path)
        #expect(FileManager.default.fileExists(atPath: chosen.appendingPathComponent("Sticky Notes").path))
        #expect(!FileManager.default.fileExists(atPath: chosen.appendingPathComponent("Sticky Notes/Sticky Notes").path))
        #expect(settings.syncMessage.stringValue == chosen.lastPathComponent + ": Up to date" && settings.syncOffButton.isEnabled)

        await sync.turnOff()
        #expect(desk.preferences.syncFolder == nil && settings.syncMessage.stringValue == "Off")
        sync.stop()
    }

    @Test func aNoteWaitsWhileItHasTheKeyboardAndGoesWhenItLosesIt() throws {
        let desk = try TestDesk()
        let window = try desk.note("một")
        var left = 0
        desk.notes.onKeyboardLeft = { left += 1 }
        desk.click(window)
        #expect(desk.notes.isBeingWritten(window.id) && left == 0)
        desk.clickElsewhere()
        #expect(!desk.notes.isBeingWritten(window.id) && left == 1)
    }

    @Test func aNoteFromAnotherMacIsOnAScreen() async throws {
        let desk = try TestDesk(), other = try TestDesk(), chosen = try chosen()
        defer { try? FileManager.default.removeItem(at: chosen) }
        let note = other.store.create(Note(frame: CGRect(x: 9000, y: 9000, width: 260, height: 240)), body: RichText("từ máy kia"))
        let there = SyncDesk(notes: other.notes), here = SyncDesk(notes: desk.notes)
        await there.choose(chosen)
        while !FileManager.default.fileExists(atPath: chosen.appendingPathComponent("Sticky Notes/notes/\(note.id.uuidString).json").path) { await Task.yield() }
        await here.choose(chosen)
        while desk.store[note.id] == nil { await Task.yield() }
        #expect(desk.store.body(of: note.id).string == "từ máy kia")
        #expect(TestDesk.main.contains(try #require(desk.store[note.id]).frame))
        there.stop()
        here.stop()
    }

    @Test func aTextThatArrivesInAnOpenNoteCanBeUndone() async throws {
        let desk = try TestDesk(), other = try TestDesk(), chosen = try chosen()
        defer { try? FileManager.default.removeItem(at: chosen) }
        let window = try desk.note("đầu\n☐ sữa")
        window.textView.type("!")
        let here = SyncDesk(notes: desk.notes), there = SyncDesk(notes: other.notes)
        await here.choose(chosen)
        let state = chosen.appendingPathComponent("Sticky Notes/notes/\(window.id.uuidString).json")
        while !FileManager.default.fileExists(atPath: state.path) { await Task.yield() }
        await there.choose(chosen)
        while other.store[window.id] == nil { await Task.yield() }
        other.store.setBody(RichText("đầu\n☑ sữa!"), of: window.id)
        there.keyboardLeft()
        let old = try Data(contentsOf: state)
        while try Data(contentsOf: state) == old { await Task.yield() }
        here.keyboardLeft()
        while window.textView.string == "đầu\n☐ sữa!" { await Task.yield() }
        #expect(window.textView.string == "đầu\n☑ sữa!")
        #expect(desk.store.revisions(of: window.id).count == 1)
        window.textView.undo()
        #expect(window.textView.string == "đầu\n☐ sữa!" && desk.store.body(of: window.id).string == "đầu\n☐ sữa!")
        window.textView.undo()
        #expect(window.textView.string == "đầu\n☐ sữa")
        here.stop()
        there.stop()
    }
}
