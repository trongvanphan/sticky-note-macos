import Foundation
import Testing
@testable import StickyCore

/// The state file by itself. What the store does with it is in NoteStoreTests, that no field is missing in NoteFieldsTests.
@Suite struct NoteStateTests {
    /// Half of all dates lie just below their millisecond when they were read from a file.
    @Test func datesStayWhatTheyAreHoweverOftenTheyAreSaved() throws {
        var note = Note(created: Date(timeIntervalSince1970: 1_800_000_000.123))
        for _ in 0..<50 { note = Note(stateFile: try note.stateFile(), fallback: Note(id: note.id)) }
        #expect(note.created.milliseconds == 1_800_000_000_123)
    }

    @Test func aDateIsWrittenToTheMillisecond() {
        #expect(Date(timeIntervalSince1970: 0).stateText == "1970-01-01T00:00:00.000Z")
        #expect(Date(timeIntervalSince1970: 1_800_000_000.123).stateText == "2027-01-15T08:00:00.123Z")
    }

    /// Another program may leave the fraction out.
    @Test func aDateIsReadWithAndWithoutItsFraction() {
        #expect(Date(stateText: "2027-01-15T08:00:00.123Z")?.milliseconds == 1_800_000_000_123)
        #expect(Date(stateText: "2027-01-15T08:00:00Z")?.milliseconds == 1_800_000_000_000)
        #expect(Date(stateText: "tomorrow") == nil)
    }

    @Test func aBadValueCostsOnlyItself() {
        let fallback = Note(created: Date(timeIntervalSince1970: 1000))
        let state = #"{"created": "tomorrow", "paper": "sky", "layer": 7, "frame": {"x": 1, "y": 2, "width": -5, "height": 9}}"#
        let note = Note(stateFile: Data(state.utf8), fallback: fallback)
        #expect(note.created == fallback.created && note.paper == .sky)
        #expect(note.layer == fallback.layer && note.frame == fallback.frame)
        #expect(Note(stateFile: Data("no JSON".utf8), fallback: fallback) == fallback)
    }
}
