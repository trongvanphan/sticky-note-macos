import Foundation
import Testing
@testable import StickyCore

/// A Mac with its own notes and a chosen folder, which may be the one of another Mac.
@MainActor
final class TestMac {
    let home: URL
    let chosen: URL
    var store: NoteStore
    private(set) var engine: SyncEngine
    var busy: Set<UUID> = []
    var clock = Date(timeIntervalSince1970: 1_800_000_000)
    private let coordinates: Bool
    private static func temporary() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("StickySyncTests-\(UUID().uuidString)") }

    init(chosen: URL? = nil, coordinates: Bool = false) throws {
        home = Self.temporary()
        self.chosen = chosen ?? Self.temporary()
        self.coordinates = coordinates
        try SyncEngine.prepare(self.chosen)
        store = try NoteStore(home: home)
        engine = SyncEngine(store: store, chosen: self.chosen, coordinates: coordinates)
        connect()
    }

    private func connect() {
        // Only `sync` starts a pass.
        engine.delay = { try await Task.sleep(for: .seconds(600)) }
        engine.now = { [unowned self] in clock }
        engine.isBusy = { [unowned self] in busy.contains($0) }
    }

    /// Quits and opens the app again. The store lets go of the folder first.
    func restart() throws {
        store.flush()
        engine.stop()
        let empty = Self.temporary()
        defer { try? FileManager.default.removeItem(at: empty) }
        store = try NoteStore(home: empty)
        engine = SyncEngine(store: store, chosen: chosen, coordinates: coordinates)
        store = try NoteStore(home: home)
        engine = SyncEngine(store: store, chosen: chosen, coordinates: coordinates)
        connect()
    }

    /// As a Mac whose `sync.json` is gone.
    func forgetMemory() throws {
        try restart()
        try FileManager.default.removeItem(at: home.appendingPathComponent("sync.json"))
    }

    /// True if the pass did something.
    @discardableResult func sync() async -> Bool {
        clock += 1
        let before = engine.changes
        await engine.pass()
        return engine.changes != before
    }

    var folder: URL { chosen.appendingPathComponent("Sticky Notes") }
    func file(_ id: UUID, _ type: String = "md") -> URL { folder.appendingPathComponent("notes/\(id.uuidString).\(type)") }
    func write(_ text: String, _ id: UUID) { store.setBody(RichText(text), of: id) }
    func text(_ id: UUID) -> String? { store[id] == nil ? nil : store.body(of: id).string }
    var texts: Set<String> { Set(store.allIDs.map { store.body(of: $0).string }) }
    func earlier(_ id: UUID) -> Set<String> { Set(store.revisions(of: id).compactMap { store.revisionBody($0.id, of: id)?.string }) }
    func add(_ text: String) -> UUID { store.create(Note(created: clock), body: RichText(text)).id }

    deinit {
        try? FileManager.default.removeItem(at: home)
        try? FileManager.default.removeItem(at: chosen)
    }
}

@MainActor @Suite struct SyncEngineTests {
    private let a: TestMac
    private let b: TestMac

    init() throws {
        a = try TestMac(coordinates: true)
        b = try TestMac(chosen: a.chosen, coordinates: true)
    }

    private func json(_ id: UUID) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: a.file(id, "json"))) as? [String: Any])
    }

    @Test func notesEditsAndFieldsReachTheOtherMac() async throws {
        await b.sync()
        a.clock += 60
        let id = a.add("Đi chợ 🧺\n☐ sữa")
        await a.sync()
        await b.sync()
        #expect(b.text(id) == "Đi chợ 🧺\n☐ sữa" && b.store[id]?.isOpen == true)

        b.write("Đi chợ\n☑ sữa", id)
        b.store.update(id) { $0.reminder = Reminder(due: Date(timeIntervalSince1970: 1_900_000_000), recurrence: .daily) }
        await b.sync()
        a.store.update(id) { $0.paper = .mint; $0.layer = .floating }
        await a.sync()
        await b.sync()
        #expect(a.text(id) == "Đi chợ\n☑ sữa" && a.earlier(id) == ["Đi chợ 🧺\n☐ sữa"])
        #expect(a.store[id]?.modified.milliseconds == b.store[id]?.modified.milliseconds)
        #expect(a.store[id]?.reminder == b.store[id]?.reminder && a.store[id]?.reminder?.recurrence == .daily)
        #expect(b.store[id]?.paper == .mint && b.store[id]?.layer == .desktop)
    }

    @Test func theStateThereHasOnlyWhatBelongsToTheNote() async throws {
        let id = a.add("chào")
        await a.sync()
        let json = try json(id)
        #expect(json["text"] as? String == "63212601c9d62167abf48fb83d3a8f7700ceb25493b5fa06fc4d83bf05d3d841")
        #expect(["frame", "layer", "isOpen", "isCollapsed", "removed"].allSatisfy { json[$0] == nil })
        #expect(json["paper"] as? String == "yellow" && (json["stamps"] as? [String: String])?["paper"] != nil)
        #expect(FileManager.default.fileExists(atPath: a.home.appendingPathComponent("sync.json").path))
    }

    /// From a daily copy (F-47), with the id it had. `text` may be older than the last one that both Macs knew.
    @Test(arguments: ["Giỗ ông ngoại", "Giỗ ông"], [true, false])
    func aNoteThatWasRemovedForGoodComesBackOnBothMacs(_ text: String, _ otherHeard: Bool) async throws {
        let id = a.add("Giỗ ông")
        await a.sync()
        a.write("Giỗ ông ngoại", id)
        await a.sync()
        await b.sync()
        a.store.remove(id)
        await a.sync()
        if otherHeard {
            await b.sync()
            #expect(b.store[id]?.deleted != nil)
        }
        a.clock += 60
        a.store.create(Note(id: id, created: a.clock), body: RichText(text))
        for mac in [a, b, a, b] { await mac.sync() }
        #expect(a.text(id) == text && a.store[id]?.deleted == nil)
        #expect(b.store[id]?.deleted == nil)
        #expect(b.texts.contains(text) && a.texts == b.texts)
    }

    @Test func aPassThatFindsNothingNewWritesNothing() async throws {
        let id = a.add("một")
        await a.sync()
        await b.sync()
        let before = try Data(contentsOf: a.file(id, "json"))
        for mac in [a, b, a, b] { #expect(await mac.sync() == false) }
        #expect(try Data(contentsOf: a.file(id, "json")) == before)
        // Nor after both apps were started again, when every date was read from a file.
        try a.restart()
        try b.restart()
        for mac in [a, b] { #expect(await mac.sync() == false) }
    }

    @Test func twoEditsGiveTwoNotesOnBothMacs() async throws {
        let id = a.add("gốc")
        await a.sync()
        await b.sync()
        a.write("bản A", id)
        b.write("bản B", id)
        for mac in [a, b, a, b] { await mac.sync() }
        // B found the conflict, so B's text stays and A's is beside it.
        #expect(a.texts == ["bản B", "Other version\nbản A"] && b.texts == a.texts)
        #expect(a.text(id) == "bản B" && b.text(id) == "bản B")
        #expect(await a.sync() == false)
    }

    @Test func theServicePicksOneOfTwoEdits() async throws {
        // Each Mac has its own copy of the folder, and the service puts B's files over A's.
        let c = try TestMac()
        let id = a.add("gốc")
        await a.sync()
        func carry(_ from: TestMac, _ to: TestMac) throws {
            for type in ["md", "json"] {
                try FileManager.default.createDirectory(at: to.file(id).deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(contentsOf: from.file(id, type)).write(to: to.file(id, type))
            }
        }
        try carry(a, c)
        await c.sync()
        a.write("bản A", id)
        c.write("bản C", id)
        await a.sync()
        await c.sync()
        try carry(c, a)
        await a.sync()
        #expect(a.texts == ["bản A", "Other version\nbản C"])
        try carry(a, c)
        await c.sync()
        #expect(c.text(id) == "bản A")
    }

    @Test func aMissingFileRemovesNothing() async throws {
        let id = a.add("giữ lại")
        await a.sync()
        await b.sync()
        try FileManager.default.removeItem(at: a.file(id))
        try FileManager.default.removeItem(at: a.file(id, "json"))
        await b.sync()
        #expect(b.text(id) == "giữ lại" && b.store[id]?.deleted == nil)
        #expect(try String(contentsOf: a.file(id), encoding: .utf8) == "giữ lại")
    }

    @Test func aMissingFolderIsSaidAndNothingHappens() async throws {
        let id = a.add("giữ lại")
        await a.sync()
        let away = a.chosen.appendingPathComponent("away")
        try FileManager.default.moveItem(at: a.folder, to: away)
        let other = a.add("mới")
        a.store.remove(id)
        await a.sync()
        #expect(a.engine.state == .folderMissing && !FileManager.default.fileExists(atPath: a.folder.path))
        // The removal is remembered over a restart.
        try a.restart()
        try FileManager.default.moveItem(at: away, to: a.folder)
        await a.sync()
        #expect(a.engine.state == .upToDate && a.text(id) == nil && a.text(other) == "mới")
        #expect(try json(id)["removed"] as? Bool == true && !FileManager.default.fileExists(atPath: a.file(id).path))
    }

    @Test func deletingRemovingAndRestoring() async throws {
        let id = a.add("tạm")
        await a.sync()
        await b.sync()
        a.store.delete(id)
        await a.sync()
        await b.sync()
        #expect(b.store[id]?.deleted != nil && b.store[id]?.isOpen == false)
        a.store.remove(id)
        await a.sync()
        await b.sync()
        #expect(a.text(id) == nil && b.store[id]?.deleted != nil && b.text(id) == "tạm")
        #expect(!FileManager.default.fileExists(atPath: a.file(id).path))
        #expect(await b.sync() == false)
        b.store.restore(id)
        await b.sync()
        await a.sync()
        #expect(a.text(id) == "tạm" && a.store[id]?.deleted == nil && b.store[id]?.deleted == nil)
        #expect(await b.sync() == false && b.store[id]?.deleted == nil)
    }

    @Test func aRemovalDoesNotReachATextThatWasChanged() async throws {
        let id = a.add("tạm")
        await a.sync()
        await b.sync()
        a.store.remove(id)
        await a.sync()
        b.write("tạm, và thêm", id)
        await b.sync()
        await a.sync()
        #expect(b.store[id]?.deleted == nil && a.text(id) == "tạm, và thêm")
    }

    @Test func aRemovedNoteWhoseOldFilesComeBackIsMarkedAgain() async throws {
        let id = a.add("tạm")
        await a.sync()
        let old = try ["md", "json"].map { try Data(contentsOf: a.file(id, $0)) }
        a.store.remove(id)
        await a.sync()
        for (data, type) in zip(old, ["md", "json"]) { try data.write(to: a.file(id, type)) }
        await a.sync()
        #expect(a.text(id) == nil && !FileManager.default.fileExists(atPath: a.file(id).path))
        #expect(try json(id)["removed"] as? Bool == true)
    }

    // MARK: Halves that do not fit

    private func pair(_ id: UUID) throws -> [Data] { try ["md", "json"].map { try Data(contentsOf: a.file(id, $0)) } }

    /// Found by the random test with seed 252: a service put an old text beside the new state.
    @Test func anOldTextBesideTheNewStateIsRepaired() async throws {
        let id = a.add("chữ 1")
        await a.sync()
        let old = try pair(id)
        a.write("chữ 6", id)
        await a.sync()
        try old[0].write(to: a.file(id))
        // B has never seen the note, so it can only wait. A wrote both halves.
        await b.sync()
        #expect(b.text(id) == nil && b.engine.state == .waiting(1))
        await a.sync()
        await b.sync()
        #expect(b.text(id) == "chữ 6" && a.text(id) == "chữ 6" && b.engine.state == .upToDate && a.engine.state == .upToDate)
        #expect(await a.sync() == false)
    }

    @Test func anOldStateBesideTheNewTextIsRepaired() async throws {
        let id = a.add("chữ 1")
        await a.sync()
        let old = try pair(id)
        a.write("chữ 6", id)
        await a.sync()
        try old[1].write(to: a.file(id, "json"))
        await a.sync()
        await b.sync()
        #expect(b.text(id) == "chữ 6")
    }

    /// The app ended after it wrote the text and before it wrote the state and `sync.json`.
    @Test func aCrashBetweenTheTwoFilesIsRepairedAtTheNextLaunch() async throws {
        let id = a.add("chữ 1")
        await a.sync()
        await b.sync()
        a.write("chữ 2", id)
        try Data("chữ 2".utf8).write(to: a.file(id))
        try a.restart()
        await b.sync()
        #expect(b.text(id) == "chữ 1")
        await a.sync()
        await b.sync()
        #expect(b.text(id) == "chữ 2" && b.texts.count == 1 && b.earlier(id) == ["chữ 1"])
    }

    /// The same for a note that was not there before.
    @Test func aCrashAfterTheFirstTextIsRepairedAtTheNextLaunch() async throws {
        let id = a.add("chữ 1")
        try FileManager.default.createDirectory(at: a.file(id).deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("chữ 1".utf8).write(to: a.file(id))
        try a.restart()
        await a.sync()
        await b.sync()
        #expect(b.text(id) == "chữ 1")
    }

    /// The state says that our text was replaced: the text that did it is on its way.
    @Test func aNewStateThatKnowsOurTextWaitsForItsText() async throws {
        let id = a.add("chữ 1")
        await a.sync()
        await b.sync()
        let old = try pair(id)
        b.write("chữ 2", id)
        await b.sync()
        let new = try pair(id)
        try old[0].write(to: a.file(id))
        a.write("chữ 3", id)
        await a.sync()
        #expect(a.engine.state == .waiting(1))
        #expect(try pair(id) == [old[0], new[1]])
        try new[0].write(to: a.file(id))
        await a.sync()
        #expect(a.texts == ["chữ 3", "Other version\nchữ 2"])
    }

    // MARK: Quitting

    @Test func whatChangedJustBeforeTheEndIsThereAfterTheNextLaunch() async throws {
        let id = a.add("chữ 1"), other = a.add("tạm"), gone = a.add("bỏ")
        await a.sync()
        await b.sync()
        a.write("chữ 2", id)
        a.store.delete(other)
        a.store.remove(gone)
        try a.restart()
        await a.sync()
        await b.sync()
        #expect(b.text(id) == "chữ 2" && b.store[other]?.deleted != nil)
        // Without a memory of the removal, the files there would bring the note back.
        #expect(a.text(gone) == nil && b.store[gone]?.deleted != nil)
    }

    /// `removeExpired` runs at launch, before the first pass has read what this Mac remembers.
    @Test func aRemovalBeforeTheFirstPassIsRemembered() async throws {
        let id = a.add("bỏ")
        await a.sync()
        try a.restart()
        a.store.remove(id)
        try a.restart()
        await a.sync()
        #expect(a.text(id) == nil && a.store.allIDs.isEmpty)
        #expect(try json(id)["removed"] as? Bool == true)
    }

    /// A lot of typing while the other Mac sleeps: each pause of two seconds is a new text.
    @Test func manyTextsWhileTheOtherMacSleepsAreNoConflict() async throws {
        let id = a.add("chữ")
        await a.sync()
        await b.sync()
        for number in 1...120 {
            a.write("chữ \(number)", id)
            await a.sync()
        }
        await b.sync()
        #expect(b.texts == ["chữ 120"])
        let history = try #require(try json(id)["history"] as? [String])
        #expect(history.count == 120 && history.allSatisfy { $0.count == 16 })
        #expect((try json(id)["text"] as? String)?.count == 64)
    }

    // MARK: Found by a review

    @Test func smallChangesFromAnotherMacDoNotPushOutEarlierVersions() async throws {
        let id = a.add("chữ 0")
        await a.sync()
        await b.sync()
        // Yesterday B's own person made this version.
        var time = Date().addingTimeInterval(-86_400)
        b.store.now = { time }
        b.write("bản quý của B, đủ dài để giữ lại", id)
        b.store.flush()
        time += 3600
        b.write("chữ", id)
        b.store.flush()
        await b.sync()
        await a.sync()
        #expect(b.earlier(id).contains("bản quý của B, đủ dài để giữ lại"))
        for number in 1...25 {
            time += 5
            a.write("chữ \(number)", id)
            await a.sync()
            await b.sync()
        }
        #expect(b.text(id) == "chữ 25" && b.earlier(id).contains("bản quý của B, đủ dài để giữ lại"))
        #expect(b.store.revisions(of: id).count <= 4)
    }

    @Test func aDeletionThatDidNotSeeTheNewTextIsTakenBack() async throws {
        let id = a.add("một")
        await a.sync()
        await b.sync()
        // A is offline.
        a.store.delete(id)
        b.write("một, và nhiều hơn", id)
        await b.sync()
        await a.sync()
        await b.sync()
        #expect(a.text(id) == "một, và nhiều hơn" && a.store[id]?.deleted == nil && b.store[id]?.deleted == nil)
        // One that saw it stays.
        a.store.delete(id)
        await a.sync()
        await b.sync()
        #expect(b.store[id]?.deleted != nil)
    }

    @Test(arguments: [true, false]) func aNoteRemovedWhileItIsWrittenStaysAway(isNew: Bool) async throws {
        let id = a.add("một")
        if !isNew {
            await a.sync()
            a.write("hai", id)
        }
        a.engine.beforeWriting = { [store = a.store] in store.remove($0) }
        await a.sync()
        a.engine.beforeWriting = nil
        await a.sync()
        #expect(a.store.allIDs.isEmpty)
        #expect(try json(id)["removed"] as? Bool == true)
        try a.restart()
        await a.sync()
        #expect(a.store.allIDs.isEmpty)
    }

    /// The files there change at the same moment, so the note is judged again, without it being here.
    @Test func aNewNoteRemovedWhileTheFilesThereChangeStaysAway() async throws {
        let id = a.add("một")
        await a.sync()
        try a.forgetMemory()
        // Without a memory the greater value goes there.
        a.store.update(id) { $0.fontSize = 28 }
        let state = a.file(id, "json")
        let other = try Data(contentsOf: state) + Data("\n".utf8)
        var isAsked = false
        a.engine.beforeWriting = { [store = a.store] in
            isAsked = true
            store.remove($0)
            // What a service does at a bad moment.
            try? other.write(to: state)
        }
        await a.sync()
        a.engine.beforeWriting = nil
        await a.sync()
        #expect(isAsked && a.store.allIDs.isEmpty)
    }

    /// The same, and then the disk there fails, or the app quits.
    @Test(arguments: [true, false]) func aRemovalSurvivesAWriteThatDoesNotHappen(quits: Bool) async throws {
        let id = a.add("một")
        await a.sync()
        try a.forgetMemory()
        a.store.update(id) { $0.fontSize = 28 }
        let notes = a.folder.appendingPathComponent("notes")
        a.engine.beforeWriting = { [store = a.store, engine = a.engine] in
            store.remove($0)
            // If this fails the test does too: the note is written, and nothing is refused.
            try? FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: notes.path)
            if quits { engine.stop() }
        }
        await a.sync()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: notes.path)
        a.engine.beforeWriting = nil
        #expect(try json(id)["removed"] == nil)
        try a.restart()
        await a.sync()
        #expect(a.store.allIDs.isEmpty)
        #expect(try json(id)["removed"] as? Bool == true)
    }

    @Test func aMacThatCannotSaveMakesNoCopies() async throws {
        let id = a.add("gốc")
        await a.sync()
        await b.sync()
        a.write("bản A", id)
        b.write("bản B", id)
        await a.sync()
        b.store.flush()
        let notes = b.home.appendingPathComponent("notes")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: notes.path)
        for _ in 0..<3 { await b.sync() }
        #expect(b.store.allIDs == [id])
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: notes.path)
        await b.sync()
        #expect(b.texts == ["bản B", "Other version\nbản A"])
    }

    private func daily(_ day: Double) -> Reminder { Reminder(due: Date(timeIntervalSince1970: 1_800_000_000 + day * 86_400), recurrence: .daily) }

    @Test(arguments: [false, true]) func theAppsOwnStepOfAReminderDoesNotBringItBack(whileWriting: Bool) async throws {
        let id = a.add("uống thuốc")
        a.store.update(id) { $0.reminder = daily(0) }
        await a.sync()
        await b.sync()
        // A removes it. B is offline and goes on ringing, later than that.
        a.store.update(id) { $0.reminder = nil }
        await a.sync()
        let removed = try ["md", "json"].map { try Data(contentsOf: a.file(id, $0)) }
        b.clock += 100_000
        if whileWriting {
            b.store.update(id) { $0.paper = .mint }
            b.engine.beforeWriting = { [store = b.store] in store.stepReminder(of: $0, to: Date(timeIntervalSince1970: 1_800_086_400)) }
            // The state B saw last is still there while it steps.
            try FileManager.default.removeItem(at: b.file(id, "json"))
            await b.sync()
            b.engine.beforeWriting = nil
        } else {
            b.store.stepReminder(of: id, to: daily(1).due)
            // Quitting before the next pass changes nothing about that.
            try b.restart()
        }
        for (data, type) in zip(removed, ["md", "json"]) { try data.write(to: b.file(id, type)) }
        for mac in [b, a, b] { await mac.sync() }
        #expect(a.store[id]?.reminder == nil && b.store[id]?.reminder == nil)
    }

    /// The app answers a change that sync makes with a step of its own, before the change is over.
    @Test func aStepInTheMiddleOfAChangeIsNotTakenBack() async throws {
        let id = a.add("uống thuốc")
        a.store.update(id) { $0.reminder = daily(0) }
        await a.sync()
        await b.sync()
        a.store.update(id) { $0.paper = .mint }
        await a.sync()
        let app = NSObject()
        b.store.observe(app) { [store = b.store, next = daily(1).due] _ in
            if store[id]?.paper == .mint, store[id]?.reminder?.due != next { store.stepReminder(of: id, to: next) }
        }
        for _ in 0..<3 { await b.sync() }
        #expect(b.store[id]?.paper == .mint && b.store[id]?.reminder == daily(1))
        for mac in [a, b, a] { await mac.sync() }
        #expect(a.store[id]?.reminder == daily(1) && b.store[id]?.reminder == daily(1))
        _ = app
    }

    /// ADR 0016: when nobody answers an early notice, no file changes, so there is nothing to sync.
    @Test func anEarlyNoticeWithoutAnAnswerIsQuiet() async throws {
        let id = a.add("giỗ ông"), reminder = Reminder(due: daily(0).due, recurrence: .everyDays(3), early: .days(1))
        a.store.update(id) { $0.reminder = reminder }
        for mac in [a, b, a] { await mac.sync() }
        let before = try Data(contentsOf: a.file(id, "json"))
        for time in [daily(-1).due, daily(0).due] {
            for mac in [a, b] { #expect(mac.store[id]?.ringsAt(now: time, calendar: .current) == time) }
            for mac in [a, b, a, b] { await mac.sync() }
        }
        #expect(try Data(contentsOf: a.file(id, "json")) == before)
        for mac in [a, b] { #expect(mac.store[id]?.reminder == reminder && mac.store[id]?.snoozed == nil) }
        // Answered on one Mac, it is on the other, and the time itself stays.
        b.store.update(id) { $0.snoozed = reminder.due }
        for mac in [b, a] { await mac.sync() }
        #expect(a.store[id]?.ringsAt(now: daily(-1).due, calendar: .current) == reminder.due)
    }

    @Test func aStepReachesTheOtherMac() async throws {
        let id = a.add("uống thuốc")
        a.store.update(id) { $0.reminder = daily(0) }
        await a.sync()
        await b.sync()
        b.store.stepReminder(of: id, to: daily(1).due)
        for mac in [b, a, b] { await mac.sync() }
        #expect(a.store[id]?.reminder == daily(1) && b.store[id]?.reminder == daily(1))
    }

    @Test func doneAndSnoozeAreOneAnswerEach() async throws {
        let id = a.add("uống thuốc")
        a.store.update(id) { $0.reminder = daily(0) }
        await a.sync()
        await b.sync()
        let snoozed = daily(0).due.addingTimeInterval(600)
        b.store.update(id) { $0.snoozed = snoozed }
        // Later: done, so the next time is tomorrow, and not in ten minutes and then never.
        a.clock += 50
        a.store.update(id) { $0.reminder = daily(1) }
        for mac in [b, a, b, a] { await mac.sync() }
        for mac in [a, b] { #expect(mac.store[id]?.remindsAt == daily(1).due) }
    }

    @Test func aFileWithTwoStampsForAReminderIsRead() async throws {
        let id = a.add("uống thuốc")
        a.store.update(id) { ($0.reminder, $0.snoozed) = (daily(0), daily(0).due.addingTimeInterval(600)) }
        await a.sync()
        var state = try json(id)
        #expect(state["snoozed"] != nil && (state["reminder"] as? [String: Any])?.count == 2)
        var stamps = try #require(state["stamps"] as? [String: String])
        stamps["snoozed"] = "2027-02-01T00:00:00.000Z"
        state["stamps"] = stamps
        try JSONSerialization.data(withJSONObject: state).write(to: a.file(id, "json"))
        await b.sync()
        #expect(b.store[id]?.snoozed == daily(0).due.addingTimeInterval(600) && b.store[id]?.reminder == daily(0))
    }

    private func image(_ name: String, _ words: String) -> RichText {
        RichText("\u{FFFC}\n" + words, spans: [.init(range: NSRange(location: 0, length: 1), image: name)])
    }

    @Test func aNoteWhoseImageIsLostEverywhereGoesOnWithoutIt() async throws {
        let name = try a.store.addImage(Data([1, 2, 3]))
        let id = a.store.create(Note(created: a.clock), body: image(name, "một")).id
        let image = try Data(contentsOf: a.store.imageURL(name))
        try FileManager.default.removeItem(at: a.store.imageURL(name))
        await a.sync()
        let state = try json(id)
        #expect(a.engine.state == .upToDate && state["absent"] as? [String] == [name])
        await b.sync()
        #expect(b.store.body(of: id).attachments == [name] && b.engine.state == .upToDate)
        for mac in [a, b] { #expect(await mac.sync() == false) }
        // It is found again on one Mac, and reaches the other.
        try image.write(to: b.store.imageURL(name))
        await b.sync()
        await a.sync()
        #expect(FileManager.default.fileExists(atPath: a.store.imageURL(name).path))
    }

    @Test func anImageThatIsLostLaterDoesNotHoldUpAMacThatJoins() async throws {
        let name = try a.store.addImage(Data([1, 2, 3]))
        let id = a.store.create(Note(created: a.clock), body: image(name, "một")).id
        await a.sync()
        try FileManager.default.removeItem(at: a.store.imageURL(name))
        try FileManager.default.removeItem(at: a.folder.appendingPathComponent("attachments/" + name))
        await b.sync()
        #expect(b.store[id] == nil && b.engine.state == .waiting(1))
        await a.sync()
        await b.sync()
        #expect(b.store.body(of: id).attachments == [name] && a.engine.state == .upToDate && b.engine.state == .upToDate)
    }

    @Test func anEmptyOtherVersionMakesNoNote() async throws {
        let id = a.add("gốc")
        await a.sync()
        await b.sync()
        a.write("", id)
        await a.sync()
        b.write("bản B", id)
        for mac in [b, a, b] { await mac.sync() }
        #expect(a.texts == ["bản B"] && b.texts == ["bản B"])
    }

    @Test func aLinkInTheFolderLeadsNowhere() async throws {
        let name = UUID().uuidString + ".pdf"
        let secret = a.home.appendingPathComponent("secret")
        try Data("bí mật".utf8).write(to: secret)
        let folder = SyncFolder(chosen: a.chosen)
        try FileManager.default.createDirectory(at: a.folder.appendingPathComponent("attachments"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: a.folder.appendingPathComponent("notes"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: a.folder.appendingPathComponent("attachments/" + name), withDestinationURL: secret)
        await #expect(throws: (any Error).self) { try await folder.fetchAttachment(name) }
        #expect(try await folder.scan().attachments.isEmpty)
        let id = UUID()
        try FileManager.default.createSymbolicLink(at: a.file(id), withDestinationURL: secret)
        #expect(try await folder.scan().notes[id]?.there == .unreadable)
    }

    @Test func aTextOfAbsurdSizeIsNotRead() async throws {
        let id = a.add("một")
        await a.sync()
        let file = try FileHandle(forWritingTo: a.file(id))
        try file.truncate(atOffset: 21_000_000)
        try file.close()
        await a.sync()
        #expect(a.text(id) == "một" && a.engine.state == .waiting(1))
        #expect(try FileManager.default.attributesOfItem(atPath: a.file(id).path)[.size] as? Int == 21_000_000)
    }

    // MARK: Caution

    @Test func aNoteWithTheKeyboardWaits() async throws {
        let id = a.add("một")
        await a.sync()
        await b.sync()
        a.write("hai", id)
        await a.sync()
        b.busy = [id]
        await b.sync()
        #expect(b.text(id) == "một")
        b.busy = []
        await b.sync()
        #expect(b.text(id) == "hai")
    }

    @Test func aTextWithoutItsStateWaitsAndSettingsCanSayIt() async throws {
        let id = a.add("một")
        await a.sync()
        try FileManager.default.moveItem(at: a.file(id, "json"), to: a.chosen.appendingPathComponent("late"))
        await b.sync()
        #expect(b.text(id) == nil && b.engine.state == .waiting(1))
        try FileManager.default.moveItem(at: a.chosen.appendingPathComponent("late"), to: a.file(id, "json"))
        await b.sync()
        #expect(b.text(id) == "một" && b.engine.state == .upToDate)
    }

    @Test func aNoteWaitsForItsImagesAndFiles() async throws {
        let name = try a.store.addImage(Data([0x89, 0x50, 0x4E, 0x47]))
        let picture = try a.store.addImage(Data([1, 2, 3]))
        let id = a.store.create(Note(picture: picture), body: RichText("\u{FFFC}", spans: [.init(range: NSRange(location: 0, length: 1), image: name)])).id
        await a.sync()
        let image = a.folder.appendingPathComponent("attachments/" + name)
        let late = a.chosen.appendingPathComponent("late.png")
        try FileManager.default.moveItem(at: image, to: late)
        await b.sync()
        #expect(b.text(id) == nil && b.engine.state == .waiting(1))
        try FileManager.default.moveItem(at: late, to: image)
        await b.sync()
        #expect(b.store.body(of: id).attachments == [name] && b.store[id]?.picture == picture)
        #expect(try Data(contentsOf: b.store.imageURL(name)) == Data([0x89, 0x50, 0x4E, 0x47]))
    }

    @Test func whatCannotBeReadIsLeftAloneOnBothSides() async throws {
        let id = a.add("một"), other = a.add("hai")
        await a.sync()
        // There: no text.
        let damaged = Data([0xFF, 0x00, 0xFF])
        try damaged.write(to: a.file(id))
        // On B: a file that is no text either.
        try damaged.write(to: b.home.appendingPathComponent("notes/\(other.uuidString).md"))
        try b.restart()
        a.write("một, khác", id)
        await a.sync()
        await b.sync()
        #expect(try Data(contentsOf: a.file(id)) == damaged)
        #expect(b.store.allIDs.isEmpty && b.engine.state == .waiting(2))
        #expect(try String(contentsOf: a.file(other), encoding: .utf8) == "hai")
    }

    @Test func anEmptyNoteIsNotCopied() async throws {
        let id = a.add("")
        await a.sync()
        #expect(!FileManager.default.fileExists(atPath: a.file(id, "json").path))
        a.write("có chữ", id)
        await a.sync()
        a.write("", id)
        await a.sync()
        await b.sync()
        #expect(b.text(id) == "")
    }

    @Test func notesThatAreThereWhenAMacJoinsArriveClosed() async throws {
        let old = a.add("cũ")
        await a.sync()
        await b.sync()
        #expect(b.store[old]?.isOpen == false)
        a.clock += 60
        let new = a.add("mới")
        await a.sync()
        await b.sync()
        #expect(b.store[new]?.isOpen == true)
    }

    @Test func namesThatAServiceMadeAreIgnored() async throws {
        let id = a.add("một")
        await a.sync()
        try Data("x".utf8).write(to: a.folder.appendingPathComponent("notes/\(id.uuidString) (conflicted copy).md"))
        await b.sync()
        #expect(b.texts == ["một"] && b.engine.state == .upToDate)
    }

    @Test func fieldsOfALaterVersionAreKept() async throws {
        let id = a.add("một")
        await a.sync()
        var state = try json(id)
        state["shape"] = "round"
        state["version"] = 9
        var stamps = try #require(state["stamps"] as? [String: String])
        stamps["shape"] = "2026-12-26T10:00:00.000Z"
        state["stamps"] = stamps
        try JSONSerialization.data(withJSONObject: state).write(to: a.file(id, "json"))
        await b.sync()
        b.write("hai", id)
        await b.sync()
        let after = try json(id)
        #expect(after["shape"] as? String == "round" && after["version"] as? Int == 9)
        #expect((after["stamps"] as? [String: String])?["shape"] == "2026-12-26T10:00:00.000Z")
    }

    @Test func aTextThatCannotBeKeptIsNotReplaced() async throws {
        let id = a.add("một")
        await a.sync()
        await b.sync()
        a.write("hai", id)
        await a.sync()
        // A file where the folder of the earlier versions should be.
        let revisions = b.home.appendingPathComponent("revisions")
        try Data().write(to: revisions)
        await b.sync()
        #expect(b.text(id) == "một")
        try FileManager.default.removeItem(at: revisions)
        await b.sync()
        #expect(b.text(id) == "hai" && b.earlier(id) == ["một"])
    }

    @Test func filesThatChangeWhileANoteIsJudgedAreJudgedAgain() async throws {
        let id = a.add("một")
        await a.sync()
        await b.sync()
        let folder = SyncFolder(chosen: a.chosen)
        let seen = try #require(try await folder.scan().notes[id])
        b.write("hai", id)
        await b.sync()
        let newer = try await folder.write(id, state: SyncRecord(text: "", created: 0, modified: 0), text: .unread("ba"), removesText: false, judged: seen.seal)
        #expect(newer?.seal.text == sha256("hai") && b.text(id) == "hai")
        #expect(try String(contentsOf: a.file(id), encoding: .utf8) == "hai")
    }

    @Test func turningItOffLeavesBothFoldersAndForgets() async throws {
        let id = a.add("một")
        await a.sync()
        try await a.engine.forget()
        a.write("hai", id)
        await a.engine.pass()
        #expect(!FileManager.default.fileExists(atPath: a.home.appendingPathComponent("sync.json").path))
        #expect(try String(contentsOf: a.file(id), encoding: .utf8) == "một")
    }

    @Test func aChangeStartsAPassAfterTheDelay() async throws {
        let (delays, release) = AsyncStream<Void>.makeStream()
        a.engine.delay = { for await _ in delays { return } }
        let id = a.add("một")
        a.write("hai", id)
        release.yield()
        // The pass has begun once the timer is done; asking for one more waits for it.
        while !FileManager.default.fileExists(atPath: a.file(id, "json").path) { await Task.yield() }
        #expect(try String(contentsOf: a.file(id), encoding: .utf8) == "hai")
    }

    @Test func aChangeInTheFolderIsNoticed() async throws {
        // Another process has to write: a Mac does not answer its own files.
        var watch: FolderWatch?
        try await confirmation(expectedCount: 1...) { confirm in
            let (events, heard) = AsyncStream<Void>.makeStream()
            watch = FolderWatch(a.folder) { heard.yield(); confirm() }
            #expect(watch != nil)
            let touch = Process()
            touch.executableURL = URL(fileURLWithPath: "/bin/sh")
            touch.arguments = ["-c", "sleep 0.3; echo x > \"$0\"", a.folder.appendingPathComponent("x").path]
            try touch.run()
            for await _ in events { break }
        }
        withExtendedLifetime(watch) {}
    }
}
