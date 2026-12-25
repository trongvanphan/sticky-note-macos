import AppKit
import StickyCore
import Testing
@testable import StickyApp

@MainActor @Suite struct StoreAlertsTests {
    /// Answers the questions in order. One question too many cancels, or the test would never end.
    @MainActor private final class User {
        var answers: [Quitting.Answer]
        var folder: URL?
        var questions = 0, errors = 0
        var beforeAnswer: () -> Void = {}
        init(_ answers: Quitting.Answer..., folder: URL? = nil) { self.answers = answers; self.folder = folder }

        func mayQuit(_ store: NoteStore) -> Bool {
            Quitting(store: store, ask: { [self] in
                questions += 1
                beforeAnswer()
                return answers.isEmpty ? .cancel : answers.removeFirst()
            }, chooseFolder: { [self] in folder }, showError: { [self] _ in errors += 1 }).mayQuit()
        }
    }

    private func setWritable(_ isWritable: Bool, _ store: NoteStore) {
        for name in ["notes", "attachments", ""] {
            try? FileManager.default.setAttributes([.posixPermissions: isWritable ? 0o755 : 0o555], ofItemAtPath: store.home.appendingPathComponent(name).path)
        }
    }
    /// A store whose disk is full or locked, with a text that is only in memory.
    private func withLockedStore(_ body: @MainActor (NoteStore) throws -> Void) throws {
        try withStore { store in
            let id = store.create(Note(), body: RichText("một")).id
            store.flush()
            setWritable(false, store)
            defer { setWritable(true, store) }
            store.setBody(RichText("chỉ có trong bộ nhớ 🥚"), of: id)
            try body(store)
        }
    }

    @Test func quittingAsksNothingWhenEverythingIsSaved() throws {
        try withStore { store in
            let id = store.create(Note(), body: RichText("một")).id
            let user = User()
            #expect(user.mayQuit(store))
            #expect(user.questions == 0)
            let saved = try String(contentsOf: store.home.appendingPathComponent("notes/\(id.uuidString).md"), encoding: .utf8)
            #expect(saved == "một")
        }
    }

    @Test func quittingWithUnsavedTextAsksAndCanBeCancelled() throws {
        try withLockedStore { store in
            var alerts = 0
            store.onError = { _ in alerts += 1 }
            let user = User(.tryAgain, .cancel)
            #expect(!user.mayQuit(store))
            #expect(user.questions == 2)
            #expect(alerts == 0, "one question, not a second alert about the same")
            #expect(store.onError != nil)
            #expect(User(.quitAnyway).mayQuit(store))
        }
    }

    @Test func tryingAgainQuitsOnceTheDiskTakesTheText() throws {
        try withLockedStore { store in
            let user = User(.tryAgain)
            user.beforeAnswer = { setWritable(true, store) }
            #expect(user.mayQuit(store))
            #expect(user.questions == 1)
            #expect(!store.hasUnsavedChanges)
        }
    }

    @Test func aCopyIsSavedElsewhereBeforeQuitting() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("StickyCopy-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try withLockedStore { store in
            // No folder chosen: back to the question.
            #expect(!User(.saveCopy, .cancel).mayQuit(store))
            // A folder that takes nothing: told, and back to the question.
            let wrong = User(.saveCopy, .cancel, folder: store.home.appendingPathComponent("notes"))
            #expect(!wrong.mayQuit(store))
            #expect(wrong.errors == 1 && wrong.questions == 2)

            let user = User(.saveCopy, folder: folder)
            #expect(user.mayQuit(store))
            #expect(user.questions == 1 && user.errors == 0)
            let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            #expect(names == ["chỉ có trong bộ nhớ 🥚.md"])
        }
    }

    @Test func anAppWithoutNotesQuitsAtOnce() {
        #expect(AppDelegate().applicationShouldTerminate(NSApplication.shared) == .terminateNow)
    }

    @Test func aMissingEarlierVersionIsNotCalledAnUnsavedNote() {
        let error = CocoaError(.fileWriteOutOfSpace)
        #expect(StoreAlerts.failure(error).title == "Your notes cannot be saved")
        let copy = StoreAlerts.failure(NoteStore.CopyError(underlying: error))
        #expect(copy.title == "An earlier version could not be kept")
        #expect(copy.text.contains("is saved"))
    }

    @Test func filesThatCannotBeReadAreNamedOnce() throws {
        #expect(StoreAlerts.unreadable([]) == nil)
        let files = (1...12).map { URL(fileURLWithPath: "/tmp/ghi chú \($0).md") }
        let alert = try #require(StoreAlerts.unreadable(files))
        #expect(alert.informativeText.contains("ghi chú 1.md\n"))
        #expect(alert.informativeText.hasSuffix("ghi chú 10.md\n…"))
        #expect(alert.buttons.map(\.title) == ["Show in Finder", "OK"])
    }
}
