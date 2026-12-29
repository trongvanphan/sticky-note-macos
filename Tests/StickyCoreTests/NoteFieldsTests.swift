import Foundation
import Testing
@testable import StickyCore

private func date(_ seconds: Double) -> Date { Date(timeIntervalSince1970: seconds) }

/// A note is taken apart in several places: under a new id, in its file, and by sync. A new field that is forgotten in one of them
/// loses its value without a word, so these tests go through all fields there are.
@MainActor @Suite struct NoteFieldsTests {
    /// Another value in every field than a new note has.
    private let full: Note = {
        var note = Note(
            created: date(1000), modified: date(2000), paper: .mint, layer: .floating, frame: CGRect(x: -300, y: 40, width: 300, height: 200),
            isOpen: false, isCollapsed: true, isTranslucent: true, isLocked: true, picture: "a.png", fontSize: 18, pattern: .squares,
            app: "com.apple.Safari", deleted: date(3000), reminder: Reminder(due: date(4000), recurrence: .daily), snoozed: date(5000))
        note.others = ["shape": #""round""#]
        return note
    }()
    private let new = Note(created: date(0))

    /// By name.
    private func fields(_ note: Note) -> [String: String] {
        Dictionary(uniqueKeysWithValues: Mirror(reflecting: note).children.map { ($0.label ?? "", String(describing: $0.value)) })
    }

    @Test func everyFieldIsTried() {
        let plain = fields(new)
        for (name, value) in fields(full) { #expect(value != plain[name], "give `full` another \(name) than a new note has") }
    }

    @Test func aTakenIdChangesOnlyTheId() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("StickyNoteTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let store = try NoteStore(home: home)
        #expect(store.create(full) == full)
        let second = store.create(full)
        #expect(second.id != full.id && store[second.id] == second)
        var (expected, found) = (fields(full), fields(second))
        (expected["id"], found["id"]) = (nil, nil)
        #expect(found == expected)
        store.flush()
    }

    @Test func theFileHoldsEveryField() throws {
        #expect(Note(stateFile: try full.stateFile(), fallback: Note(id: full.id, created: date(0))) == full)
    }

    @Test func syncChangesWhatIsSharedAndNothingElse() {
        var note = full
        note.apply([:])
        #expect(note == full)

        var other = new
        other.apply(full.syncFields)
        let shared = Set(SyncField.allCases.map(\.rawValue) + ["snoozed"])
        let (before, after, theirs) = (fields(new), fields(other), fields(full))
        for (name, value) in after { #expect(value == (shared.contains(name) ? theirs[name] : before[name]), "\(name)") }
    }
}
