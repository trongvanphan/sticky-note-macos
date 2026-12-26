import Foundation
import Testing
@testable import StickyCore

/// A notes folder of its own for each test.
private final class Home {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("StickyNoteTests-\(UUID().uuidString)")
    var notes: URL { url.appendingPathComponent("notes") }
    var attachments: URL { url.appendingPathComponent("attachments") }

    var trash: URL { url.appendingPathComponent("trash") }

    @MainActor func open() throws -> NoteStore {
        let store = try NoteStore(home: url)
        let trash = trash
        store.trash = { file in
            try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: file, to: trash.appendingPathComponent(file.lastPathComponent))
        }
        return store
    }

    func file(_ id: UUID, _ type: String) -> URL { notes.appendingPathComponent("\(id.uuidString).\(type)") }
    func text(_ id: UUID, _ type: String = "md") -> String? { try? String(contentsOf: file(id, type), encoding: .utf8) }
    func put(_ data: Data, _ name: String) throws {
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        try data.write(to: notes.appendingPathComponent(name))
    }
    func put(_ text: String, _ name: String) throws { try put(Data(text.utf8), name) }
    /// Makes every write to `notes` fail, as a full or locked disk does.
    func setWritable(_ isWritable: Bool) throws {
        try FileManager.default.setAttributes([.posixPermissions: isWritable ? 0o755 : 0o555], ofItemAtPath: notes.path)
    }

    deinit {
        try? setWritable(true)
        try? FileManager.default.removeItem(at: url)
    }
}

private func names(in folder: URL) -> Set<String> {
    Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
}
private func date(_ seconds: Double) -> Date { Date(timeIntervalSince1970: seconds) }
private func image(_ name: String, before text: String = "") -> RichText {
    RichText(text + "\u{FFFC}", spans: [.init(range: NSRange(location: text.utf16.count, length: 1), image: name)])
}
private let day: Double = 86_400
private let png = Data([0x89, 0x50, 0x4E, 0x47])

@MainActor private final class Listener { var changes: [NoteStore.Change] = [] }

@MainActor @Suite struct Saving {
    private let home = Home()

    @Test func aNoteIsTheSameAfterARestart() throws {
        let note = Note(
            created: date(1000), modified: date(2000.25), paper: .mint, layer: .floating,
            frame: CGRect(x: -300.5, y: 40, width: 300, height: 200), isOpen: false, isCollapsed: true,
            isTranslucent: true, isLocked: true, picture: "a.png", fontSize: 18, deleted: date(3000))
        let body = RichText("Đi chợ 🧺\n☐ sữa", spans: [.init(range: NSRange(location: 0, length: 6), style: .bold)])
        var store: NoteStore? = try home.open()
        store?.create(note, body: body)
        store?.flush()
        store = nil

        let reopened = try home.open()
        #expect(reopened[note.id] == note)
        #expect(reopened.body(of: note.id) == body)
    }

    @Test func theFilesAreTheDocumentedOnes() throws {
        let store = try home.open()
        let note = store.create(
            Note(created: date(0), frame: CGRect(x: 1, y: 2, width: 260, height: 240)), body: RichText("☑ sữa"))
        store.flush()
        #expect(names(in: home.notes) == ["\(note.id.uuidString).md", "\(note.id.uuidString).json"])
        #expect(home.text(note.id) == "- [x] sữa")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: home.file(note.id, "json"))) as? NSDictionary
        #expect(json == [
            "version": 2, "id": note.id.uuidString, "created": "1970-01-01T00:00:00.000Z",
            "modified": "1970-01-01T00:00:00.000Z", "paper": "yellow", "layer": "desktop",
            "frame": ["x": 1, "y": 2, "width": 260, "height": 240], "isOpen": true, "isCollapsed": false,
            "isTranslucent": false, "fontSize": 14, "deleted": NSNull(),
        ])
    }

    @Test func onlyWhatChangedIsWritten() throws {
        let store = try home.open()
        let id = store.create(Note(), body: RichText("một")).id
        store.flush()
        // A mark on the disk that any write would remove.
        try home.put("mark", "\(id.uuidString).md")
        store.update(id) { $0.paper = .sky }
        store.flush()
        #expect(home.text(id) == "mark")
        #expect(home.text(id, "json")?.contains("sky") == true)

        try home.put("mark", "\(id.uuidString).json")
        store.flush()
        store.update(id) { $0.paper = .sky }
        store.setBody(RichText("một"), of: id)
        store.flush()
        #expect(home.text(id) == "mark")
        #expect(home.text(id, "json") == "mark")
    }

    @Test(.timeLimit(.minutes(1))) func savesByItselfWhileTypingGoesOn() async throws {
        let store = try home.open()
        let id = store.create(Note()).id
        var typed = ""
        while (home.text(id) ?? "").isEmpty {
            typed += "a"
            store.setBody(RichText(typed), of: id)
            await Task.yield()
        }
        #expect(home.text(id)?.allSatisfy { $0 == "a" } == true)
        // The state may still be on its way, and the folder is about to be removed.
        store.flush()
    }

    @Test func aFailedWriteIsReportedOnceAndMadeUpFor() throws {
        let store = try home.open()
        var errors = 0
        store.onError = { _ in errors += 1 }
        let id = store.create(Note(), body: RichText("một")).id
        store.flush()

        try home.setWritable(false)
        store.setBody(RichText("hai"), of: id)
        store.flush()
        store.flush()
        store.update(id) { $0.paper = .pink }
        store.flush()
        #expect(errors == 1)
        #expect(home.text(id) == "một")
        #expect(store.body(of: id).string == "hai")

        try home.setWritable(true)
        store.flush()
        #expect(home.text(id) == "hai")
        #expect(home.text(id, "json")?.contains("pink") == true)

        try home.setWritable(false)
        store.setBody(RichText("ba"), of: id)
        store.flush()
        #expect(errors == 2, "a new run of failures is told again")
    }

    @Test(.timeLimit(.minutes(1))) func aFailedWriteIsTriedAgainOnTheNextChange() async throws {
        let store = try home.open()
        let first = store.create(Note(), body: RichText("một")).id
        let second = store.create(Note(), body: RichText("hai")).id
        store.flush()
        var errors = 0
        store.onError = { _ in errors += 1 }
        try home.setWritable(false)
        store.setBody(RichText("một!"), of: first)
        while errors == 0 { await Task.yield() }

        try home.setWritable(true)
        store.update(second) { $0.paper = .pink }
        while home.text(first) != "một!" { await Task.yield() }
        store.flush()
        #expect(errors == 1)
    }

    @Test func theStoreSaysWhetherChangesAreUnsaved() throws {
        let store = try home.open()
        #expect(!store.hasUnsavedChanges)
        let id = store.create(Note(), body: RichText("một")).id
        #expect(store.hasUnsavedChanges)
        store.flush()
        #expect(!store.hasUnsavedChanges)
        try home.setWritable(false)
        store.setBody(RichText("hai"), of: id)
        store.flush()
        #expect(store.hasUnsavedChanges)
        try home.setWritable(true)
        store.flush()
        #expect(!store.hasUnsavedChanges)
    }

    @Test(.timeLimit(.minutes(1))) func aRunningWriteIsUnsaved() async throws {
        let store = try home.open()
        store.create(Note(), body: RichText("một"))
        while store.hasUnsavedChanges { await Task.yield() }
        // Said to be saved, so it is.
        let id = try #require(store.notes.first?.id)
        #expect(home.text(id) == "một" && home.text(id, "json") != nil)
    }

    @Test func aRemovalThatFailedIsMadeUpFor() throws {
        let store = try home.open()
        let id = store.create(Note(), body: RichText("một")).id
        store.flush()
        try home.setWritable(false)
        store.remove(id)
        store.flush()
        #expect(home.text(id) == "một")
        try home.setWritable(true)
        store.flush()
        #expect(names(in: home.notes) == [])
    }

    @Test func aFolderThatWasRemovedIsMadeAgain() throws {
        let store = try home.open()
        try FileManager.default.removeItem(at: home.url)
        let id = store.create(Note(), body: RichText("một")).id
        store.flush()
        #expect(home.text(id) == "một")
    }

    @Test func aSecondStoreIsRefusedUntilTheFirstIsGone() throws {
        var first: NoteStore? = try home.open()
        first?.create(Note(), body: RichText("một"))
        #expect(throws: NoteStore.StoreError.inUse) { try home.open() }
        #expect(throws: NoteStore.StoreError.inUse) { try home.open() }
        first?.flush()
        first = nil
        #expect(try home.open().notes.count == 1)
    }
}

@MainActor @Suite struct Loading {
    private let home = Home()
    private let id = UUID()

    @Test func aBodyWithoutStateIsANote() throws {
        try home.put("- [ ] sữa", "\(id.uuidString).md")
        let store = try home.open()
        #expect(store.body(of: id).string == "☐ sữa")
        #expect(store[id]?.paper == .yellow)
        #expect(store[id]?.isOpen == true)
        #expect(store[id]?.deleted == nil)
    }

    @Test func corruptStateNeverHidesTheBodyAndIsLeftAlone() throws {
        try home.put("sữa", "\(id.uuidString).md")
        try home.put("{ \"paper\": \"pi", "\(id.uuidString).json")
        let store = try home.open()
        store.flush()
        #expect(store.body(of: id).string == "sữa")
        #expect(store[id]?.paper == .yellow)
        #expect(home.text(id, "json") == "{ \"paper\": \"pi")
    }

    @Test func oneBadValueCostsOnlyItself() throws {
        try home.put("sữa", "\(id.uuidString).md")
        try home.put("""
            { "id": "something else", "paper": "tartan", "layer": "floating", "isOpen": "maybe", "isCollapsed": true,
              "created": "2026-12-25T10:00:00Z", "modified": 5, "fontSize": 400,
              "frame": {"x": 1, "y": 2, "width": -5, "height": 90}, "new": [1] }
            """, "\(id.uuidString).json")
        let note = try #require(try home.open()[id])
        #expect(note.paper == .yellow)
        #expect(note.layer == .floating)
        #expect(note.isOpen)
        #expect(note.isCollapsed)
        #expect(note.created == date(1_798_192_800))
        #expect(note.fontSize == 28)
        #expect(note.frame == CGRect(x: 0, y: 0, width: 260, height: 240))
    }

    @Test func aFileThatIsNotTextIsSkippedAndNeverTouched() throws {
        let bytes = Data([0xFF, 0xFE, 0x00, 0xD8])
        let good = UUID()
        try home.put(bytes, "\(id.uuidString).md")
        try home.put(bytes, "latin.md")
        try home.put("sữa", "\(good.uuidString).md")
        let store = try home.open()
        #expect(store.notes.map(\.id) == [good])
        // Even a note that asks for the same id does not get the file.
        let other = store.create(Note(id: id), body: RichText("mới"))
        store.remove(id)
        store.flush()
        #expect(other.id != id)
        #expect(home.text(other.id) == "mới")
        #expect(try Data(contentsOf: home.file(id, "md")) == bytes)
        #expect(try Data(contentsOf: home.notes.appendingPathComponent("latin.md")) == bytes)
    }

    @Test func filesThatCannotBeReadAreNamed() throws {
        let lone = Data([0xFF, 0xFE, 0x00, 0xD8])
        try home.put(lone, "\(id.uuidString).md")
        try home.put(Data([0x50, 0x68, 0xF4]), "latin.md")
        // UTF-32 begins like UTF-16.
        try home.put(Data([0xFF, 0xFE, 0, 0, 0x61, 0, 0, 0]), "utf32.md")
        try home.put("sữa", "good.md")
        try FileManager.default.createDirectory(at: home.notes.appendingPathComponent("folder.md"), withIntermediateDirectories: true)
        let store = try home.open()
        #expect(store.unreadableFiles.map(\.lastPathComponent).sorted() == ["\(id.uuidString).md", "latin.md", "utf32.md"].sorted())
        #expect(store.notes.count == 1)
    }

    @Test(arguments: [String.Encoding.utf16LittleEndian, .utf16BigEndian])
    func aNoteInUTF16IsReadAndItsBytesAreKeptWhenItChanges(encoding: String.Encoding) throws {
        let mark: [UInt8] = encoding == .utf16LittleEndian ? [0xFF, 0xFE] : [0xFE, 0xFF]
        let bytes = try Data(mark) + #require("- [ ] sữa 🥛".data(using: encoding))
        try home.put(bytes, "\(id.uuidString).md")
        let store = try home.open()
        #expect(store.body(of: id).string == "☐ sữa 🥛")
        #expect(store.unreadableFiles.isEmpty)
        store.update(id) { $0.paper = .pink }
        store.flush()
        #expect(try Data(contentsOf: home.file(id, "md")) == bytes)

        store.setBody(RichText("☐ sữa 🥛 tươi"), of: id)
        store.flush()
        #expect(home.text(id) == "- [ ] sữa 🥛 tươi")
        let folder = home.url.appendingPathComponent("revisions/\(id.uuidString)")
        let copy = try #require(names(in: folder).first)
        #expect(try Data(contentsOf: folder.appendingPathComponent(copy)) == bytes)
        #expect(store.revisions(of: id).map(\.preview) == ["☐ sữa 🥛"])
    }

    @Test func aFileDroppedIntoTheFolderBecomesANoteOnce() throws {
        try home.put("\u{FEFF}Phở\r\nBún", "Món ăn.md")
        var store: NoteStore? = try home.open()
        let id = try #require(store?.notes.first?.id)
        #expect(store?.body(of: id).string == "Phở\nBún")
        #expect(names(in: home.notes) == ["\(id.uuidString).md"])
        #expect(try Data(contentsOf: home.file(id, "md")) == Data("\u{FEFF}Phở\r\nBún".utf8), "the bytes are the person's until the note is edited")
        store = nil
        store = try home.open()
        #expect(store?.notes.map(\.id) == [id])
    }

    @Test func aDroppedFileThatCannotBeRenamedWaits() throws {
        try home.put("Phở", "Món ăn.md")
        try home.setWritable(false)
        var store: NoteStore? = try home.open()
        #expect(store?.notes.count == 0)
        store = nil
        try home.setWritable(true)
        store = try home.open()
        #expect(store?.notes.count == 1)
    }

    @Test func otherFilesAreIgnored() throws {
        try home.put("x", ".hidden.md")
        try home.put("x", "readme.txt")
        try home.put("{}", "\(id.uuidString).json")
        try FileManager.default.createDirectory(at: home.notes.appendingPathComponent("folder.md"), withIntermediateDirectories: true)
        #expect(try home.open().notes.isEmpty)
        #expect(names(in: home.notes) == [".hidden.md", "readme.txt", "\(id.uuidString).json", "folder.md"])
    }
}

@MainActor @Suite struct Changing {
    private let home = Home()

    @Test func newestEditIsFirst() throws {
        let store = try home.open()
        let old = store.create(Note(created: date(100)), body: RichText("cũ")).id
        let new = store.create(Note(created: date(200)), body: RichText("mới")).id
        #expect(store.notes.map(\.id) == [new, old])
        store.update(old) { $0.paper = .pink }
        #expect(store.notes.map(\.id) == [new, old], "a new look is not an edit")
        store.setBody(RichText("cũ mà mới"), of: old)
        #expect(store.notes.map(\.id) == [old, new])
    }

    @Test func everyChangeIsToldOnce() throws {
        let store = try home.open()
        let listener = Listener()
        store.observe(listener) { [unowned listener] in listener.changes.append($0) }
        let id = store.create(Note(), body: RichText("một")).id
        store.update(id) { $0.paper = .sky; $0.layer = .normal }
        store.update(id) { $0.paper = .sky }
        store.setBody(RichText("hai"), of: id)
        store.setBody(RichText("hai"), of: id)
        store.close(id)
        store.close(id)
        store.delete(id)
        store.delete(id)
        store.restore(id)
        store.restore(id)
        store.remove(id)
        store.remove(id)
        store.flush()
        #expect(listener.changes == [
            .created(id), .state(id), .body(id), .state(id), .state(id), .state(id), .removed(id),
        ])
    }

    @Test func observersAreNotKeptAlive() throws {
        let store = try home.open()
        var calls = 0
        var listener: Listener? = Listener()
        store.observe(try #require(listener)) { _ in calls += 1 }
        store.create(Note())
        listener = nil
        store.create(Note())
        #expect(calls == 1)
    }

    @Test func closingKeepsALockedNoteThatIsEmpty() throws {
        let store = try home.open()
        let id = store.create(Note(isLocked: true)).id
        store.close(id)
        #expect(store[id]?.isOpen == false && store[id]?.deleted == nil)
    }

    @Test func closingKeepsANoteAndRemovesAnEmptyOne() throws {
        let store = try home.open()
        let kept = store.create(Note(), body: RichText("sữa")).id
        let picture = store.create(Note(), body: image("x.png")).id
        let blank = store.create(Note(), body: RichText(" \n\t☐ ")).id
        store.flush()
        for id in [kept, picture, blank] { store.close(id) }
        store.flush()
        #expect(store[kept]?.isOpen == false)
        #expect(store[picture]?.isOpen == false)
        #expect(store[blank] == nil)
        #expect(home.text(blank) == nil)
        #expect(home.text(blank, "json") == nil)
        #expect(home.text(kept) == "sữa")
    }

    @Test func deletedNotesCanComeBackFor30Days() throws {
        let store = try home.open()
        let first = store.create(Note(), body: RichText("một")).id
        let second = store.create(Note(), body: RichText("hai")).id
        let empty = store.create(Note()).id
        // After the bodies are written: a later edit would give 30 more days.
        let start = Date() + 60
        store.delete(first, now: start)
        store.delete(second, now: start + day)
        store.delete(first, now: start + 20 * day)
        store.delete(empty)
        #expect(store.notes.isEmpty)
        #expect(store.deletedNotes.map(\.id) == [second, first])
        #expect(store[first]?.isOpen == false)

        store.removeExpired(now: start + 30 * day)
        #expect(store.deletedNotes.map(\.id) == [second, first])
        store.removeExpired(now: start + 30 * day + 1)
        #expect(store.deletedNotes.map(\.id) == [second])
        #expect(home.text(first) == nil)

        store.restore(second)
        #expect(store.notes.map(\.id) == [second])
        #expect(store[second]?.isOpen == true)
        #expect(store.deletedNotes.isEmpty)
    }

    @Test func aTakenIdIsNotReplaced() throws {
        let store = try home.open()
        let first = store.create(Note(), body: RichText("một"))
        let second = store.create(first, body: RichText("hai"))
        #expect(second.id != first.id)
        #expect(store.body(of: first.id).string == "một")
        #expect(store.body(of: second.id).string == "hai")
    }

    @Test func searchIgnoresCaseAndAccents() throws {
        let store = try home.open()
        let street = store.create(Note(created: date(3)), body: RichText("Phở ngon ở ĐƯỜNG Lê Lợi")).id
        let milk = store.create(Note(created: date(2)), body: RichText("Mua sữa\n☐ đường")).id
        let gone = store.create(Note(created: date(1)), body: RichText("Đường cũ")).id
        store.delete(gone)
        func found(_ query: String, deleted: Bool = false) -> [UUID] {
            store.search(query, deleted: deleted).map(\.id)
        }
        #expect(found("duong") == [street, milk])
        #expect(found("ĐƯỜNG") == [street, milk])
        #expect(found("đuong  PHO") == [street])
        #expect(found("lê sữa") == [])
        #expect(found("  ") == [street, milk])
        #expect(found("duong", deleted: true) == [gone])
        store.setBody(RichText("Mua gạo"), of: milk)
        #expect(found("duong") == [street])
        #expect(found("gao") == [milk])
    }
}

/// What the user never saw, or what has no copy, is not removed for good.
@MainActor @Suite struct RemovingForGood {
    private let home = Home()

    private func versions(_ id: UUID) -> Set<String> { names(in: home.url.appendingPathComponent("revisions/\(id.uuidString)")) }
    /// `revisions/` cannot be made, while `notes/` takes every change.
    private func setCopiesPossible(_ isPossible: Bool) throws {
        try FileManager.default.setAttributes([.posixPermissions: isPossible ? 0o755 : 0o555], ofItemAtPath: home.url.path)
    }

    @Test func aTextFromAnotherProgramGoesToTheTrash() throws {
        let store = try home.open()
        let id = store.create(Note(), body: RichText("một")).id
        let unchanged = store.create(Note(), body: RichText("hai")).id
        store.delete(id)
        store.delete(unchanged)
        store.flush()
        try home.put("sửa ở nơi khác", "\(id.uuidString).md")
        store.remove(id)
        store.remove(unchanged)
        store.flush()
        #expect(names(in: home.notes) == [])
        #expect(names(in: home.trash) == ["\(id.uuidString).md"])
        #expect(try String(contentsOf: home.trash.appendingPathComponent("\(id.uuidString).md"), encoding: .utf8) == "sửa ở nơi khác")
    }

    @Test func withoutATrashATextFromAnotherProgramStays() throws {
        let store = try home.open()
        store.trash = { _ in throw CocoaError(.featureUnsupported) }
        var errors = 0
        store.onError = { _ in errors += 1 }
        let id = store.create(Note(), body: RichText("một")).id
        store.flush()
        try home.put("sửa ở nơi khác", "\(id.uuidString).md")
        store.remove(id)
        store.flush()
        #expect(home.text(id) == "sửa ở nơi khác")
        #expect(errors == 1)
    }

    @Test func aDeletedNoteEditedWhileTheAppWasClosedGetsAnother30Days() throws {
        var store: NoteStore? = try home.open()
        let id = try #require(store?.create(Note(), body: RichText("một")).id)
        store?.delete(id, now: Date() - 31 * day)
        store?.flush()
        store = nil
        try home.put("sửa ở nơi khác", "\(id.uuidString).md")

        store = try home.open()
        let launch = Date() + 60
        store?.removeExpired(now: launch)
        store?.flush()
        #expect(home.text(id) == "sửa ở nơi khác")
        #expect(store?.deletedNotes.map(\.id) == [id])
        #expect(store?[id]?.deleted == launch)
        store?.removeExpired(now: launch + 30 * day)
        #expect(store?.deletedNotes.map(\.id) == [id])
        store?.removeExpired(now: launch + 30 * day + 1)
        #expect(store?.deletedNotes.isEmpty == true)
        #expect(home.text(id) == nil)
    }

    /// Our own last save is not an edit after the deletion, also when the state was read from its file, which has only milliseconds.
    @Test func aNoteDeletedRightAfterTypingGoesAfter30Days() throws {
        var store: NoteStore? = try home.open()
        for number in 1...30 {
            let id = try #require(store?.create(Note(), body: RichText("một")).id)
            store?.flush()
            store?.setBody(RichText(number.isMultiple(of: 2) ? "" : "hai"), of: id)
            store?.delete(id)
        }
        store?.flush()
        store = nil
        store = try home.open()
        #expect(store?.deletedNotes.count == 30)
        store?.removeExpired(now: Date() + 30 * day + 1)
        #expect(store?.deletedNotes.count == 0)
    }

    @Test(arguments: ["sửa ở nơi khác", "", "- [ ] \n"]) func anEmptyNoteWithTextOnDiskIsKeptWhenItIsClosed(text: String) throws {
        let store = try home.open()
        let id = store.create(Note()).id
        store.flush()
        try home.put(text, "\(id.uuidString).md")
        store.close(id)
        store.flush()
        #expect((store[id]?.deleted != nil) == (text == "sửa ở nơi khác"))
        #expect(home.text(id) == (text == "sửa ở nơi khác" ? text : nil))
    }

    @Test func anEmptiedNoteIsKeptWhenItsTextCouldNotBeCopied() throws {
        let store = try home.open()
        let id = store.create(Note(), body: RichText("Mật khẩu wifi")).id
        store.flush()
        try setCopiesPossible(false)
        defer { try? setCopiesPossible(true) }
        store.setBody(RichText(), of: id)
        store.flush()
        #expect(!store.hasUnsavedChanges)
        // Nothing to copy this time, but the text before is still without a copy.
        store.setBody(RichText(" "), of: id)
        store.close(id)
        #expect(store[id]?.deleted != nil)
    }

    @Test func aFailedCopyIsReportedWhileAnotherNoteCannotBeSaved() throws {
        let store = try home.open()
        var errors: [any Error] = []
        store.onError = { errors.append($0) }
        let stuck = store.create(Note(), body: RichText("một")).id
        let id = store.create(Note(), body: RichText("hai")).id
        store.flush()
        // Nothing can be written in place of a folder.
        try FileManager.default.removeItem(at: home.file(stuck, "json"))
        try FileManager.default.createDirectory(at: home.file(stuck, "json").appendingPathComponent("x"), withIntermediateDirectories: true)
        store.update(stuck) { $0.paper = .pink }
        store.flush()
        #expect(errors.count == 1)
        try setCopiesPossible(false)
        defer { try? setCopiesPossible(true) }
        store.setBody(RichText(), of: id)
        store.flush()
        store.flush()
        #expect(errors.count == 2 && errors.last is NoteStore.CopyError)
    }

    @Test func aNoteThatCannotBeRemovedKeepsItsVersions() throws {
        var store: NoteStore? = try home.open()
        let id = try #require(store?.create(Note(), body: RichText("một")).id)
        store?.flush()
        store?.setBody(RichText("hai"), of: id)
        store?.flush()
        #expect(versions(id).count == 1)
        try home.setWritable(false)
        store?.remove(id)
        store?.flush()
        store = nil
        try home.setWritable(true)
        store = try home.open()
        #expect(store?.body(of: id).string == "hai")
        #expect(store?.revisions(of: id).map(\.preview) == ["một"])
    }
}

@MainActor @Suite struct Images {
    private let home = Home()

    @Test func onlyImagesThatNobodyNeedsAreRemoved() throws {
        var store: NoteStore? = try home.open()
        var used: [String] = []
        for _ in 0..<5 { used.append(try #require(try store?.addImage(png))) }
        let open = try #require(store?.create(Note(), body: image(used[0], before: "Ảnh ")).id)
        let deleted = try #require(store?.create(Note(), body: image(used[1])).id)
        let expired = try #require(store?.create(Note(), body: image(used[2])).id)
        let start = Date() + 60
        store?.delete(deleted, now: start + 20 * day)
        store?.delete(expired, now: start)
        try png.write(to: home.attachments.appendingPathComponent("holiday.png"))

        store?.removeExpired(now: start + 40 * day)
        #expect(names(in: home.attachments) == Set(used + ["holiday.png"]), "undo may bring back this session's images")
        store = nil

        store = try home.open()
        // Read the text of one note and not of the other.
        #expect(store?.body(of: open) == image(used[0], before: "Ảnh "))
        store?.removeExpired(now: start + 40 * day)
        #expect(names(in: home.attachments) == [used[0], used[1], "holiday.png"])
        #expect(names(in: home.trash) == Set(used[2...]), "they can be taken back")
        #expect(try Data(contentsOf: #require(store?.imageURL(used[0]))) == png)

        // Taken out of the text in this session: undo can still bring it back.
        store?.setBody(RichText("Ảnh"), of: open)
        store?.removeExpired(now: start + 40 * day)
        #expect(names(in: home.attachments) == [used[0], used[1], "holiday.png"])
        store = nil

        store = try home.open()
        store?.removeExpired(now: start + 40 * day)
        #expect(names(in: home.attachments) == [used[0], used[1], "holiday.png"], "an earlier version names it (ADR 0007)")
    }

    private func link(_ name: String) -> RichText {
        RichText("Hợp đồng.pdf", spans: [.init(range: NSRange(location: 0, length: 12), link: Markdown.link(toAttachment: name))])
    }
    private func file(_ type: String) throws -> URL {
        let file = home.url.appendingPathComponent("nguồn.\(type)")
        try Data(type.utf8).write(to: file)
        return file
    }

    @Test func filesGoLikeImagesOnlyWhenNobodyNeedsThem() throws {
        var store: NoteStore? = try home.open()
        var files: [String] = []
        for type in ["pdf", "PDF", "m4a", "pdf"] { files.append(try #require(try store?.addFile(file(type)))) }
        #expect(try store?.addFile(file("exe")) == nil)
        let read = try #require(store?.create(Note(), body: link(files[0])).id)
        store?.create(Note(), body: link(files[1]))
        let edited = try #require(store?.create(Note(), body: link(files[2])).id)
        store?.flush()
        store?.setBody(RichText("bỏ rồi"), of: edited)
        store?.removeExpired()
        #expect(names(in: home.attachments).count == 4, "undo may bring them back")
        store = nil

        store = try home.open()
        // Open notes have been read when the clean-up runs; the address is then not in the text any more.
        #expect(store?.body(of: read) == link(files[0]))
        store?.removeExpired()
        #expect(names(in: home.attachments) == Set(files[..<3]), "one is in an earlier version")
        #expect(names(in: home.trash) == [files[3]])
    }

    @Test func onlyOurOwnNamesAreFiles() {
        let id = UUID().uuidString
        #expect(Markdown.attachmentName(ofLink: "../attachments/\(id).pdf") == "\(id).pdf")
        #expect(Markdown.attachmentName(ofLink: "../attachments/\(id).m4a") == "\(id).m4a")
        for bad in ["../attachments/a.pdf", "../attachments/\(id).app", "../attachments/../\(id).pdf", "\(id).pdf", "https://a.vn/\(id).pdf"] {
            #expect(Markdown.attachmentName(ofLink: bad) == nil, "\(bad)")
        }
    }

    @Test func anExportHasTheFilesToo() throws {
        let store = try home.open()
        let name = try #require(try store.addFile(file("pdf")))
        store.create(Note(), body: link(name))
        let folder = home.url.appendingPathComponent("xuất")
        #expect(try store.export(to: folder) == 1)
        #expect(names(in: folder.appendingPathComponent("attachments")) == [name])
        let text = try String(contentsOf: folder.appendingPathComponent("Hợp đồng.pdf.md"), encoding: .utf8)
        #expect(text == "[Hợp đồng.pdf](attachments/\(name))")
    }

    @Test func noImageIsRemovedWhileANoteCannotBeRead() throws {
        let name = UUID().uuidString + ".png"
        try home.put(Data([0xFF, 0xFE, 0x00]), "\(UUID().uuidString).md")
        let store = try home.open()
        try png.write(to: home.attachments.appendingPathComponent(name))
        store.removeExpired()
        #expect(names(in: home.attachments) == [name])
    }

    @Test func imagesStayWhenTheNotesFolderIsMissing() throws {
        var store: NoteStore? = try home.open()
        let name = try #require(try store?.addImage(png))
        store?.create(Note(), body: image(name))
        store?.flush()
        store = nil
        try FileManager.default.removeItem(at: home.notes)
        store = try home.open()
        // The note that welcomes a new user must not count.
        store?.create(Note(), body: RichText("Chào"))
        store?.removeExpired()
        #expect(names(in: home.attachments) == [name])
    }

    @Test func imagesStayWithoutATrash() throws {
        let name = UUID().uuidString + ".png"
        try home.put("sữa", "\(UUID().uuidString).md")
        let store = try home.open()
        store.trash = { _ in throw CocoaError(.featureUnsupported) }
        try png.write(to: home.attachments.appendingPathComponent(name))
        store.removeExpired()
        #expect(names(in: home.attachments) == [name])
    }

    @Test func anImageNameCannotLeaveTheFolder() throws {
        let store = try home.open()
        #expect(store.imageURL("../../secret.png").path == home.attachments.appendingPathComponent("secret.png").path)
    }
}

@MainActor @Suite struct Exporting {
    private let home = Home()
    private let target = Home()

    private func text(_ name: String) -> String? {
        try? String(contentsOf: target.url.appendingPathComponent(name), encoding: .utf8)
    }

    @Test func filesAreNamedAfterTheirTitles() throws {
        let store = try home.open()
        for (index, body) in ["Đi chợ: sữa/đường\nthêm", "Họp", "họp", "..ẩn", "☐ ", String(repeating: "👨‍👩‍👧", count: 90)].enumerated() {
            store.create(Note(created: date(Double(100 - index))), body: RichText(body))
        }
        store.delete(store.create(Note(), body: RichText("Đã xoá")).id)
        #expect(try store.export(to: target.url) == 6)
        let files = names(in: target.url)
        #expect(files.count == 6)
        #expect(text("Đi chợ sữađường.md") == "Đi chợ: sữa/đường\nthêm")
        #expect(text("Họp.md") == "Họp")
        #expect(text("họp 2.md") == "họp")
        #expect(text("ẩn.md") == "..ẩn")
        #expect(text("Note.md") != nil)
    }

    @Test func aSecondExportReplacesNothing() throws {
        let store = try home.open()
        let id = store.create(Note(), body: RichText("Họp")).id
        #expect(try store.export(to: target.url) == 1)
        store.setBody(RichText("Họp\nmới"), of: id)
        #expect(try store.export(to: target.url) == 1)
        #expect(text("Họp.md") == "Họp")
        #expect(text("Họp 2.md") == "Họp\nmới")
    }

    @Test func aRescueHasDeletedNotesTooAndNeedsNoImages() throws {
        let store = try home.open()
        let name = try store.addImage(png)
        store.create(Note(created: date(2)), body: image(name, before: "Ảnh "))
        store.create(Note(created: date(1)), body: RichText("sau ảnh"))
        store.delete(store.create(Note(), body: RichText("Đã xoá")).id)
        // An image that is there and cannot be read.
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: store.imageURL(name).path)
        #expect(throws: (any Error).self) { try store.export(to: target.url, includingDeleted: true) }
        #expect(text("Ảnh.md") != nil)
        #expect(text("sau ảnh.md") == "sau ảnh")
        #expect(text("Đã xoá.md") == "Đã xoá")
    }

    @Test func imagesComeAlong() throws {
        let store = try home.open()
        let name = try store.addImage(png)
        store.create(Note(), body: image(name, before: "Ảnh "))
        store.create(Note(), body: image("missing.png", before: "Mất "))
        store.create(Note(), body: image("my photo.png", before: "Dấu cách "))
        #expect(try store.export(to: target.url) == 3)
        #expect(text("Ảnh.md") == "Ảnh ![](attachments/\(name))")
        #expect(text("Dấu cách.md") == "Dấu cách ![](<attachments/my photo.png>)")
        #expect(text("Mất.md") == "Mất ![](attachments/missing.png)")
        #expect(try Data(contentsOf: target.attachments.appendingPathComponent(name)) == png)
        #expect(names(in: target.attachments) == [name])
    }
}

/// F-28, F-29, F-30.
@MainActor @Suite struct PicturesLocksAndOrder {
    private let home = Home()

    @Test func aPictureOnAnyNoteIsKeptAndAReplacedOneGoesToTheTrash() throws {
        var (old, new, deleted) = ("", "", "")
        do {
            let store = try home.open()
            (old, new, deleted) = (try store.addImage(png), try store.addImage(png), try store.addImage(png))
            let id = store.create(Note(picture: old), body: RichText("a")).id
            // As somebody may have written it by hand: the disk does not care about case.
            store.create(Note(picture: deleted.lowercased(), deleted: Date()), body: RichText("b"))
            store.update(id) { $0.picture = new }
            store.flush()
        }
        try home.open().removeExpired()
        #expect(names(in: home.attachments) == [new, deleted])
        #expect(names(in: home.trash) == [old])
    }

    @Test func noPictureGoesWhileAStateCannotBeRead() throws {
        var picture = ""
        do {
            let store = try home.open()
            picture = try store.addImage(png)
            let id = store.create(Note(picture: picture), body: RichText("a")).id
            store.flush()
            try home.put("{ damaged", "\(id.uuidString).json")
        }
        let store = try home.open()
        store.removeExpired()
        #expect(names(in: home.attachments) == [picture])
        #expect(store.unreadableFiles.isEmpty)
    }

    @Test func noPictureGoesWhileAStateCannotBeOpened() throws {
        var (picture, state) = ("", URL(fileURLWithPath: "/"))
        do {
            let store = try home.open()
            picture = try store.addImage(png)
            state = home.file(store.create(Note(picture: picture), body: RichText("a")).id, "json")
            store.flush()
        }
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: state.path)
        let store = try home.open()
        store.removeExpired()
        #expect(names(in: home.attachments) == [picture])
    }

    @Test func aPictureNameNeverLeadsOutOfTheFolder() throws {
        let id = UUID()
        try home.put("a", "\(id.uuidString).md")
        try home.put(#"{"version": 2, "picture": "../notes/x.png", "isLocked": "yes"}"#, "\(id.uuidString).json")
        let note = try #require(try home.open()[id])
        #expect(note.picture == nil)
        #expect(!note.isLocked)
    }

    @Test func aNoteWithOnlyAPictureIsNotEmpty() throws {
        let store = try home.open()
        let id = store.create(Note(picture: "a.png")).id
        store.close(id)
        #expect(store[id]?.isOpen == false)
        #expect(store[id]?.deleted == nil)
        store.delete(id)
        #expect(store[id]?.deleted != nil)
    }

    @Test func aCopyWithAnotherIdKeepsPictureAndLock() throws {
        let store = try home.open()
        let note = store.create(Note(isLocked: true, picture: "a.png"))
        let copy = store.create(note)
        #expect(copy.id != note.id)
        #expect(copy.isLocked)
        #expect(copy.picture == "a.png")
    }

    @Test func aLockedNoteKeepsItsTextWhenAVersionIsRestored() throws {
        let store = try home.open()
        let id = store.create(Note(), body: RichText("một đoạn văn dài hơn bốn mươi ký tự để được giữ lại")).id
        store.flush()
        store.setBody(RichText("mới"), of: id)
        store.flush()
        let version = try #require(store.revisions(of: id).first?.id)
        store.update(id) { $0.isLocked = true }
        store.restoreRevision(version, of: id)
        #expect(store.body(of: id).string == "mới")
        store.update(id) { $0.isLocked = false }
        store.restoreRevision(version, of: id)
        #expect(store.body(of: id).string != "mới")
    }

    @Test func notesAreSortedAndNarrowedByPaper() throws {
        let store = try home.open()
        for (title, created, modified, paper) in [("Đi chợ", 3, 10, Paper.sky), ("ăn sáng", 1, 30, .pink), ("", 4, 40, .sky), ("Bánh 10", 2, 20, .sky), ("Bánh 9", 5, 5, .mint)] {
            store.create(Note(created: date(Double(created)), modified: date(Double(modified)), paper: paper), body: RichText(title))
        }
        func titles(_ order: NoteOrder, _ paper: Paper? = nil, _ query: String = "") -> [String] {
            store.search(query, paper: paper, order: order).map { store.body(of: $0.id).string }
        }
        #expect(titles(.edited) == ["", "ăn sáng", "Bánh 10", "Đi chợ", "Bánh 9"])
        #expect(titles(.created) == ["Bánh 9", "", "Đi chợ", "Bánh 10", "ăn sáng"])
        #expect(titles(.title) == ["ăn sáng", "Bánh 9", "Bánh 10", "Đi chợ", ""])
        #expect(titles(.title, .sky) == ["Bánh 10", "Đi chợ", ""])
        #expect(titles(.edited, .sky, "banh") == ["Bánh 10"])
    }
}
