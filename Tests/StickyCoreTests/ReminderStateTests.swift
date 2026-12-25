import Foundation
import Testing
@testable import StickyCore

/// A reminder in the state of a note (context/04-data/note-format.md).
@MainActor @Suite struct ReminderStateTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("StickyTests-" + UUID().uuidString)
    private let due = Date(timeIntervalSince1970: 1_798_293_600) // 2026-12-26 21:00 in Vietnam.

    private func state(_ id: UUID) throws -> [String: Any] {
        let file = folder.appendingPathComponent("notes/\(id.uuidString).json")
        return try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
    }

    @Test func aReminderAndItsSnoozeSurviveARestart() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var store: NoteStore? = try NoteStore(home: folder)
        let id = try #require(store?.create(Note(), body: RichText("họp"))).id
        store?.update(id) {
            $0.reminder = Reminder(due: due, recurrence: .lunarMonthly(day: 15))
            $0.snoozed = due.addingTimeInterval(600)
        }
        store?.flush()
        store = nil

        let json = try state(id)
        #expect(json["reminder"] as? [String: String] == ["due": "2026-12-26T14:00:00Z", "repeat": "lunar-monthly:15"])
        #expect(json["snoozed"] as? String == "2026-12-26T14:10:00.000Z")

        let note = try #require(try NoteStore(home: folder)[id])
        #expect(note.reminder == Reminder(due: due, recurrence: .lunarMonthly(day: 15)))
        #expect(note.snoozed == due.addingTimeInterval(600))
        #expect(note.remindsAt == due.addingTimeInterval(600))
    }

    @Test func aNoteWithoutAReminderIsWrittenAsBefore() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try NoteStore(home: folder)
        let id = store.create(Note(), body: RichText("họp")).id
        store.flush()
        #expect(try state(id)["reminder"] == nil)
        #expect(try state(id)["snoozed"] == nil)
    }

    @Test func aReminderThatMakesNoSenseCostsOnlyItself() throws {
        let fallback = Note()
        for reminder in [#""soon""#, #"{"due": "soon"}"#, #"{"repeat": "daily"}"#, "null"] {
            let note = Note(stateFile: Data(#"{"paper": "sky", "snoozed": "2026-12-26T14:10:00Z", "reminder": \#(reminder)}"#.utf8), fallback: fallback)
            #expect(note.reminder == nil)
            #expect(note.snoozed == nil, "a snooze without a reminder means nothing")
            #expect(note.paper == .sky)
        }
    }

    @Test func aDeletedNoteIsSilentAndAClosedOneIsNot() {
        var note = Note(isOpen: false, reminder: Reminder(due: due))
        #expect(note.remindsAt == due)
        note.deleted = due
        #expect(note.remindsAt == nil)
    }

    @Test func aNoteThatGetsAnotherIdKeepsItsReminder() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try NoteStore(home: folder)
        let first = store.create(Note(reminder: Reminder(due: due)), body: RichText("một"))
        let second = store.create(first, body: RichText("hai"))
        #expect(second.id != first.id)
        #expect(second.reminder == Reminder(due: due))
    }
}

@Suite struct ReminderTimesTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        return calendar
    }()
    private func date(_ text: String) -> Date { try! Date(text + ":00+07:00", strategy: .iso8601) }
    private func times(_ now: String) -> ReminderTimes { ReminderTimes(now: date(now), calendar: calendar) }

    @Test func onAFridayAfternoon() {
        let times = times("2026-12-25T16:20")
        #expect(times.inTenMinutes == date("2026-12-25T16:30"))
        #expect(times.inOneHour == date("2026-12-25T17:20"))
        #expect(times.thisEvening == date("2026-12-25T20:00"))
        #expect(times.tomorrow == date("2026-12-26T09:00"))
        #expect(times.nextMonday == date("2026-12-28T09:00"))
    }

    @Test func theEveningIsOfferedOnlyBeforeIt() {
        #expect(times("2026-12-25T19:59").thisEvening != nil)
        #expect(times("2026-12-25T20:00").thisEvening == nil)
    }

    @Test func nextMondayIsNeverTodayAndNotOfferedTwice() {
        #expect(times("2026-12-28T08:00").nextMonday == date("2027-01-04T09:00"))
        #expect(times("2026-12-27T08:00").nextMonday == nil)
    }

    @Test func theLunarDateOfAMoment() {
        // Shortly after midnight in Vietnam, while it is still the 21st in UTC.
        #expect(LunarCalendar.lunar(date("2027-01-22T00:30"), calendar: calendar) == LunarDate(day: 15, month: 12, year: 2026))
    }
}
