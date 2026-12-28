import Foundation
import Testing
@testable import StickyCore

/// Every row of the tables in ADR 0012, without a file.
@Suite struct SyncJudgeTests {
    typealias Judge = SyncJudge
    private static let fields: [SyncField: String] = Note(created: Date(timeIntervalSince1970: 0)).syncFields

    /// Texts are named by a letter instead of their SHA.
    private func here(_ text: String, _ changes: [SyncField: String] = [:]) -> Judge.Here {
        .init(text: text, created: 10, modified: 20, fields: Self.fields.merging(changes) { $1 })
    }
    private func record(_ text: String, _ history: [String] = [], _ changes: [SyncField: SyncValue] = [:]) -> SyncRecord {
        var fields = Self.fields.mapValues { SyncValue(json: $0, stamp: 10) }
        fields[.removed] = SyncValue(json: "false", stamp: 10)
        return SyncRecord(text: text, history: history, created: 10, modified: 20, fields: fields.merging(changes) { $1 })
    }
    private func text(_ name: String, asHere: String? = nil) -> Judge.Text { .init(sha: name, asHere: asHere ?? name, body: RichText(name), attachments: []) }
    private func there(_ record: SyncRecord) -> Judge.There { .files(text: record.isRemoved ? nil : text(record.text), state: record) }
    private func memory(_ text: String, _ history: [String] = [], _ changes: [SyncField: SyncValue] = [:], isGone: Bool = false) -> Judge.Memory {
        let record = record(text, history, changes)
        var fieldsHere = record.fields.mapValues(\.json)
        fieldsHere[.removed] = nil
        return .init(here: text, there: text, history: history, created: 10, modified: 20, fields: record.fields, fieldsHere: fieldsHere, isGone: isGone)
    }
    private func plan(_ verdict: Judge.Verdict) throws -> Judge.Plan {
        guard case .act(let plan) = verdict else { throw CocoaError(.featureUnsupported, userInfo: ["verdict": "\(verdict)"]) }
        return plan
    }
    private func judge(_ here: Judge.Here?, _ there: Judge.There, _ memory: Judge.Memory?, now: Int = 1000) -> Judge.Verdict {
        SyncJudge.judge(here: here, there: there, memory: memory, now: now)
    }
    private func value(_ json: String, _ stamp: Int) -> SyncValue { .init(json: json, stamp: stamp) }

    // MARK: Texts

    @Test func sameAndSame() throws {
        let plan = try plan(judge(here("a"), there(record("a")), memory("a")))
        #expect(plan.action == .keep && !plan.writesText && !plan.writesState && plan.applies.isEmpty)
    }

    @Test func changedHere() throws {
        let plan = try plan(judge(here("b"), there(record("a", ["0"])), memory("a", ["0"])))
        #expect(plan.action == .keep && plan.writesText && plan.writesState)
        #expect(plan.record.text == "b" && plan.record.history == ["0", "a"])
    }

    @Test func changedThere() throws {
        let plan = try plan(judge(here("a"), there(record("c", ["a", "b"])), memory("a")))
        #expect(plan.action == .take && !plan.writesText && !plan.writesState)
        #expect(plan.record.text == "c" && plan.record.history == ["a", "b"])
    }

    @Test(arguments: ["b", "c"]) func anOldTextOfOursCameBack(_ now: String) throws {
        let plan = try plan(judge(here(now), there(record("a")), memory("b", ["a"])))
        #expect(plan.action == .keep && plan.writesText && plan.record.text == now)
        #expect(plan.record.history == (now == "b" ? ["a"] : ["a", "b"]))
    }

    @Test func twoEdits() throws {
        let plan = try plan(judge(here("b"), there(record("c", ["a"])), memory("a")))
        #expect(plan.action == .split && plan.writesText)
        #expect(plan.record.text == "b" && plan.record.history == ["a", "c"])
        // The other Mac finds its own text in the history and takes ours.
        #expect(try self.plan(judge(here("c"), there(plan.record), memory("c", ["a"]))).action == .take)
    }

    @Test func twoEditsAndTheServicePickedTheOtherOne() throws {
        // Ours was there already, so nothing changed here, and their history does not know it.
        #expect(try plan(judge(here("b"), there(record("c", ["a"])), memory("b", ["a"]))).action == .split)
    }

    @Test func aTextThatWasChangedBackIsNoOldFile() throws {
        // Ticked and unticked there: both know both, theirs went on.
        #expect(try plan(judge(here("b"), there(record("a", ["a", "b"])), memory("b", ["a"]))).action == .take)
        // The file from before that comes back to a Mac that saw it all.
        let old = try plan(judge(here("b"), there(record("a", ["b"])), memory("b", ["a", "b", "a"])))
        #expect(old.action == .keep && old.writesText)
        // Changed here and changed back there are two edits.
        #expect(try plan(judge(here("c"), there(record("a", ["a", "b"])), memory("b", ["a"]))).action == .split)
    }

    @Test func missingThere() throws {
        let plan = try plan(judge(here("a"), .missing, memory("a", ["0"])))
        #expect(plan.action == .keep && plan.writesText && plan.applies.isEmpty && plan.record.history == ["0"])
        #expect(try self.plan(judge(here("a"), .missing, nil)).writesText)
    }

    @Test func missingHere() throws {
        #expect(try plan(judge(nil, there(record("a")), nil)).action == .arrive)
        // Not known to be removed, only gone: a crash may have lost it here.
        #expect(try plan(judge(nil, there(record("a")), memory("a"))).action == .arrive)
        #expect(judge(nil, .missing, memory("a")) == .nothing)
    }

    @Test func theSameTextOnBothSidesIsNoConflict() throws {
        for memory in [nil, memory("a")] {
            let plan = try plan(judge(here("b"), there(record("b", ["x"])), memory))
            #expect(plan.action == .keep && !plan.writesText)
        }
        // Written differently by another version of the app.
        let plan = try plan(judge(here("b"), .files(text: text("B", asHere: "b"), state: record("B")), nil))
        #expect(plan.action == .keep && !plan.writesText && plan.record.text == "B")
    }

    @Test func withoutAMemoryOursIsTheLastText() throws {
        #expect(try plan(judge(here("a"), there(record("b", ["a"])), nil)).action == .take)
        #expect(try plan(judge(here("a"), there(record("b")), nil)).action == .split)
    }

    // MARK: Files that have not arrived

    @Test func halvesThatDoNotFitWait() {
        #expect(judge(here("a"), .files(text: text("b"), state: record("a")), memory("a")) == .wait)
        #expect(judge(here("b"), .files(text: text("a"), state: record("c", ["a"])), memory("a")) == .wait)
        #expect(judge(nil, .files(text: text("a"), state: nil), nil) == .wait)
        #expect(judge(nil, .files(text: nil, state: record("a")), nil) == .wait)
        #expect(judge(here("a"), .files(text: nil, state: record("b", ["a"])), memory("a")) == .wait)
        #expect(judge(here("a"), .files(text: text("b"), state: nil), memory("a")) == .wait)
        #expect(judge(here("a"), .unreadable, memory("a")) == .wait)
    }

    @Test func aHalfThatWasTakenAwayIsWrittenAgain() throws {
        #expect(try plan(judge(here("a"), .files(text: nil, state: record("a")), memory("a"))).writesText)
        #expect(try plan(judge(here("a"), .files(text: text("a"), state: nil), memory("a"))).writesState)
    }

    // MARK: Fields

    @Test func theLaterStampWinsForEachField() throws {
        // Paper changed there, translucent here.
        let theirs = record("a", [], [.paper: value("\"mint\"", 500)])
        let plan = try plan(judge(here("a", [.isTranslucent: "true"]), there(theirs), memory("a")))
        #expect(plan.applies == [.paper: "\"mint\""])
        #expect(plan.record.fields[.isTranslucent] == value("true", 1000) && plan.record.fields[.paper] == value("\"mint\"", 500))
        #expect(plan.writesState && !plan.writesText)
    }

    @Test func forEqualStampsTheGreaterTextWins() throws {
        for (ours, theirs) in [("\"mint\"", "\"sky\""), ("\"sky\"", "\"mint\"")] {
            let memory = memory("a", [], [.paper: value(ours, 50)])
            let plan = try plan(judge(here("a", [.paper: ours]), there(record("a", [], [.paper: value(theirs, 50)])), memory))
            #expect(plan.record.fields[.paper] == value("\"sky\"", 50))
        }
    }

    @Test func aChangeOfAKnownValueIsLaterWhateverTheClockSays() throws {
        let known = [SyncField.paper: value("\"mint\"", 5000)]
        let plan = try plan(judge(here("a", [.paper: "\"sky\""]), there(record("a", [], known)), memory("a", [], known), now: 1000))
        #expect(plan.record.fields[.paper] == value("\"sky\"", 5001))
    }

    @Test func createdIsTheEarliestAndModifiedTheLatest() throws {
        var theirs = record("a")
        (theirs.created, theirs.modified) = (5, 90)
        let plan = try plan(judge(here("a"), there(theirs), memory("a")))
        #expect(plan.record.created == 5 && plan.record.modified == 90 && !plan.writesState)
    }

    @Test func aValueOfALaterVersionIsNotAChange() throws {
        let full = "{\"due\":\"2027-01-01T02:00:00Z\",\"repeat\":\"hourly\"}", stripped = "{\"due\":\"2027-01-01T02:00:00Z\"}"
        let theirs = [SyncField.reminder: value(full, 50)]
        // What this version keeps for a later one, and what version 1.6 made of it: that is read again, and nobody else is told.
        for (inFile, applies) in [(full, [:]), (stripped, [SyncField.reminder: full])] {
            var memory = memory("a", [], theirs)
            memory.fieldsHere[.reminder] = inFile
            let plan = try plan(judge(here("a", [.reminder: inFile]), there(record("a", [], theirs)), memory))
            #expect(!plan.writesState && plan.applies == applies && plan.record.fields[.reminder] == theirs[.reminder])
        }
    }

    @Test func aDeletionIsTakenOnlyForTheTextItWasMadeFor() throws {
        let deleted = [SyncField.deleted: value("\"1970-01-01T00:00:00.500Z\"", 500)]
        #expect(try plan(judge(here("a"), there(record("a", [], deleted)), memory("a"))).applies.keys.contains(.deleted))
        let plan = try plan(judge(here("b"), there(record("a", [], deleted)), memory("a")))
        #expect(plan.applies.isEmpty && plan.writesText)
        #expect(plan.record.fields[.deleted] == value("null", 1000))
    }

    // MARK: Removed for good

    private let mark = [SyncField.removed: SyncValue(json: "true", stamp: 700)]

    @Test func aRemovedNoteIsMarked() throws {
        let gone = memory("a", ["0"], mark, isGone: true)
        for text in ["a", "0"] {
            let plan = try plan(judge(nil, there(record(text)), gone))
            #expect(plan.action == .mark && plan.record.isRemoved)
        }
        #expect(judge(nil, there(record("a", ["0"], mark)), gone) == .nothing)
        #expect(judge(nil, .missing, gone) == .nothing)
    }

    @Test func anotherTextBringsARemovedNoteBack() throws {
        let gone = memory("a", ["0"], mark, isGone: true)
        #expect(try plan(judge(nil, there(record("b", ["a"])), gone)).action == .arrive)
        #expect(try plan(judge(nil, there(record("a", [], [.removed: value("false", 900)])), gone)).action == .arrive)
    }

    @Test func aMarkMovesTheNoteToRecentlyDeletedUnlessItWasChanged() throws {
        let marked = there(record("a", [], mark))
        let taken = try plan(judge(here("a"), marked, memory("a")))
        #expect(taken.applies == [.removed: "true"] && !taken.writesText && !taken.writesState)
        let kept = try plan(judge(here("b"), marked, memory("a")))
        #expect(kept.applies.isEmpty && kept.writesText && kept.record.fields[.removed] == value("false", 1000))
    }

    @Test func restoringTakesTheMarkAway() throws {
        var memory = memory("a", [], mark)
        memory.fieldsHere[.deleted] = "\"1970-01-01T00:00:00.700Z\""
        let marked = there(record("a", [], mark))
        // Still in Recently Deleted.
        let quiet = try plan(judge(here("a", [.deleted: memory.fieldsHere[.deleted]!]), marked, memory))
        #expect(!quiet.writesText && !quiet.writesState && quiet.applies.isEmpty)
        let restored = try plan(judge(here("a"), marked, memory))
        #expect(restored.writesText && restored.record.fields[.removed] == value("false", 1000))
    }

    @Test func whenAnotherMacTakesTheMarkAwayTheNoteComesBack() throws {
        var memory = memory("a", [], mark)
        memory.fieldsHere[.deleted] = "\"1970-01-01T00:00:00.700Z\""
        let plan = try plan(judge(here("a", [.deleted: memory.fieldsHere[.deleted]!]), there(record("a", [], [.removed: value("false", 900)])), memory))
        #expect(plan.applies[.deleted] == "null" && !plan.writesState)
    }

    @Test func aNoteThatNobodyHasAndIsMarkedStaysAway() {
        #expect(judge(nil, there(record("a", [], mark)), nil) == .nothing)
    }
}
