import Foundation
import Testing
@testable import StickyCore

private func calendar(_ zone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone)!
    return calendar
}

private func formatter(_ zone: String) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = calendar(zone)
    formatter.timeZone = TimeZone(identifier: zone)
    formatter.dateFormat = "yyyy-MM-dd HH:mm"
    return formatter
}

/// The next `count` times, each asked for at the moment of the one before.
private func series(
    _ due: String, _ recurrence: String, after now: String, count: Int = 3, zone: String = "Asia/Ho_Chi_Minh"
) -> [String] {
    let dates = formatter(zone)
    let reminder = Reminder(due: dates.date(from: due)!, recurrence: Recurrence(rawValue: recurrence)!)
    var date = dates.date(from: now)!, list: [String] = []
    for _ in 0..<count {
        date = reminder.next(after: date, calendar: calendar(zone))!
        list.append(dates.string(from: date))
    }
    return list
}

/// The early notice (ADR 0016).
@Suite struct EarlyNoticeTests {
    private let dates = formatter("Asia/Ho_Chi_Minh"), days = calendar("Asia/Ho_Chi_Minh")
    private func note(_ due: String, _ early: String, snoozed: String? = nil) -> Note {
        Note(reminder: Reminder(due: dates.date(from: due)!, early: EarlyNotice(rawValue: early)!), snoozed: snoozed.flatMap(dates.date))
    }
    private func rings(_ note: Note, at now: String) -> String? {
        note.ringsAt(now: dates.date(from: now)!, calendar: days).map(dates.string)
    }

    @Test(arguments: ["30m", "120m", "1d", "366d"]) func isReadAndWritten(_ text: String) {
        #expect(EarlyNotice(rawValue: text)?.rawValue == text)
    }
    @Test(arguments: ["", "d", "0d", "-1d", "03d", "+3d", "367d", "3h", "2881m", "3 d", "d3"]) func whatIsNoNotice(_ text: String) {
        #expect(EarlyNotice(rawValue: text) == nil)
    }

    @Test func itRingsEarlyAndAtTheTime() {
        let note = note("2027-04-16 09:00", "3d")
        #expect(rings(note, at: "2027-04-01 09:00") == "2027-04-13 09:00")
        #expect(rings(note, at: "2027-04-14 09:00") == "2027-04-13 09:00")
        // Nobody answered: the time itself asks again, and nothing had to be written for it.
        #expect(rings(note, at: "2027-04-16 09:00") == "2027-04-16 09:00")
        #expect(note.remindsAt == dates.date(from: "2027-04-16 09:00"))
    }

    @Test func anAnswerLeavesTheTimeItselfAndASnoozeEndsThere() {
        #expect(rings(note("2027-04-16 09:00", "3d", snoozed: "2027-04-16 09:00"), at: "2027-04-13 09:01") == "2027-04-16 09:00")
        let snoozed = note("2027-04-16 09:00", "3d", snoozed: "2027-04-14 09:00")
        #expect(rings(snoozed, at: "2027-04-13 09:01") == "2027-04-14 09:00")
        #expect(rings(snoozed, at: "2027-04-16 10:00") == "2027-04-16 09:00")
        // What the note says is when it is, not when we ask.
        #expect(snoozed.remindsAt == dates.date(from: "2027-04-16 09:00"))
        // A snooze after the time is as it always was.
        let late = note("2027-04-16 09:00", "3d", snoozed: "2027-04-17 09:00")
        #expect(rings(late, at: "2027-04-16 10:00") == "2027-04-17 09:00" && late.remindsAt == dates.date(from: "2027-04-17 09:00"))
    }

    @Test func aNoticeThatIsOverWhenItIsSetIsLeftOut() {
        var note = Note()
        note.remind(self.note("2027-04-16 09:00", "3d").reminder, now: dates.date(from: "2027-04-15 09:00")!, calendar: days)
        #expect(rings(note, at: "2027-04-15 09:00") == "2027-04-16 09:00")
        note.remind(nil, now: Date(), calendar: days)
        #expect(note.reminder == nil && note.snoozed == nil)
    }

    /// Days keep the clock time when summer time starts, minutes are minutes.
    @Test func daysAndMinutesDiffer() {
        let dates = formatter("Europe/Berlin"), days = calendar("Europe/Berlin")
        func notice(_ early: String) -> String? {
            Reminder(due: dates.date(from: "2027-03-28 09:00")!, early: EarlyNotice(rawValue: early)!).notice(calendar: days).map(dates.string)
        }
        #expect(notice("1d") == "2027-03-27 09:00")
        #expect(notice("1440m") == "2027-03-27 08:00")
    }

    @Test func aNoticeThatIsRemovedStaysAway() throws {
        var reminder = try #require(Reminder(json: ["due": "2027-01-01T02:00:00Z", "early": "3d"]))
        #expect(reminder.early == .days(3))
        reminder.early = nil
        #expect(reminder.json as? [String: String] == ["due": "2027-01-01T02:00:00Z"])
        // One that we cannot read stays.
        let later = try #require(Reminder(json: ["due": "2027-01-01T02:00:00Z", "early": "3 moons"]))
        #expect(later.early == nil && later.json["early"] as? String == "3 moons")
    }
}

@Test(arguments: [
    ("2026-12-25 21:59", UpcomingPart.due), ("2026-12-25 22:00", .due), ("2026-12-25 22:01", .today), ("2026-12-26 00:00", .tomorrow),
    ("2026-12-27 00:00", .week), ("2027-01-01 23:59", .week), ("2027-01-02 00:00", .later),
])
func theHeadingOfATime(_ date: String, part: UpcomingPart) {
    let dates = formatter("Asia/Ho_Chi_Minh")
    #expect(UpcomingPart(of: dates.date(from: date)!, now: dates.date(from: "2026-12-25 22:00")!, calendar: calendar("Asia/Ho_Chi_Minh")) == part)
}

@Test func onceIsOnce() {
    let due = Date(timeIntervalSince1970: 1_800_000_000)
    #expect(Reminder(due: due).next(after: due, calendar: calendar("Asia/Ho_Chi_Minh")) == nil)
    #expect(Reminder(due: due).next(after: due - 60, calendar: calendar("Asia/Ho_Chi_Minh")) == nil)
}

@Test func daysAndWeeks() {
    #expect(series("2026-12-25 08:00", "daily", after: "2026-12-30 08:00") == ["2026-12-31 08:00", "2027-01-01 08:00", "2027-01-02 08:00"])
    // Missed for days, it comes back today when today's time is still ahead.
    #expect(series("2026-12-20 08:00", "daily", after: "2026-12-30 07:59", count: 1) == ["2026-12-30 08:00"])
    #expect(series("2026-12-24 08:30", "weekdays", after: "2026-12-24 08:30") == ["2026-12-25 08:30", "2026-12-28 08:30", "2026-12-29 08:30"])
    #expect(series("2026-12-28 09:00", "weekly", after: "2026-12-28 09:00") == ["2027-01-04 09:00", "2027-01-11 09:00", "2027-01-18 09:00"])
    // Every other week keeps its rhythm after a missed one.
    #expect(series("2027-01-01 09:00", "weekly:2", after: "2027-01-08 12:00") == ["2027-01-15 09:00", "2027-01-29 09:00", "2027-02-12 09:00"])
    // So does every third day.
    #expect(series("2026-12-20 08:00", "daily:3", after: "2026-12-24 12:00") == ["2026-12-26 08:00", "2026-12-29 08:00", "2027-01-01 08:00"])
    #expect(series("2026-12-20 08:00", "daily:3", after: "2026-12-26 07:59", count: 1) == ["2026-12-26 08:00"])
    // Several days of the week, over a Sunday, and today when its time is still ahead.
    #expect(series("2026-12-28 09:00", "weekly-on:1/3", after: "2026-12-28 09:00") == ["2026-12-30 09:00", "2027-01-04 09:00", "2027-01-06 09:00"])
    #expect(series("2026-12-20 09:00", "weekly-on:2/7", after: "2026-12-27 08:59") == ["2026-12-27 09:00", "2026-12-29 09:00", "2027-01-03 09:00"])
    // Before the first time, the first time is next.
    #expect(series("2027-01-15 09:00", "daily", after: "2026-12-25 12:00", count: 2) == ["2027-01-15 09:00", "2027-01-16 09:00"])
}

@Test func shortMonths() {
    #expect(series("2027-01-31 09:00", "monthly:31", after: "2027-01-31 09:00", count: 4)
        == ["2027-02-28 09:00", "2027-03-31 09:00", "2027-04-30 09:00", "2027-05-31 09:00"])
    #expect(series("2027-02-28 09:00", "yearly:29/2", after: "2027-02-28 09:00") == ["2028-02-29 09:00", "2029-02-28 09:00", "2030-02-28 09:00"])
    #expect(series("2026-12-20 09:00", "yearly:20/12", after: "2026-12-25 09:00", count: 1) == ["2027-12-20 09:00"])
    #expect(series("2026-12-05 09:00", "monthly:5", after: "2026-12-25 09:00", count: 2) == ["2027-01-05 09:00", "2027-02-05 09:00"])
}

@Test func lunarSeries() {
    #expect(series("2027-01-22 09:00", "lunar-monthly:15", after: "2027-01-22 09:00", count: 2) == ["2027-02-20 09:00", "2027-03-22 09:00"])
    // 2025 has month 6 twice, and both have a full moon.
    #expect(series("2025-06-10 09:00", "lunar-monthly:15", after: "2025-07-01 09:00", count: 3) == ["2025-07-09 09:00", "2025-08-08 09:00", "2025-09-06 09:00"])
    // A yearly day comes once, in the month itself and not in the leap month (from 25 July 2025).
    #expect(series("2024-07-06 09:00", "lunar-yearly:1/6", after: "2025-01-01 09:00", count: 2) == ["2025-06-25 09:00", "2026-07-14 09:00"])
    // Month 12 has 29 days in 2026, so the last day of the year is the 29th.
    #expect(series("2026-02-16 20:00", "lunar-yearly:30/12", after: "2026-02-16 20:00", count: 2) == ["2027-02-05 20:00", "2028-01-25 20:00"])
}

@Test func summerTimeKeepsTheClockTime() {
    let zone = "America/New_York"
    #expect(series("2027-03-12 09:00", "daily", after: "2027-03-13 09:00", zone: zone)
        == ["2027-03-14 09:00", "2027-03-15 09:00", "2027-03-16 09:00"])
    // 2:30 does not exist on 14 March 2027. It becomes 3:30 that day, and 2:30 again after it.
    #expect(series("2027-03-12 02:30", "daily", after: "2027-03-13 02:30", zone: zone)
        == ["2027-03-14 03:30", "2027-03-15 02:30", "2027-03-16 02:30"])
    // 1:30 comes twice on 7 November 2027, the reminder once.
    #expect(series("2027-11-05 01:30", "daily", after: "2027-11-06 01:30", zone: zone)
        == ["2027-11-07 01:30", "2027-11-08 01:30", "2027-11-09 01:30"])
    // In Lebanon the skipped hour is the first of the day.
    #expect(series("2027-03-26 00:15", "daily", after: "2027-03-27 00:15", count: 2, zone: "Asia/Beirut")
        == ["2027-03-28 01:15", "2027-03-29 00:15"])
}

@Test(arguments: [
    (Recurrence.daily, "daily"), (.weekdays, "weekdays"), (.everyDays(2), "daily:2"), (.weekly(interval: 1), "weekly"), (.weekly(interval: 2), "weekly:2"),
    (.monthly(day: 5), "monthly:5"), (.yearly(day: 20, month: 12), "yearly:20/12"), (.yearly(day: 29, month: 2), "yearly:29/2"),
    (.lunarMonthly(day: 15), "lunar-monthly:15"), (.lunarYearly(day: 10, month: 3), "lunar-yearly:10/3"),
    (.weeklyOn([1, 3]), "weekly-on:1/3"), (.weeklyOn([1, 2, 3, 4, 5, 6]), "weekly-on:1/2/3/4/5/6"),
])
func recurrenceText(_ recurrence: Recurrence, _ text: String) {
    #expect(recurrence.rawValue == text)
    #expect(Recurrence(rawValue: text) == recurrence)
}

@Test(arguments: [
    "", "Daily", "hourly", "daily:1", "weekly:", "weekly:0", "weekly:-1", "weekly:x", "monthly", "monthly:0", "monthly:32",
    "monthly:5/1", "yearly:31/4", "yearly:12", "yearly:1/13", "lunar-monthly:31", "lunar-yearly:1/0", "yearly:1/2/3", "monthly:5:5",
    "weekly-on", "weekly-on:", "weekly-on:1", "weekly-on:3/1", "weekly-on:1/1", "weekly-on:0/1", "weekly-on:1/8", "weekly-on:1/",
    "weekly-on:01/3", "weekly-on:+1/3", "weekly-on:1/x", "weekly-on:1,3",
])
func unknownRecurrence(_ text: String) {
    #expect(Recurrence(rawValue: text) == nil)
}

@Test func manyWeekdaysHaveAShorterName() {
    #expect(Recurrence(rawValue: "weekly-on:1/2/3/4/5") == .weekdays)
    #expect(Recurrence(rawValue: "weekly-on:1/2/3/4/5/6/7") == .daily)
    #expect(Recurrence(weekdays: [5, 1]) == .weeklyOn([1, 5]))
    #expect(Recurrence(weekdays: [1]) == nil)
}

@Test func json() throws {
    let due = Date(timeIntervalSince1970: 1_798_293_600) // 2026-12-26 21:00 in Vietnam
    let reminder = Reminder(due: due, recurrence: .lunarYearly(day: 10, month: 3))
    let text = jsonText(reminder.json)
    #expect(text == #"{"due":"2026-12-26T14:00:00Z","repeat":"lunar-yearly:10/3"}"#)
    #expect(Reminder(json: reminder.json) == reminder)
    #expect(jsonText(Reminder(due: due).json) == #"{"due":"2026-12-26T14:00:00Z"}"#)
    // Written by hand, or by a later version.
    func read(_ text: String) -> Reminder? { (jsonValue(text) as? [String: Any]).flatMap(Reminder.init(json:)) }
    for text in [
        #"{"due":"2026-12-26T21:00:00+07:00","repeat":"hourly"}"#, #"{"due":"2026-12-26T14:00:00.000Z"}"#,
        #"{"due":"2026-12-26T14:00:00Z","repeat":null}"#, #"{"due":"2026-12-26T14:00:00Z","repeat":7}"#,
    ] {
        let reminder = read(text)
        #expect(reminder?.due == due && reminder?.recurrence == nil, "\(text)")
    }
    #expect(read(#"{"due":"tomorrow"}"#) == nil)
}
