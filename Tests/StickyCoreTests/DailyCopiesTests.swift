import Foundation
import Testing
@testable import StickyCore

@MainActor @Suite final class DailyCopiesTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("StickyCopies-" + UUID().uuidString)
    private var home: URL { folder.appendingPathComponent("home") }
    private var chosen: URL { folder.appendingPathComponent("disk") }
    private var root: URL { folder.appendingPathComponent("home Copies") }
    private var store: NoteStore
    private var copies: DailyCopies
    private var clock = DailyCopies.date(ofDay: "2026-12-26")! + 9 * 3600

    init() throws {
        store = try NoteStore(home: folder.appendingPathComponent("home"))
        copies = DailyCopies(store: store)
        connect()
    }
    deinit { try? FileManager.default.removeItem(at: folder) } // A leftover temporary folder harms nobody.

    private func connect() {
        copies.now = { [unowned self] in clock }
        copies.mac = { ("Máy/Mac", "ab12cd") }
    }
    private func note(_ text: String, _ change: (inout Note) -> Void = { _ in }) -> UUID {
        var note = Note()
        change(&note)
        return store.create(note, body: RichText(text)).id
    }
    private func nextDay() { clock += 86_400 }
    /// Something changes, and the copy of the day is made.
    private func day(_ id: UUID, _ text: String) async {
        nextDay()
        store.setBody(RichText(text), of: id)
        await copies.finish()
        store.flush()
    }
    private func files(_ path: String) -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent(path).path)) ?? []).sorted() }
    private func text(_ path: String) -> String? { try? String(contentsOf: folder.appendingPathComponent(path), encoding: .utf8) }

    @Test func theFirstChangeOfADayCopiesWhatWasThereBefore() async throws {
        let id = note("Mua gạo")
        store.flush()
        await copies.finish()
        await day(id, "Mua gạo\nMua sữa")
        #expect(files("home Copies") == ["2026-12-27", "attachments"])
        #expect(text("home Copies/2026-12-27/\(id.uuidString).md") == "Mua gạo")
        #expect(files("home Copies/2026-12-27") == ["\(id.uuidString).json", "\(id.uuidString).md"])
        // Later on the same day nothing is copied.
        clock += 7200
        store.setBody(RichText(""), of: id)
        await copies.finish()
        #expect(text("home Copies/2026-12-27/\(id.uuidString).md") == "Mua gạo")
        await day(id, "Khác")
        #expect(files("home Copies") == ["2026-12-27", "2026-12-28", "attachments"])
        #expect(copies.problem == nil)
    }

    @Test func anotherLaunchOnTheSameDayKeepsTheCopy() async throws {
        let id = note("Sáng")
        store.flush()
        await copies.finish()
        await day(id, "Trưa")
        copies = DailyCopies(store: store)
        connect()
        store.setBody(RichText("Chiều"), of: id)
        await copies.finish()
        #expect(text("home Copies/2026-12-27/\(id.uuidString).md") == "Sáng")
    }

    @Test func aNewUserGetsACopyOnTheFirstDayToo() async throws {
        let id = note("Đầu tiên")
        await copies.finish()
        #expect(files("home Copies").isEmpty, "there was nothing yet")
        store.flush()
        clock += 3700
        store.setBody(RichText("Đầu tiên, và nữa"), of: id)
        await copies.finish()
        #expect(files("home Copies").contains("2026-12-26"))
    }

    @Test func fourteenDaysAreKeptWithTheirImages() async throws {
        let old = try store.addImage(Data([1])), new = try store.addImage(Data([2]))
        let id = note("x") { $0.picture = old }
        store.flush()
        await copies.finish()
        await day(id, "a")
        #expect(files("home Copies/attachments") == [old], "an image that no note names is not copied")
        store.update(id) { $0.picture = new }
        store.flush()
        try Data([3]).write(to: root.appendingPathComponent("attachments/mine.txt"))
        for number in 1...13 { await day(id, "\(number)") }
        #expect(files("home Copies").count == 15 && files("home Copies/attachments").contains(old))
        await day(id, "z")
        #expect(files("home Copies").first == "2026-12-28" && files("home Copies").count == 15)
        #expect(files("home Copies/attachments") == [new, "mine.txt"].sorted())
    }

    @Test func whatACutOffCopyLeftBehindGoes() async throws {
        let id = note("x")
        store.flush()
        await copies.finish()
        try FileManager.default.createDirectory(at: root.appendingPathComponent(".partial-1"), withIntermediateDirectories: true)
        await day(id, "y")
        #expect(files("home Copies") == ["2026-12-27", "attachments"])
    }

    @Test func aSecondFolderGetsACopyAtOnceAndNeverReplacesTheFirst() async throws {
        let id = note("Hai nơi")
        store.flush()
        await copies.finish()
        try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: true)
        try await copies.choose(chosen)
        await copies.finish()
        let place = "disk/Sticky Note Copies/MáyMac ab12cd"
        #expect(files(place) == ["2026-12-26", "attachments"].sorted())
        // The disk is away.
        try FileManager.default.moveItem(at: chosen, to: folder.appendingPathComponent("away"))
        await day(id, "Vẫn chép")
        #expect(copies.chosenProblem == .folderMissing && copies.problem == nil)
        #expect(files("home Copies").contains("2026-12-27") && files("disk").isEmpty)
        // It is back, with the next change after an hour.
        try FileManager.default.moveItem(at: folder.appendingPathComponent("away"), to: chosen)
        clock += 3700
        store.setBody(RichText("Có lại"), of: id)
        await copies.finish()
        #expect(copies.chosenProblem == nil && files(place).contains("2026-12-27"))
        #expect(await copies.days().map(\.name) == ["2026-12-27", "2026-12-26"])
        try await copies.choose(nil)
        await day(id, "Một nơi")
        #expect(!files(place).contains("2026-12-28"))
    }

    @Test func theNotesFolderCannotHoldItsOwnCopies() async throws {
        for bad in [home, home.appendingPathComponent("notes"), root] {
            await #expect(throws: DailyCopies.ChoiceError.insideNotes) { try await copies.choose(bad) }
        }
        #expect(copies.chosen == nil)
    }

    @Test func aFailureIsToldAndTheNotesAreSavedAllTheSame() async throws {
        let id = note("x")
        store.flush()
        await copies.finish()
        try Data().write(to: root) // A file where the folder should be.
        await day(id, "y")
        #expect(copies.problem != nil && !store.hasUnsavedChanges)
        #expect(text("home/notes/\(id.uuidString).md") == "y")
    }

    // MARK: Bringing back

    @Test func onlyWhatIsGoneComesBack() async throws {
        let image = try store.addImage(Data([7]))
        let gone = note("Mất rồi") { $0.picture = image; $0.paper = .mint }
        let changed = note("Trước"), thrown = note("Trong thùng rác"), old = note("Đã bỏ") { $0.deleted = Date() }
        store.flush()
        await copies.finish()
        await day(changed, "Sau")
        store.remove(gone)
        store.remove(old)
        store.delete(thrown)
        store.flush()
        try FileManager.default.removeItem(at: store.imageURL(image))

        let day = try #require(await copies.days().first)
        #expect(day.count == 4)
        #expect(try await copies.bringBack(day) == .init(restored: 1))
        #expect(store.body(of: gone).string == "Mất rồi" && store[gone]?.paper == .mint && store[gone]?.isOpen == false)
        #expect(try Data(contentsOf: store.imageURL(image)) == Data([7]))
        #expect(store.body(of: changed).string == "Sau" && store[thrown]?.deleted != nil && store[old] == nil)
        #expect(try await copies.bringBack(day) == .init())
    }

    @Test func aReminderOfThePastDoesNotRing() async throws {
        let past = clock - 3600
        let once = note("Một lần") { $0.reminder = Reminder(due: past) }
        let daily = note("Mỗi ngày") { $0.reminder = Reminder(due: past, recurrence: .daily); $0.snoozed = past + 60 }
        store.flush()
        await copies.finish()
        await day(once, "Một lần nữa")
        [once, daily].forEach(store.remove)
        #expect(try await copies.bringBack(try #require(await copies.days().first)) == .init(restored: 2))
        #expect(store[once]?.reminder == nil)
        #expect(store[daily]?.reminder?.due == past + 2 * 86_400 && store[daily]?.snoozed == nil)
    }

    /// ADR 0015: an image and a repetition that only a later version can read.
    @Test func whatOnlyALaterVersionReadsComesBackToo() async throws {
        let cover = UUID().uuidString + ".png", past = clock - 3600
        let id = note("Của bản sau") {
            $0.others = ["cover": "\"\(cover)\""]
            $0.reminder = Reminder(json: ["due": past.formatted(.iso8601), "repeat": "hourly:3"])
        }
        // Content that this version does not see, and the next time of a repetition it does know.
        let drawing = note("") { $0.others = ["sketch": "[1,2]"] }
        let daily = note("Mỗi ngày") { $0.reminder = Reminder(json: ["due": past.formatted(.iso8601), "repeat": "daily", "sound": "bell"]) }
        let other = note("Khác")
        try FileManager.default.createDirectory(at: store.imageURL(cover).deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([7]).write(to: store.imageURL(cover))
        store.flush()
        await copies.finish()
        await day(other, "Khác nữa")
        [id, drawing, daily].forEach(store.remove)
        store.flush()
        try FileManager.default.removeItem(at: store.imageURL(cover))
        #expect(try await copies.bringBack(try #require(await copies.days().first)) == .init(restored: 3))
        #expect(store[drawing]?.others["sketch"] == "[1,2]")
        #expect(store[daily]?.reminder?.json["sound"] as? String == "bell" && store[daily]?.reminder?.due != past)
        #expect(try Data(contentsOf: store.imageURL(cover)) == Data([7]))
        #expect(store[id]?.reminder?.json["repeat"] as? String == "hourly:3")
    }

    @Test func afterTheNotesFolderIsLostEverythingComesBackAsItWas() async throws {
        let open = note("Đang mở"), closed = note("Đã đóng") { $0.isOpen = false }
        store.flush()
        await copies.finish()
        await day(open, "Đang mở, sửa")
        // The app is closed, the folder is lost, and a new one is made. The lock of the old one goes with its store.
        store = try NoteStore(home: folder.appendingPathComponent("other"))
        copies = DailyCopies(store: store)
        try FileManager.default.removeItem(at: home)
        store = try NoteStore(home: home)
        copies = DailyCopies(store: store)
        connect()
        let day = try #require(DailyCopies.days(in: DailyCopies.root(for: home)).first)
        #expect(try await copies.bringBack(day, reopens: true) == .init(restored: 2))
        #expect(store[open]?.isOpen == true && store[closed]?.isOpen == false && store.body(of: open).string == "Đang mở")
    }

    @Test func aStrangeCopyDoesNoHarm() async throws {
        let id = UUID(), day = root.appendingPathComponent("2026-12-20")
        try FileManager.default.createDirectory(at: day, withIntermediateDirectories: true)
        let secret = folder.appendingPathComponent("secret.txt")
        try Data("bí mật".utf8).write(to: secret)
        try FileManager.default.createSymbolicLink(at: day.appendingPathComponent("\(id.uuidString).md"), withDestinationURL: secret)
        try Data("lạ".utf8).write(to: day.appendingPathComponent("ghi chú.md"))
        try Data([0xFF, 0xD8, 0x01]).write(to: day.appendingPathComponent("\(UUID().uuidString).md"))
        #expect(try await copies.bringBack(try #require(await copies.days().first)) == .init(unreadable: 2))
        #expect(store.notes.isEmpty)
    }

    private func lock(_ path: String, _ isLocked: Bool = true) throws {
        try FileManager.default.setAttributes([.posixPermissions: isLocked ? 0o000 : 0o644], ofItemAtPath: folder.appendingPathComponent(path).path)
    }

    /// The hour of waiting is for a day that failed.
    @Test func aNewDayBeginsAtMidnight() async throws {
        let id = note("Chiều")
        store.flush()
        await copies.finish()
        clock = DailyCopies.date(ofDay: "2026-12-27")! + 23.5 * 3600
        store.setBody(RichText("Tối"), of: id)
        await copies.finish()
        store.flush()
        clock += 40 * 60
        store.setBody(RichText(""), of: id)
        await copies.finish()
        #expect(text("home Copies/2026-12-27/\(id.uuidString).md") == "Chiều" && text("home Copies/2026-12-28/\(id.uuidString).md") == "Tối")
    }

    @Test func whatCannotBeReadKeepsItsLastGoodCopy() async throws {
        let bad = note("Quý giá"), id = note("x")
        store.flush()
        await copies.finish()
        await day(id, "0")
        try lock("home/notes/\(bad.uuidString).md")
        for number in 1...15 { await day(id, "\(number)") }
        #expect(copies.problem == .incomplete(1))
        #expect(files("home Copies").count == 17 && text("home Copies/2026-12-27/\(bad.uuidString).md") == "Quý giá")
        try lock("home/notes/\(bad.uuidString).md", false)
        await day(id, "z")
        #expect(copies.problem == nil && files("home Copies").count == 15)
    }

    @Test func aBadImageDoesNotStopTheTexts() async throws {
        let image = try store.addImage(Data([1])), id = note("x") { $0.picture = image }
        store.flush()
        await copies.finish()
        try lock("home/attachments/" + image)
        await day(id, "y")
        #expect(copies.problem == .incomplete(1) && text("home Copies/2026-12-27/\(id.uuidString).md") == "x")
        #expect(files("home Copies/attachments").isEmpty)
        try lock("home/attachments/" + image, false)
        await day(id, "z")
        #expect(copies.problem == nil && files("home Copies/attachments") == [image])
    }

    @Test func aNoteThatCannotBeReadWholeStaysAwayUntilItCan() async throws {
        let image = try store.addImage(Data([1]))
        let text = note("a"), state = note("b"), pictured = note("c") { $0.picture = image }, other = note("d")
        store.flush()
        await copies.finish()
        await day(other, "e")
        [text, state, pictured].forEach(store.remove)
        let bad = ["2026-12-27/\(text.uuidString).md", "2026-12-27/\(state.uuidString).json", "attachments/" + image].map { "home Copies/" + $0 }
        for file in bad { try lock(file) }
        let day = try #require(await copies.days().first)
        #expect(try await copies.bringBack(day) == .init(unreadable: 3))
        #expect(store.notes.map(\.id) == [other])
        for file in bad { try lock(file, false) }
        #expect(try await copies.bringBack(day) == .init(restored: 3))
        #expect(try Data(contentsOf: store.imageURL(image)) == Data([1]))
    }

    /// The day never got them. That is not the same as a note that has none.
    @Test func whatTheCopyLacksIsToldWhenNotesComeBack() async throws {
        let image = try store.addImage(Data([1]))
        let text = note("a"), state = note("b") { $0.deleted = Date() }, pictured = note("c") { $0.picture = image }, other = note("d")
        let lost = note("ảnh đã mất từ trước") { $0.picture = UUID().uuidString + ".png" }
        store.flush()
        await copies.finish()
        let bad = ["notes/\(text.uuidString).md", "notes/\(state.uuidString).json", "attachments/" + image].map { "home/" + $0 }
        for file in bad { try lock(file) }
        await day(other, "e")
        #expect(copies.problem == .incomplete(3))
        for file in bad { try lock(file, false) }
        [text, state, pictured, lost].forEach(store.remove)
        store.flush()
        #expect(try await copies.bringBack(try #require(await copies.days().first)) == .init(restored: 1, unreadable: 3))
        #expect(Set(store.allIDs) == [other, lost])
    }

    @Test func aFolderThatLooksLikeANoteIsNoProblem() async throws {
        let id = note("x")
        store.flush()
        await copies.finish()
        try FileManager.default.createDirectory(at: home.appendingPathComponent("notes/linh tinh.md"), withIntermediateDirectories: true)
        await day(id, "y")
        #expect(copies.problem == nil)
    }

    @Test func everyImageOfManyNotesIsFound() async throws {
        let images = try (0..<40).map { _ in try store.addImage(Data([1])) }
        let id = note("x")
        for image in images { _ = note("ảnh") { $0.picture = image } }
        store.flush()
        await copies.finish()
        await day(id, "y")
        #expect(files("home Copies/attachments") == images.sorted())
    }

    @Test func twoMacsWithOneNameHaveTheirOwnPlaces() async throws {
        let id = note("Của A")
        store.flush()
        await copies.finish()
        try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: true)
        try await copies.choose(chosen)
        await copies.finish()
        let otherStore = try NoteStore(home: folder.appendingPathComponent("b")), other = DailyCopies(store: otherStore)
        (other.now, other.mac) = ({ [unowned self] in clock }, { ("Máy/Mac", "ef34") })
        otherStore.create(Note(), body: RichText("Của B"))
        otherStore.flush()
        await other.finish()
        try await other.choose(chosen)
        await other.finish()
        #expect(files("disk/Sticky Note Copies") == ["MáyMac ab12cd", "MáyMac ef34"])
        // The place stays when the Mac is renamed.
        copies.mac = { ("Tên mới", "ab12cd") }
        await day(id, "Của A, sửa")
        #expect(files("disk/Sticky Note Copies").count == 2)
        let days = await other.days()
        #expect(days.map(\.mac) == [nil, "MáyMac", "MáyMac"] && days.map(\.name) == ["2026-12-26", "2026-12-27", "2026-12-26"])
        #expect(try await other.bringBack(days[2]).restored == 1)
    }

    /// Both queues of the real thing are apart, so one that never comes back is left alone.
    @Test func aSecondFolderThatHangsStopsNothing() async throws {
        let id = note("x")
        store.flush()
        await copies.finish()
        try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: true)
        let gate = DispatchSemaphore(value: 0)
        defer { gate.signal(); gate.signal(); gate.signal() }
        copies.mac = { gate.wait(); return ("Mac", "0") }
        try await copies.choose(chosen)
        nextDay()
        store.setBody(RichText("y"), of: id)
        store.flush()
        while copies.problem == nil, files("home Copies/2026-12-27").isEmpty { await Task.yield() }
        #expect(await copies.days(limit: 0.05).map(\.name) == ["2026-12-27"])
        #expect(copies.isSecondSilent)
        try await copies.choose(nil)
        #expect(copies.chosen == nil)
    }

    @Test func theLastChoiceCountsAndAFolderHasOneWriter() async throws {
        let id = note("x")
        store.flush()
        await copies.finish()
        let other = folder.appendingPathComponent("other")
        for place in [chosen, other] { try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true) }
        let gate = DispatchSemaphore(value: 0)
        let (copying, hasBegun) = AsyncStream.makeStream(of: Void.self)
        copies.mac = { hasBegun.yield(); gate.wait(); return ("Mac", "0") }
        #expect(try await copies.choose(chosen))
        for await _ in copying { break }
        // Its first copy waits, so this answers only after the user has turned it off.
        var hasAsked = false
        let late = Task { hasAsked = true; return try await copies.choose(chosen) }
        while !hasAsked { await Task.yield() }
        #expect(try await copies.choose(nil))
        gate.signal()
        #expect(try await late.value == false && copies.chosen == nil)
        copies.mac = { ("Mac", "0") }
        #expect(try await copies.choose(chosen))
        await copies.finish()
        #expect(copies.chosenProblem == nil && text("disk/Sticky Note Copies/Mac 0/2026-12-26/\(id.uuidString).md") == "x")
        #expect(files("disk/Sticky Note Copies/Mac 0").count == 2)
    }

    @Test func aDayOfTheFutureDoesNotCountAsTheNewest() async throws {
        let id = note("x"), now = clock
        store.flush()
        await copies.finish()
        clock = DailyCopies.date(ofDay: "2031-01-01")!
        store.setBody(RichText("sai giờ"), of: id)
        await copies.finish()
        clock = now
        await day(id, "y")
        #expect(await copies.days().map(\.name) == ["2026-12-27", "2031-01-01"])
        for number in 1...13 { await day(id, "\(number)") }
        #expect(!files("home Copies").contains("2031-01-01") && files("home Copies").count == 15)
    }

    @Test func daysHaveTheSameNamesOnEveryMac() {
        #expect(DailyCopies.date(ofDay: "attachments") == nil && DailyCopies.date(ofDay: "2026-13-01") == nil)
        #expect(DailyCopies.name(of: clock) == "2026-12-26")
    }
}
