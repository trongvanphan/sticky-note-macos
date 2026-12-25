import Foundation
import Testing
@testable import StickyCore

/// A notes folder of its own, and a clock that only the test moves.
@MainActor private final class Desk {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent("StickyNoteTests-\(UUID().uuidString)")
    var now = noon

    func open() throws -> NoteStore {
        let store = try NoteStore(home: home)
        store.now = { [unowned self] in now }
        store.trash = { try FileManager.default.removeItem(at: $0) }
        return store
    }
    func folder(_ id: UUID) -> URL { home.appendingPathComponent("revisions/\(id.uuidString)") }
    func body(_ id: UUID) -> URL { home.appendingPathComponent("notes/\(id.uuidString).md") }
    func files(_ id: UUID) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder(id).path)) ?? []).sorted()
    }
    func put(_ data: Data, _ name: String, of id: UUID) throws {
        try FileManager.default.createDirectory(at: folder(id), withIntermediateDirectories: true)
        try data.write(to: folder(id).appendingPathComponent(name))
    }
    func put(_ text: String, _ name: String, of id: UUID) throws { try put(Data(text.utf8), name, of: id) }

    deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: home.appendingPathComponent("notes").path)
        try? FileManager.default.removeItem(at: home)
    }
}

/// 2026-12-25 12:00:00 UTC
private let noon = Date(timeIntervalSince1970: 1_798_200_000)
private let minute: Double = 60
private let day: Double = 86_400
/// 49 characters.
private let shopping = "Đi chợ 🧺 mua sữa, đường, trứng, gạo, cà phê, muối"

@MainActor private extension NoteStore {
    /// Changes the text and saves it, as the timer does.
    func save(_ text: String, _ id: UUID) {
        setBody(RichText(text), of: id)
        flush()
    }
    func previews(_ id: UUID) -> [String] { revisions(of: id).map(\.preview) }
}

@MainActor @Suite struct RevisionTests {
    private let desk = Desk()

    /// A note whose first copy, "một", was made at noon. The text is now `text`.
    private func note(_ store: NoteStore, _ text: String) -> UUID {
        let id = store.create(Note(), body: RichText("một")).id
        store.flush()
        store.save(text, id)
        return id
    }

    // MARK: When a copy is made

    @Test func theFirstOverwriteKeepsWhatWasThere() throws {
        let store = try desk.open()
        let id = store.create(Note(), body: RichText("☐ sữa", spans: [.init(range: NSRange(location: 2, length: 3), style: .bold)])).id
        store.flush()
        #expect(store.revisions(of: id) == [])
        store.save("gạo", id)
        #expect(desk.files(id) == ["2026-12-25T120000.000Z.md"])
        #expect(try String(contentsOf: desk.folder(id).appendingPathComponent("2026-12-25T120000.000Z.md"), encoding: .utf8) == "- [ ] **sữa**")
        #expect(store.revisions(of: id) == [.init(id: "2026-12-25T120000.000Z.md", date: noon, preview: "☐ sữa")])
        #expect(store.revisionBody("2026-12-25T120000.000Z.md", of: id)
            == RichText("☐ sữa", spans: [.init(range: NSRange(location: 2, length: 3), style: .bold)]))
    }

    @Test func anotherCopyIsMadeAfterMoreThanTenMinutes() throws {
        let store = try desk.open()
        let id = note(store, "hai")
        desk.now = noon + 10 * minute
        store.save("hai ba", id)
        #expect(store.previews(id) == ["một"])
        desk.now = noon + 10 * minute + 1
        store.save("hai ba bốn", id)
        #expect(store.previews(id) == ["hai ba", "một"])
    }

    @Test func selectingAllAndTypingOnKeepsTheWholeText() throws {
        let store = try desk.open()
        let id = note(store, shopping)
        for typed in ["a", "an", "anh", "anh ơi"] {
            desk.now += 0.45
            store.save(typed, id)
        }
        #expect(store.previews(id) == [shopping, "một"])
        desk.now += 11 * minute
        store.save("anh ơi!", id)
        #expect(store.previews(id) == ["anh ơi", shopping, "một"])
    }

    @Test func pastingOverEverythingCountsAsRemoving() throws {
        let store = try desk.open()
        let id = note(store, shopping)
        store.save("Một đoạn hoàn toàn khác, dài hơn cả danh sách mua hàng lúc nãy 🎉", id)
        #expect(store.previews(id) == [shopping, "một"])
    }

    @Test(arguments: [(40, 20, false), (40, 19, true), (39, 1, false)])
    func moreThanHalfOfAtLeast40Characters(before: Int, after: Int, isKept: Bool) throws {
        let store = try desk.open()
        // One visible character each, but several in UTF-16.
        let id = note(store, String(repeating: "👨‍👩‍👧", count: before))
        store.save(String(repeating: "👨‍👩‍👧", count: after), id)
        #expect(store.revisions(of: id).count == (isKept ? 2 : 1))
    }

    @Test func aNewStyleIsNotARemoval() throws {
        let store = try desk.open()
        let id = note(store, shopping)
        store.setBody(RichText(shopping, spans: [.init(range: NSRange(location: 0, length: shopping.utf16.count), style: .bold)]), of: id)
        store.flush()
        #expect(store.previews(id) == ["một"])
    }

    @Test func anUnchangedTextMakesNone() throws {
        let store = try desk.open()
        let id = store.create(Note(), body: RichText("một")).id
        store.flush()
        store.setBody(RichText("hai"), of: id)
        store.save("một", id)
        store.update(id) { $0.paper = .pink }
        store.flush()
        #expect(desk.files(id) == [])
        // The same text in another spelling of Markdown.
        try Data("* một\r\n".utf8).write(to: desk.body(id))
        store.save("• một\n", id)
        #expect(desk.files(id) == [])
    }

    @Test(arguments: ["", " \n", "☐ "]) func anEmptyTextMakesNone(empty: String) throws {
        let store = try desk.open()
        let id = store.create(Note(), body: RichText(empty)).id
        store.flush()
        store.save("một", id)
        #expect(desk.files(id) == [])
    }

    @Test func theCopyIsOfWhatIsReallyOnDisk() throws {
        let store = try desk.open()
        let id = store.create(Note(), body: RichText("một")).id
        store.flush()
        try Data("sửa ở nơi khác".utf8).write(to: desk.body(id))
        store.save("hai", id)
        #expect(store.previews(id) == ["sửa ở nơi khác"])
    }

    @Test func aTextChangedByAnotherProgramIsAlwaysKept() throws {
        let store = try desk.open()
        let id = note(store, "hai")
        try Data("sửa ở nơi khác".utf8).write(to: desk.body(id))
        desk.now += 1
        store.save("hai ba", id)
        #expect(store.previews(id) == ["sửa ở nơi khác", "một"])
        // Our own text again: the ten minutes count.
        desk.now += 1
        store.save("hai ba bốn", id)
        #expect(store.previews(id) == ["sửa ở nơi khác", "một"])
    }

    @Test func aTextChangedWhileTheAppWasClosedIsNotForeign() throws {
        var store: NoteStore? = try desk.open()
        let id = note(try #require(store), "hai")
        store = nil
        try Data("sửa ở nơi khác".utf8).write(to: desk.body(id))
        store = try desk.open()
        desk.now += 1
        store?.save("sửa ở nơi khác!", id)
        #expect(store?.previews(id) == ["một"])
    }

    // MARK: Removing in steps

    private static let lines = (1...20).map { "Dòng số \($0) 🧺" }

    @Test func deletingInStepsKeepsTheLongestText() throws {
        let store = try desk.open()
        let whole = Self.lines.joined(separator: "\n")
        let id = note(store, whole)
        for count in stride(from: 19, through: 0, by: -1) {
            desk.now += 0.5
            store.save(Self.lines.prefix(count).joined(separator: "\n"), id)
        }
        // One copy: what is left on the way is all in it.
        #expect(store.revisions(of: id).count == 2)
        #expect(store.revisionBody(try #require(store.revisions(of: id).first).id, of: id)?.string == whole)
    }

    @Test func deletingSlowlyAcrossACopyKeepsTheLongestText() throws {
        let store = try desk.open()
        let whole = Self.lines.joined(separator: "\n")
        let id = note(store, whole)
        for count in stride(from: 19, through: 0, by: -1) {
            desk.now += minute
            store.save(Self.lines.prefix(count).joined(separator: "\n"), id)
        }
        #expect(store.revisions(of: id).contains { store.revisionBody($0.id, of: id)?.string == whole })
    }

    @Test func replacingLineByLineKeepsTheOldText() throws {
        let store = try desk.open()
        let whole = Self.lines.joined(separator: "\n")
        let id = note(store, whole)
        var now = Self.lines
        for index in now.indices {
            now[index] = "khác"
            desk.now += 0.5
            store.save(now.joined(separator: "\n"), id)
        }
        #expect(store.revisions(of: id).contains { store.revisionBody($0.id, of: id)?.string == whole })
    }

    @Test func whatWasTypedAfterTheLongestTextIsKeptToo() throws {
        let store = try desk.open()
        let id = note(store, Self.lines.joined(separator: "\n"))
        let rest = Self.lines.prefix(11).joined(separator: "\n") + "\nMới viết thêm, chưa có bản nào"
        store.save(rest, id)
        store.save("", id)
        #expect(store.revisions(of: id).compactMap { store.revisionBody($0.id, of: id)?.string }
            == [rest, Self.lines.joined(separator: "\n"), "một"])
    }

    @Test func ticksFarApartAreNotARemoval() throws {
        let store = try desk.open()
        var items = Self.lines.map { "☐ " + $0 }
        let id = note(store, items.joined(separator: "\n"))
        for index in [0, 19, 1, 18] {
            items[index] = "☑" + items[index].dropFirst()
            store.save(items.joined(separator: "\n"), id)
        }
        items[0].removeLast()
        items[19].removeLast()
        store.save(items.joined(separator: "\n"), id)
        #expect(store.previews(id) == ["một"])
    }

    @Test func aRemovedTextIsCopiedOnceThatIsPossibleAgain() throws {
        let store = try desk.open()
        let id = store.create(Note(), body: RichText(shopping)).id
        store.flush()
        let folder = desk.home.appendingPathComponent("revisions")
        try Data().write(to: folder)
        store.save("a", id)
        try FileManager.default.removeItem(at: folder)
        store.save("an", id)
        #expect(store.previews(id).contains(shopping))
    }

    // MARK: Failures

    @Test func aFailedCopyIsNotAnUnsavedNote() throws {
        let store = try desk.open()
        var errors: [any Error] = []
        store.onError = { errors.append($0) }
        let id = store.create(Note(), body: RichText("một")).id
        store.flush()
        let folder = desk.home.appendingPathComponent("revisions")
        let notes = desk.home.appendingPathComponent("notes").path
        try Data().write(to: folder)
        store.save("hai", id)
        #expect(errors.count == 1 && errors.first is NoteStore.CopyError)
        #expect(!store.hasUnsavedChanges)
        // Worse, so it is told although the other was.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: notes)
        store.save("ba", id)
        store.save("bốn", id)
        #expect(errors.count == 2 && !(errors.last is NoteStore.CopyError))
        #expect(store.hasUnsavedChanges)
    }

    @Test func aFailedCopyIsReportedAndTheTextIsSaved() throws {
        let store = try desk.open()
        var errors = 0
        store.onError = { _ in errors += 1 }
        let id = store.create(Note(), body: RichText("một")).id
        store.flush()
        try Data().write(to: desk.home.appendingPathComponent("revisions"))
        store.save("hai", id)
        store.save("ba", id)
        #expect(try String(contentsOf: desk.body(id), encoding: .utf8) == "ba")
        #expect(errors == 1)

        store.restoreRevision("2026-12-25T120000.000Z.md", of: id)
        #expect(store.body(of: id).string == "ba")
        try FileManager.default.removeItem(at: desk.home.appendingPathComponent("revisions"))
        store.save("bốn", id)
        #expect(store.previews(id) == ["ba"])
    }

    @Test(.timeLimit(.minutes(1))) func aFailedCopyIsReportedWhenFlushOvertakesTheWrite() async throws {
        let store = try desk.open()
        var errors = 0
        store.onError = { _ in errors += 1 }
        // Enough notes for the write to be still running when the first of them has changed.
        let ids = (0..<300).map { _ in store.create(Note(), body: RichText("một")).id }
        store.flush()
        try Data().write(to: desk.home.appendingPathComponent("revisions"))
        for id in ids { store.setBody(RichText("hai"), of: id) }
        func hasBegun() -> Bool { ids.contains { (try? String(contentsOf: desk.body($0), encoding: .utf8)) == "hai" } }
        while !hasBegun(), !Task.isCancelled { await Task.yield() }
        // The result of the timer's write needs the main actor, which this test holds until the flush is done.
        store.flush()
        while errors == 0, !Task.isCancelled { await Task.yield() }
        #expect(errors == 1)
    }

    @Test func tryingAgainDoesNotPushOutOlderCopies() throws {
        let store = try desk.open()
        let id = note(store, shopping)
        let notes = desk.home.appendingPathComponent("notes").path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: notes)
        for number in 1...30 {
            desk.now += 0.5
            store.save("\(number)", id)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: notes)
        store.flush()
        #expect(store.previews(id) == [shopping, "một"])
        #expect(try String(contentsOf: desk.body(id), encoding: .utf8) == "30")
    }

    // MARK: Time

    @Test func twoCopiesInTheSameMomentAreBothKept() throws {
        let store = try desk.open()
        let id = note(store, shopping)
        store.save("a", id)
        #expect(desk.files(id) == ["2026-12-25T120000.000Z.md", "2026-12-25T120000.001Z.md"])
        #expect(store.previews(id) == [shopping, "một"])
    }

    @Test func everyMillisecondGivesANameWeRecognise() throws {
        let store = try desk.open()
        for millisecond in 0..<50 {
            desk.now = noon + Double(millisecond) / 1000
            let id = note(store, "hai")
            #expect(desk.files(id) == ["2026-12-25T120000.0\(millisecond < 10 ? "0" : "")\(millisecond)Z.md"])
            #expect(store.previews(id) == ["một"])
        }
    }

    @Test func aClockSetBackwardsNeitherStopsCopiesNorMakesOneForEverySave() throws {
        let store = try desk.open()
        let id = note(store, shopping)
        for number in 2...20 { try desk.put("tương lai \(number)", "2026-12-25T12\(number + 10)00.000Z.md", of: id) }
        #expect(store.revisions(of: id).count == 20)
        desk.now = noon - 300 * day
        for typed in ["a", "an", "anh", "anh ơi"] {
            desk.now += 0.5
            store.save(typed, id)
        }
        desk.now += 11 * minute
        store.save("anh ơi!", id)
        let kept = store.previews(id)
        #expect(kept.count == 20)
        #expect(Array(kept.suffix(2)) == ["anh ơi", shopping])
        #expect(kept.first == "tương lai 20")
        #expect(!kept.contains("một"), "the oldest one makes room")
    }

    // MARK: What is kept

    @Test func theNewest20AreKept() throws {
        let store = try desk.open()
        let id = store.create(Note(), body: RichText("bản 0")).id
        store.flush()
        for number in 1...25 {
            desk.now += 11 * minute
            store.save("bản \(number)", id)
        }
        let kept = store.previews(id)
        #expect(kept.count == 20)
        #expect(kept.first == "bản 24")
        #expect(kept.last == "bản 5")
    }

    @Test func noneIsOlderThan90DaysExceptTheNewest() throws {
        let store = try desk.open()
        let id = note(store, "hai")
        desk.now = noon + 90 * day
        store.save("ba", id)
        #expect(store.previews(id) == ["hai", "một"])
        desk.now = noon + 90 * day + 1
        store.save(shopping, id)
        store.save("bốn", id)
        #expect(store.previews(id) == [shopping, "hai"])
        // Long untouched: the only copies stay until there is a newer one.
        desk.now = noon + 400 * day
        #expect(store.previews(id) == [shopping, "hai"])
        store.save("năm", id)
        #expect(store.previews(id) == ["bốn"])
    }

    @Test func foreignFilesAreIgnoredAndLeftAlone() throws {
        let store = try desk.open()
        let id = store.create(Note(), body: RichText("bản 0")).id
        store.flush()
        let foreign = [".DS_Store", "2026-12-25.md", "2026-13-45T990000.000Z.md", "2020-01-01T000000.000Z.txt", "ghi chú.md"]
        for name in foreign { try desk.put("của tôi", name, of: id) }
        // Our name, but a folder.
        try FileManager.default.createDirectory(at: desk.folder(id).appendingPathComponent("2020-01-01T000000.000Z.md"), withIntermediateDirectories: true)
        // Our name, but not text.
        try desk.put(Data([0xFF, 0xFE, 0x00, 0xD8]), "2026-12-25T110000.000Z.md", of: id)
        for number in 1...25 {
            desk.now += 11 * minute
            store.save("bản \(number)", id)
        }
        #expect(store.revisions(of: id).count == 20)
        #expect(Set(desk.files(id)).isSuperset(of: foreign + ["2020-01-01T000000.000Z.md"]))
        #expect(store.revisionBody("ghi chú.md", of: id) == nil)
        #expect(store.revisionBody("../../notes/\(id.uuidString).md", of: id) == nil)

        store.remove(id)
        store.flush()
        #expect(desk.files(id) == (foreign + ["2020-01-01T000000.000Z.md"]).sorted())
    }

    @Test func removingANoteForGoodRemovesItsVersions() throws {
        let store = try desk.open()
        let id = note(store, "hai")
        let other = note(store, "hai")
        let deleted = Date() + minute
        store.delete(id, now: deleted)
        store.flush()
        #expect(store.previews(id) == ["một"], "Recently Deleted keeps them")
        store.removeExpired(now: deleted + 31 * day)
        #expect(!FileManager.default.fileExists(atPath: desk.folder(id).path))
        #expect(store.previews(id) == [])
        #expect(store.previews(other) == ["một"])
    }

    // MARK: Reading and restoring

    @Test func thePreviewIsTheFirst200CharactersWithoutImages() throws {
        let store = try desk.open()
        let id = store.create(Note(), body: RichText("\u{FFFC}" + String(repeating: "ở", count: 300), spans: [
            .init(range: NSRange(location: 0, length: 1), image: "x.png"), .init(range: NSRange(location: 1, length: 9), style: .bold),
        ])).id
        store.flush()
        store.save("hai", id)
        #expect(store.previews(id) == [String(repeating: "ở", count: 200)])
    }

    // MARK: Closing an emptied note (F-08)

    @Test(arguments: [true, false]) func aNoteEmptiedByMistakeGoesToRecentlyDeletedWithItsVersions(closes: Bool) throws {
        let store = try desk.open()
        let id = store.create(Note(), body: RichText("Mật khẩu wifi: bún chả 🍜")).id
        store.flush()
        store.setBody(RichText(), of: id)
        // At once: the empty text has not been saved yet.
        if closes { store.close(id) } else { store.delete(id) }
        #expect(store[id]?.deleted != nil)
        #expect(store[id]?.isOpen == false)
        let version = try #require(store.revisions(of: id).first)
        #expect(version.preview == "Mật khẩu wifi: bún chả 🍜")
        store.restore(id)
        store.restoreRevision(version.id, of: id)
        #expect(store.body(of: id).string == "Mật khẩu wifi: bún chả 🍜")
    }

    /// The first copy is of the first word only, because the note was new.
    @Test func aShortTextIsKeptWhenAllOfItGoes() throws {
        let store = try desk.open()
        let id = note(store, "một hai")
        store.save("", id)
        #expect(store.previews(id) == ["một hai", "một"])
    }

    @Test func anEmptyNoteWithoutVersionsStillLeavesNothing() throws {
        let store = try desk.open()
        let closed = store.create(Note(), body: RichText("☐ ")).id, deleted = store.create(Note()).id
        store.close(closed)
        store.delete(deleted)
        store.flush()
        #expect(store[closed] == nil && store[deleted] == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: desk.home.appendingPathComponent("notes").path).isEmpty)
    }

    @Test func restoringCanBeUndoneTheSameWay() throws {
        let store = try desk.open()
        let id = note(store, "hai")
        // Not saved yet, and too small a change for a copy of its own.
        store.setBody(RichText("hai ba"), of: id)
        var changes: [NoteStore.Change] = []
        let observer = Desk()
        store.observe(observer) { changes.append($0) }

        store.restoreRevision("2026-12-25T120000.000Z.md", of: id)
        #expect(changes == [.body(id)])
        #expect(store.body(of: id).string == "một")
        #expect(store.previews(id) == ["hai ba", "một"])

        store.restoreRevision(try #require(store.revisions(of: id).first).id, of: id)
        store.flush()
        #expect(store.body(of: id).string == "hai ba")
        #expect(try String(contentsOf: desk.body(id), encoding: .utf8) == "hai ba")
        #expect(store.previews(id) == ["hai ba", "một"])
    }

    @Test func restoringTheOldestOf20Works() throws {
        let store = try desk.open()
        let id = store.create(Note(), body: RichText("bản 0")).id
        store.flush()
        for number in 1...20 {
            desk.now += 11 * minute
            store.save("bản \(number)", id)
        }
        store.restoreRevision(try #require(store.revisions(of: id).last).id, of: id)
        #expect(store.body(of: id).string == "bản 0")
        #expect(store.previews(id).first == "bản 20")
    }

    @Test func aTextThatCannotBeKeptIsNotReplaced() throws {
        let store = try desk.open()
        let id = note(store, "hai")
        var errors = 0
        store.onError = { _ in errors += 1 }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: desk.folder(id).path)
        store.restoreRevision("2026-12-25T120000.000Z.md", of: id)
        #expect(store.body(of: id).string == "hai")
        #expect(errors == 1)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: desk.folder(id).path)
    }

    @Test func anUnknownVersionChangesNothing() throws {
        let store = try desk.open()
        let id = note(store, "hai")
        store.restoreRevision("2020-01-01T000000.000Z.md", of: id)
        #expect(store.body(of: id).string == "hai")
        #expect(store.previews(id) == ["một"])
    }

    // MARK: Images, export, launch

    @Test func anImageNamedOnlyInAKeptVersionStays() throws {
        var store: NoteStore? = try desk.open()
        let kept = try #require(try store?.addImage(Data([1])))
        let unused = try #require(try store?.addImage(Data([2])))
        let id = try #require(store?.create(Note(), body: RichText("\u{FFFC}", spans: [.init(range: NSRange(location: 0, length: 1), image: kept)])).id)
        store?.flush()
        store?.save("hai", id)
        store = nil

        func images() throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: desk.home.appendingPathComponent("attachments").path)
        }
        // A version that cannot be read may name any image.
        try desk.put(Data([0xFF, 0xFE, 0x00, 0xD8]), "2026-12-25T110000.000Z.md", of: id)
        store = try desk.open()
        store?.removeExpired(now: noon)
        #expect(try Set(images()) == [kept, unused])
        try FileManager.default.removeItem(at: desk.folder(id).appendingPathComponent("2026-12-25T110000.000Z.md"))
        store?.removeExpired(now: noon)
        #expect(try images() == [kept])
        #expect(store?.revisionBody("2026-12-25T120000.000Z.md", of: id)?.spans.first?.image == kept)

        // The version goes, and with it the only use of the image.
        store?.remove(id)
        store?.removeExpired(now: noon)
        #expect(try images() == [])
    }

    @Test func exportIgnoresVersions() throws {
        let store = try desk.open()
        _ = note(store, "hai")
        let target = desk.home.appendingPathComponent("export")
        #expect(try store.export(to: target) == 1)
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.path) == ["hai.md"])
    }

    @Test func launchDoesNotNeedTheVersions() throws {
        var store: NoteStore? = try desk.open()
        let id = note(try #require(store), "hai")
        store = nil
        let folder = desk.home.appendingPathComponent("revisions").path
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: folder)
        store = try desk.open()
        #expect(store?.notes.map(\.id) == [id])
        #expect(store?.body(of: id).string == "hai")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
        #expect(store?.previews(id) == ["một"])
    }
}
