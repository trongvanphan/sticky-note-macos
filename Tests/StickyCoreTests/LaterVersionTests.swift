import Foundation
import Testing
@testable import StickyCore

/// Files of a later version (ADR 0015): what this one cannot read is still there after it has saved.
@MainActor @Suite struct LaterVersionTests {
    private let id = UUID()
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("StickyTests-" + UUID().uuidString)
    private var file: URL { folder.appendingPathComponent("notes/\(id.uuidString).json") }

    /// A note as the later version left it.
    private func leave(_ state: String, text: String = "họp") throws {
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("notes"), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: folder.appendingPathComponent("notes/\(id.uuidString).md"))
        try Data(state.utf8).write(to: file)
    }
    /// The file after a change with this version.
    private func state(after change: (inout Note) -> Void) throws -> [String: Any] {
        let store = try NoteStore(home: folder)
        store.update(id, change)
        store.flush()
        return try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
    }

    @Test func aFieldNobodyHereKnowsStays() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try leave(#"{"version": 9, "shape": {"corners": 3, "names": ["ấm", null]}, "isPinned": true, "paper": "sky"}"#)
        let after = try state { $0.isCollapsed = true }
        #expect((after["shape"] as? NSDictionary) == ["corners": 3, "names": ["ấm", NSNull()]])
        #expect(after["isPinned"] as? Bool == true && after["version"] as? Int == 9)
        #expect(after["isCollapsed"] as? Bool == true && after["paper"] as? String == "sky")
    }

    @Test func aPaperALayerAndAPatternWeDoNotHaveStayUntilSomebodyChooses() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try leave(#"{"paper": "coral", "layer": "dock", "pattern": "dots"}"#)
        #expect(try NoteStore(home: folder)[id]?.paper == .yellow)
        var after = try state { $0.isCollapsed = true }
        #expect(after["paper"] as? String == "coral" && after["layer"] as? String == "dock" && after["pattern"] as? String == "dots")

        // Yellow is what the person sees already. It is a choice all the same.
        after = try state { $0.paper = .yellow }
        #expect(after["paper"] as? String == "yellow" && after["layer"] as? String == "dock")
        after = try state {
            $0.layer = .floating
            $0.pattern = nil
        }
        #expect(after["layer"] as? String == "floating" && after["pattern"] == nil)
    }

    @Test func aRepetitionWeCannotReadStaysWithItsReminder() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try leave(#"{"reminder": {"due": "2027-01-01T02:00:00Z", "repeat": "hourly:3", "sound": "bell"}}"#)
        let after = try state { $0.snoozed = Date(timeIntervalSince1970: 1_800_000_000) }
        #expect(after["reminder"] as? [String: String] == ["due": "2027-01-01T02:00:00Z", "repeat": "hourly:3", "sound": "bell"])
        #expect(after["snoozed"] as? String == "2027-01-15T08:00:00.000Z")

        // Another reminder is another one.
        let new = try state { $0.reminder = Reminder(due: Date(timeIntervalSince1970: 1_800_000_000), recurrence: .daily) }
        #expect(new["reminder"] as? [String: String] == ["due": "2027-01-15T08:00:00Z", "repeat": "daily"])
    }

    @Test func theNextTimeOfAReminderKeepsWhatWeCannotRead() throws {
        let reminder = try #require(Reminder(json: ["due": "2027-01-01T02:00:00Z", "repeat": "daily", "sound": "bell"]))
        let next = reminder.moved(to: Date(timeIntervalSince1970: 1_800_000_000))
        #expect(next.json as? [String: String] == ["due": "2027-01-15T08:00:00Z", "repeat": "daily", "sound": "bell"])
    }

    /// Damage is repaired as before. It is no news from a later version.
    @Test func whatNoVersionWritesIsNotKept() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try leave(#"{"paper": 7, "layer": null, "created": "tomorrow", "reminder": {"due": "2027-01-01T02:00:00Z", "repeat": 7}}"#)
        let after = try state { $0.isCollapsed = true }
        #expect(after["paper"] as? String == "yellow" && after["layer"] as? String == "desktop" && after["created"] as? String != "tomorrow")
        #expect(after["reminder"] as? [String: String] == ["due": "2027-01-01T02:00:00Z"])
    }

    @Test func aSizeWeDoNotHaveStaysUntilSomebodyChooses() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try leave(#"{"fontSize": 48}"#)
        #expect(try NoteStore(home: folder)[id]?.fontSize == 28)
        var after = try state { $0.isCollapsed = true }
        #expect(after["fontSize"] as? Double == 48)
        after = try state { $0.fontSize = 28 }
        #expect(after["fontSize"] as? Double == 28)
        // No version writes that.
        try leave(#"{"fontSize": -3}"#)
        after = try state { $0.isCollapsed = true }
        #expect(after["fontSize"] as? Double == 11)
    }

    /// It is read as infinity, and writing that would stop the app at every launch.
    @Test func aNumberTooLargeForJSONIsDamage() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try leave(#"{"paper": "sky", "zoom": -1e400, "a": {"b": [-1e400]}, "c": 1, "reminder": {"due": "2099-01-01T02:00:00Z", "volume": -1e999}}"#)
        let after = try state { $0.isCollapsed = true }
        #expect(after["paper"] as? String == "sky" && after["c"] as? Int == 1 && after["zoom"] == nil && after["a"] == nil)
        #expect(after["reminder"] as? [String: String] == ["due": "2099-01-01T02:00:00Z"])
    }

    @Test func anImageThatOnlyALaterVersionUsesIsNoWaste() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let cover = UUID().uuidString + ".png", sound = UUID().uuidString + ".m4a", waste = UUID().uuidString + ".png"
        try leave(#"{"cover": {"image": "\#(cover)"}, "reminder": {"due": "2099-01-01T02:00:00Z", "sound": "\#(sound)"}}"#)
        let attachments = folder.appendingPathComponent("attachments")
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
        for name in [cover, sound, waste] { try Data("x".utf8).write(to: attachments.appendingPathComponent(name)) }
        let store = try NoteStore(home: folder)
        store.trash = { try FileManager.default.removeItem(at: $0) }
        store.removeExpired()
        #expect(try Set(FileManager.default.contentsOfDirectory(atPath: attachments.path)) == [cover, sound])
    }

    /// The note may be a drawing, of which this version sees nothing. It looks empty and is not.
    @Test func aNoteThatOnlyLooksEmptyIsNotRemoved() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try leave(#"{"version": 9, "sketch": {"strokes": [1, 2, 3]}}"#, text: "")
        let store = try NoteStore(home: folder)
        #expect(!store.isUnused(id))
        store.close(id)
        #expect(store[id]?.isOpen == false && store[id]?.deleted == nil)
        store.delete(id)
        #expect(store[id]?.deleted != nil)
        store.flush()
        #expect(try read(file)["sketch"] as? [String: [Int]] == ["strokes": [1, 2, 3]])

        // A colour we do not have is no content, and neither is a higher version.
        try leave(#"{"version": 9, "paper": "coral", "fontSize": 48}"#, text: "")
        let plain = Note(stateFile: try Data(contentsOf: file), fallback: Note(id: id))
        #expect(!plain.hasMoreThanText && plain.others.count == 3)
    }

    // MARK: Between two Macs

    /// The file there as a later version would write it, changed after what is there now.
    private func rewrite(_ file: URL, _ values: [String: Any]) throws {
        var state = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        var stamps = try #require(state["stamps"] as? [String: String])
        for (key, value) in values {
            state[key] = value
            stamps[key] = "2030-01-01T00:00:00.000Z"
        }
        state["stamps"] = stamps
        try JSONSerialization.data(withJSONObject: state).write(to: file)
    }
    private func read(_ file: URL) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
    }

    @Test func whatCameFromALaterVersionIsKeptHereToo() async throws {
        let mac = try TestMac()
        let id = mac.add("giỗ ông")
        await mac.sync()
        let reminder = ["due": "2027-01-01T02:00:00Z", "repeat": "hourly:3"]
        try rewrite(mac.file(id, "json"), ["paper": "coral", "pattern": "dots", "reminder": reminder])
        await mac.sync()
        mac.store.flush()

        let here = mac.home.appendingPathComponent("notes/\(id.uuidString).json")
        var state = try read(here)
        #expect(state["paper"] as? String == "coral" && state["pattern"] as? String == "dots")
        #expect(state["reminder"] as? [String: String] == reminder)
        #expect(mac.store[id]?.paper == .yellow && mac.store[id]?.reminder?.recurrence == nil)

        // An edit here tells the other Mac nothing about them, and afterwards both are quiet.
        mac.write("giỗ bà", id)
        await mac.sync()
        #expect(await mac.sync() == false)
        state = try read(mac.file(id, "json"))
        #expect(state["paper"] as? String == "coral" && state["reminder"] as? [String: String] == reminder)

        // A choice does.
        mac.store.update(id) { $0.paper = .yellow }
        await mac.sync()
        #expect(try read(mac.file(id, "json"))["paper"] as? String == "yellow")
        #expect(try read(mac.file(id, "json"))["pattern"] as? String == "dots")
    }

    /// A drawing from a Mac with a later version. Here it looks empty, whether it was drawn before the note came or after.
    @Test(arguments: [true, false]) func aNoteThatOnlyLooksEmptyIsNotRemovedOnAnotherMac(isDrawnFirst: Bool) async throws {
        let a = try TestMac(), b = try TestMac(chosen: a.chosen)
        await b.sync()
        a.clock += 60
        let id = a.add("nháp")
        await a.sync()
        if !isDrawnFirst { await b.sync() }
        a.write("", id)
        await a.sync()
        try rewrite(a.file(id, "json"), ["sketch": ["strokes": [1, 2, 3]]])
        await b.sync()
        #expect(b.text(id) == "" && b.store[id]?.hasMoreThanText == true)
        #expect(await b.sync() == false)

        b.store.close(id)
        await b.sync()
        await a.sync()
        #expect(b.store[id]?.isOpen == false && b.store[id]?.deleted == nil && a.store[id] != nil && a.store[id]?.deleted == nil)
        #expect(try read(a.file(id, "json"))["removed"] == nil)

        // Drawn on over there: the copy here follows.
        try rewrite(a.file(id, "json"), ["sketch": ["strokes": [4]], "zoom": 0.1])
        await b.sync()
        #expect(b.store[id]?.others["sketch"] == #"{"strokes":[4]}"#)
        try b.restart()
        #expect(await b.sync() == false, "read from the disk, it is the same")
        b.store.delete(id)
        for mac in [b, a, b, a] { await mac.sync() }
        #expect(a.store[id]?.deleted != nil && b.store[id]?.deleted != nil)
        #expect(try (read(a.file(id, "json"))["sketch"] as? [String: [Int]]) == ["strokes": [4]])
        #expect(await a.sync() == false)
        #expect(await b.sync() == false)
    }

    /// The folder has `null` for a shared field without a value: no content, and no reason to forget what is here.
    @Test func anEmptyFieldFromTheFolderIsNoContent() async throws {
        let mac = try TestMac()
        let empty = mac.add("nháp"), drawn = mac.add("hình")
        await mac.sync()
        for id in [empty, drawn] { try rewrite(mac.file(id, "json"), ["sketch": NSNull()]) }
        mac.store.update(drawn) { $0.others["sketch"] = "[1,2]" }
        await mac.sync()
        #expect(mac.store[empty]?.hasMoreThanText == false && mac.store[drawn]?.others["sketch"] == "[1,2]")
        mac.write("", empty)
        mac.store.close(empty)
        #expect(mac.store[empty].map { $0.deleted != nil } ?? true, "as every note without text")
        await mac.sync()
        #expect(await mac.sync() == false)
    }

    /// The memory of sync is gone, so the note here speaks for itself. It must not say "yellow".
    @Test func aMacThatForgotTellsNoStandIn() async throws {
        let mac = try TestMac()
        let id = mac.add("một")
        await mac.sync()
        try rewrite(mac.file(id, "json"), ["paper": "coral", "fontSize": 48, "pattern": "dots"])
        await mac.sync()
        try mac.forgetMemory()
        try FileManager.default.removeItem(at: mac.file(id, "json"))
        await mac.sync()
        let there = try read(mac.file(id, "json"))
        #expect(there["paper"] as? String == "coral" && there["fontSize"] as? Double == 48 && there["pattern"] as? String == "dots")
        #expect(await mac.sync() == false)
    }

    @Test func theOtherVersionOfATextHasThePaperOfBoth() async throws {
        let a = try TestMac(), b = try TestMac(chosen: a.chosen)
        let id = a.add("một")
        await a.sync()
        try rewrite(a.file(id, "json"), ["paper": "coral"])
        for mac in [a, b] { await mac.sync() }
        a.write("bản A", id)
        b.write("bản B", id)
        for mac in [a, b, a, b] { await mac.sync() }
        let other = try #require(a.store.allIDs.first { $0 != id })
        #expect(a.text(other)?.hasPrefix("Other version") == true)
        a.store.flush()
        #expect(try read(a.home.appendingPathComponent("notes/\(other.uuidString).json"))["paper"] as? String == "coral")
    }

    /// A Mac on 1.6 dropped the repetition from its own files. After its update it reads again what it has known all along; otherwise
    /// "Done" there would end the series on every Mac.
    @Test func afterAnUpdateAMacReadsAgainWhatItCouldNotRead() async throws {
        let mac = try TestMac()
        let id = mac.add("tưới cây")
        await mac.sync()
        let full = ["due": "2027-01-01T02:00:00Z", "repeat": "weekly:2"], stripped = ["due": "2027-01-01T02:00:00Z"]
        try rewrite(mac.file(id, "json"), ["reminder": full])
        await mac.sync()
        mac.store.flush()

        // As the old version had left it.
        let here = mac.home.appendingPathComponent("notes/\(id.uuidString).json"), memory = mac.home.appendingPathComponent("sync.json")
        var state = try read(here), known = try read(memory)
        state["reminder"] = stripped
        func strip(_ value: Any) -> Any {
            guard var fields = value as? [String: Any] else { return (value as? [Any])?.map(strip) ?? value }
            if var values = fields["valuesHere"] as? [String: Any] {
                values["reminder"] = jsonText(stripped)
                fields["valuesHere"] = values
                return fields
            }
            return fields.mapValues(strip)
        }
        known = try #require(strip(known) as? [String: Any])
        try JSONSerialization.data(withJSONObject: state).write(to: here)
        try JSONSerialization.data(withJSONObject: known).write(to: memory)
        try mac.restart()
        #expect(mac.store[id]?.reminder?.recurrence == nil)

        let there = try Data(contentsOf: mac.file(id, "json"))
        await mac.sync()
        #expect(mac.store[id]?.reminder?.recurrence == .weekly(interval: 2))
        // Nothing to tell the others, and nothing more to do.
        #expect(await mac.sync() == false)
        #expect(try Data(contentsOf: mac.file(id, "json")) == there)
    }
}
