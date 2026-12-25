import Foundation

/// The times that are offered without typing. Clock times are those of the calendar's time zone.
public struct ReminderTimes: Sendable {
    private let now: Date
    private let clock: WallClock

    public init(now: Date, calendar: Calendar) {
        self.now = now
        clock = WallClock(calendar)
    }

    private func day(_ days: Int, hour: Int) -> Date? { clock.date(day: clock.day(of: now) + days, time: hour * 3600) }

    public var inTenMinutes: Date { now.addingTimeInterval(600) }
    public var inOneHour: Date { now.addingTimeInterval(3600) }
    /// 20:00, only before it.
    public var thisEvening: Date? { day(0, hour: 20).flatMap { $0 > now ? $0 : nil } }
    public var tomorrow: Date? { day(1, hour: 9) }
    /// Not on Sunday, when it is the same as tomorrow.
    public var nextMonday: Date? {
        let days = 7 - JulianDay.weekday(clock.day(of: now))
        return days == 1 ? nil : day(days, hour: 9)
    }
}

extension LunarCalendar {
    /// The lunar date of the calendar's day at `date`.
    public static func lunar(_ date: Date, calendar: Calendar) -> LunarDate { lunar(WallClock(calendar).day(of: date)) }
}
