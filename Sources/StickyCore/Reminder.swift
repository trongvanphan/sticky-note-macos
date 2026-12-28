import Foundation

/// How a reminder comes back. As text in a note's state file: context/04-data/note-format.md.
public enum Recurrence: Equatable, Sendable, RawRepresentable, Codable {
    case daily, weekdays
    /// Counted from the due date; from 2 on.
    case everyDays(Int)
    /// On the weekday of the due date, every `interval` weeks.
    case weekly(interval: Int)
    /// On two to six days of every week, ascending; 1 is Monday. `init(weekdays:)` keeps to that.
    case weeklyOn([Int])
    /// A month that is too short has it on its last day; so has 29 February.
    case monthly(day: Int), yearly(day: Int, month: Int)
    case lunarMonthly(day: Int), lunarYearly(day: Int, month: Int)

    public var rawValue: String {
        switch self {
        case .daily: "daily"
        case .weekdays: "weekdays"
        case .everyDays(let interval): "daily:\(interval)"
        case .weekly(1): "weekly"
        case .weekly(let interval): "weekly:\(interval)"
        case .weeklyOn(let days): "weekly-on:" + days.map(String.init).joined(separator: "/")
        case .monthly(let day): "monthly:\(day)"
        case .yearly(let day, let month): "yearly:\(day)/\(month)"
        case .lunarMonthly(let day): "lunar-monthly:\(day)"
        case .lunarYearly(let day, let month): "lunar-yearly:\(day)/\(month)"
        }
    }

    public init?(rawValue: String) {
        let parts = rawValue.split(separator: ":", omittingEmptySubsequences: false)
        let texts = parts.count == 2 ? parts[1].split(separator: "/", omittingEmptySubsequences: false) : []
        let numbers = texts.compactMap { Int($0) }
        guard parts.count <= 2, numbers.count == texts.count else { return nil }
        switch (parts[0], numbers.count) {
        case ("daily", 0) where parts.count == 1: self = .daily
        case ("daily", 1) where (2...366).contains(numbers[0]): self = .everyDays(numbers[0])
        case ("weekdays", 0) where parts.count == 1: self = .weekdays
        case ("weekly", 0) where parts.count == 1: self = .weekly(interval: 1)
        case ("weekly", 1) where (1...520).contains(numbers[0]): self = .weekly(interval: numbers[0])
        case ("weekly-on", 2...7) where numbers.map(String.init).joined(separator: "/") == parts[1]
            && zip(numbers, numbers.dropFirst()).allSatisfy(<):
            self.init(weekdays: Set(numbers))
        case ("monthly", 1) where (1...31).contains(numbers[0]): self = .monthly(day: numbers[0])
        case ("lunar-monthly", 1) where (1...30).contains(numbers[0]): self = .lunarMonthly(day: numbers[0])
        case ("yearly", 2) where (1...12).contains(numbers[1])
            && (1...JulianDay.length(ofMonth: numbers[1], year: 2024)).contains(numbers[0]):
            self = .yearly(day: numbers[0], month: numbers[1])
        case ("lunar-yearly", 2) where (1...12).contains(numbers[1]) && (1...30).contains(numbers[0]):
            self = .lunarYearly(day: numbers[0], month: numbers[1])
        default: return nil
        }
    }

    /// Several days of every week, from 1, Monday, to 7. Monday to Friday and the whole week have names of their own.
    public init?(weekdays: Set<Int>) {
        guard weekdays.count > 1, weekdays.isSubset(of: 1...7) else { return nil }
        switch weekdays {
        case [1, 2, 3, 4, 5, 6, 7]: self = .daily
        case [1, 2, 3, 4, 5]: self = .weekdays
        default: self = .weeklyOn(weekdays.sorted())
        }
    }
}

extension Recurrence {
    /// The first time after `date` in a series that has `start` as one of its days, or lies on fixed days.
    func next(after date: Date, from start: Int, time: Int, clock: WallClock) -> Date? {
        let today = clock.day(of: date), (year, month, _) = JulianDay.date(today)
        /// The days that can come next, in order. One is enough unless today's time has passed; the last covers a
        /// clock that is put forward or back.
        let days: [Int?] = switch self {
        case .daily:
            (0...2).map { today + $0 }
        case .everyDays(let interval):
            (0...2).map { start + ((today - start) / max(1, interval) + $0) * max(1, interval) }
        case .weekdays:
            (0...4).map { today + $0 }.filter { JulianDay.weekday($0) < 5 }
        case .weekly(let interval):
            (0...2).map { start + ((today - start) / (7 * max(1, interval)) + $0) * 7 * max(1, interval) }
        case .weeklyOn(let weekdays):
            (0...7).map { today + $0 }.filter { weekdays.contains(JulianDay.weekday($0) + 1) }
        case .monthly(let day):
            (0...2).map { JulianDay.clamped(year: year, month: month + $0, day: day) }
        case .yearly(let day, let month):
            (0...2).map { JulianDay.clamped(year: year + $0, month: month, day: day) }
        case .lunarMonthly(let day):
            LunarCalendar.months(from: today, count: 3).map { $0.start + min(max(day, 1), $0.length) - 1 }
        case .lunarYearly(let day, let month):
            (0...2).map { LunarCalendar.yearlyDay(day, month: month, year: LunarCalendar.lunar(today).year + $0) }
        }
        return days.lazy.compactMap { $0.flatMap { clock.date(day: $0, time: time) } }.first { $0 > date }
    }
}

/// How long before its time a reminder is announced (ADR 0016). As text in a state file: "30m", "3d".
public enum EarlyNotice: Equatable, Sendable, RawRepresentable {
    /// `minutes` is a duration. `days` keeps the time on the clock.
    case minutes(Int), days(Int)

    public var rawValue: String {
        switch self {
        case .minutes(let count): "\(count)m"
        case .days(let count): "\(count)d"
        }
    }

    public init?(rawValue: String) {
        guard let count = Int(rawValue.dropLast()), "\(count)" == rawValue.dropLast() else { return nil }
        switch rawValue.last {
        case "m" where (1...2880).contains(count): self = .minutes(count)
        case "d" where (1...366).contains(count): self = .days(count)
        default: return nil
        }
    }
}

/// When a note asks for attention.
public struct Reminder: Equatable, Sendable {
    public var due: Date
    public var recurrence: Recurrence?
    /// It also rings this long before `due`.
    public var early: EarlyNotice?
    /// What a later version wrote about this reminder and this one cannot read, as JSON text by key (ADR 0015).
    /// It goes when somebody sets another reminder.
    var others: [String: String] = [:]

    public init(due: Date, recurrence: Recurrence? = nil, early: EarlyNotice? = nil) {
        self.due = due
        self.recurrence = recurrence
        self.early = early
    }

    /// When the early notice comes.
    public func notice(calendar: Calendar) -> Date? {
        switch early {
        case nil: return nil
        case .minutes(let count): return due.addingTimeInterval(Double(-60 * count))
        case .days(let count):
            let clock = WallClock(calendar)
            return clock.date(day: clock.day(of: due) - count, time: clock.time(of: due))
        }
    }

    /// The same reminder at another of its times.
    public func moved(to due: Date) -> Reminder {
        var reminder = self
        reminder.due = due
        return reminder
    }

    /// The first time after `date`, at the same clock time as `due`; nil when it does not repeat.
    /// The series starts at `due`: before that moment, the first time is `due` itself.
    public func next(after date: Date, calendar: Calendar) -> Date? {
        guard let recurrence else { return nil }
        guard date >= due else { return due }
        let clock = WallClock(calendar)
        return recurrence.next(after: date, from: clock.day(of: due), time: clock.time(of: due), clock: clock)
    }

    // MARK: JSON

    /// `nil` without a time.
    init?(json: [String: Any]) {
        guard let text = json["due"] as? String, let due = (try? Date(text, strategy: .iso8601))
            ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) else { return nil }
        self.init(due: due, recurrence: (json["repeat"] as? String).flatMap(Recurrence.init(rawValue:)),
                  early: (json["early"] as? String).flatMap(EarlyNotice.init(rawValue:)))
        var rest = json
        // Sync keeps the snooze in here. It is a field of the note.
        for key in ["due", "snoozed"] { rest[key] = nil }
        if recurrence != nil || !(json["repeat"] is String) { rest["repeat"] = nil }
        if early != nil || !(json["early"] is String) { rest["early"] = nil }
        others = rest.compactMapValues(jsonText)
    }

    var json: [String: Any] {
        var json = others.compactMapValues(jsonValue)
        json["due"] = due.formatted(.iso8601)
        if let recurrence { json["repeat"] = recurrence.rawValue }
        if let early { json["early"] = early.rawValue }
        return json
    }
}

/// Days and clock times of one time zone, always in the Gregorian calendar, whichever calendar the Mac is set to.
struct WallClock {
    private let calendar: Calendar

    init(_ calendar: Calendar) {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        self.calendar = gregorian
    }

    func day(of date: Date) -> Int {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return JulianDay.number(year: parts.year!, month: parts.month!, day: parts.day!)
    }

    /// Seconds on the clock since midnight.
    func time(of date: Date) -> Int {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        return parts.hour! * 3600 + parts.minute! * 60 + parts.second!
    }

    /// `time` may be outside the day: 24 hours is the next midnight. A clock time that is skipped when summer time
    /// starts becomes the time an hour later; one that comes twice is the first of the two.
    func date(day: Int, time: Int) -> Date? {
        let seconds = time %% 86400
        let (year, month, day) = JulianDay.date(day + (time - seconds) / 86400)
        return calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: seconds / 3600, minute: seconds / 60 % 60, second: seconds % 60))
    }
}
