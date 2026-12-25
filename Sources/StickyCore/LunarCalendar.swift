import Foundation

/// A day of the Vietnamese lunar calendar.
public struct LunarDate: Equatable, Sendable {
    public var day, month, year: Int
    public var isLeapMonth: Bool
    public init(day: Int, month: Int, year: Int, isLeapMonth: Bool = false) {
        self.day = day
        self.month = month
        self.year = year
        self.isLeapMonth = isLeapMonth
    }
}

/// The Vietnamese lunar calendar, computed from the moon and the sun as seen at UTC+7.
///
/// A month starts on the day of the new moon. Month 11 contains the winter solstice. When 13 months lie between two
/// months 11, the first of them in which the sun enters no new sign (30°) is a leap month. The series are the usual
/// short ones of Jean Meeus, "Astronomical Algorithms"; they are good to a few minutes over the years we care about.
public enum LunarCalendar {
    /// Vietnamese lunar date (UTC+7 astronomy) of a Gregorian day.
    public static func lunar(year: Int, month: Int, day: Int) -> LunarDate {
        lunar(JulianDay.number(year: year, month: month, day: day))
    }

    /// nil when that lunar day does not exist.
    public static func solar(_ date: LunarDate) -> (year: Int, month: Int, day: Int)? {
        guard let month = self.month(date.month, leap: date.isLeapMonth, year: date.year),
              (1...month.length).contains(date.day) else { return nil }
        return JulianDay.date(month.start + date.day - 1)
    }

    // MARK: For the rest of StickyCore, in Julian day numbers

    struct Month {
        var start, length, number, year: Int
        var isLeap: Bool
    }

    static func lunar(_ day: Int) -> LunarDate {
        let month = month(containing: day)
        return LunarDate(day: day - month.start + 1, month: month.number, year: month.year, isLeapMonth: month.isLeap)
    }

    static func month(containing day: Int) -> Month {
        let year = JulianDay.date(day).year
        let months = monthsFromNovember(of: day >= startOfNovember(year) ? year : year - 1)
        return months.last { $0.start <= day }!
    }

    /// The month that contains `day` and those after it, leap months included.
    static func months(from day: Int, count: Int) -> [Month] {
        var months = [month(containing: day)]
        while months.count < count { months.append(month(containing: months.last!.start + months.last!.length)) }
        return months
    }

    static func month(_ number: Int, leap: Bool, year: Int) -> Month? {
        monthsFromNovember(of: number >= 11 ? year : year - 1).first { $0.number == number && $0.isLeap == leap }
    }

    /// The day of a date that comes back every lunar year. Day 30 falls on day 29 of a short month. The leap month is
    /// not used: the month it repeats is always there.
    static func yearlyDay(_ day: Int, month: Int, year: Int) -> Int? {
        self.month(month, leap: false, year: year).map { $0.start + min(max(day, 1), $0.length) - 1 }
    }

    // MARK: Months

    /// The 12 or 13 months from month 11 of a lunar year up to the next month 11.
    private static func monthsFromNovember(of year: Int) -> [Month] {
        let first = moonNumber(near: startOfNovember(year)), end = startOfNovember(year + 1)
        var starts: [Int] = []
        var moon = first
        while true {
            let start = newMoon(moon)
            starts.append(start)
            if start >= end { break }
            moon += 1
        }
        let count = starts.count - 1
        var leap: Int?
        if count == 13 {
            let signs = starts.map(sunSign)
            leap = (1..<count).first { signs[$0] == signs[$0 + 1] }
        }
        return (0..<count).map { index in
            let isLeap = index == leap
            let position = index - (leap.map { index >= $0 ? 1 : 0 } ?? 0)
            let number = (position + 10) % 12 + 1
            return Month(start: starts[index], length: starts[index + 1] - starts[index], number: number,
                         year: number >= 11 ? year : year + 1, isLeap: isLeap)
        }
    }

    /// First day of month 11: the last new moon on or before the winter solstice.
    private static func startOfNovember(_ year: Int) -> Int {
        let lastDay = JulianDay.number(year: year, month: 12, day: 31)
        let moon = Int((Double(lastDay - 2_415_021) / synodicMonth).rounded(.down))
        let start = newMoon(moon)
        return sunSign(start) >= 9 ? newMoon(moon - 1) : start
    }

    // MARK: Astronomy

    private static let synodicMonth = 29.530588853
    private static let utcOffset = 7.0 / 24

    /// Number of the new moon, counted from January 1900, that falls on `day`.
    private static func moonNumber(near day: Int) -> Int {
        Int(((Double(day) - 2_415_021.077) / synodicMonth).rounded())
    }

    /// The day at UTC+7 on which new moon number `k` falls.
    private static func newMoon(_ k: Int) -> Int {
        let k = Double(k), t = k / 1236.85, t2 = t * t, t3 = t2 * t
        let mean = 2_415_020.75933 + 29.53058868 * k + 0.0001178 * t2 - 0.000000155 * t3
            + 0.00033 * sine(166.56 + 132.87 * t - 0.009173 * t2)
        let sun = 359.2242 + 29.10535608 * k - 0.0000333 * t2 - 0.00000347 * t3
        let moon = 306.0253 + 385.81691806 * k + 0.0107306 * t2 + 0.00001236 * t3
        let node = 21.2964 + 390.67050646 * k - 0.0016528 * t2 - 0.00000239 * t3
        var shift = (0.1734 - 0.000393 * t) * sine(sun) + 0.0021 * sine(2 * sun)
        shift += -0.4068 * sine(moon) + 0.0161 * sine(2 * moon) - 0.0004 * sine(3 * moon)
        shift += 0.0104 * sine(2 * node) - 0.0051 * sine(sun + moon) - 0.0074 * sine(sun - moon)
        shift += 0.0004 * sine(2 * node + sun) - 0.0004 * sine(2 * node - sun) - 0.0006 * sine(2 * node + moon)
        shift += 0.0010 * sine(2 * node - moon) + 0.0005 * sine(2 * moon + sun)
        // Earth turns a little unevenly: from dynamical time to clock time.
        let clock = -0.000278 + 0.000265 * t + 0.000262 * t2
        return Int((mean + shift - clock + 0.5 + utcOffset).rounded(.down))
    }

    /// The 30° sign (0 to 11, 0 from the spring equinox, 9 from the winter solstice) the sun is in when `day` starts.
    private static func sunSign(_ day: Int) -> Int {
        let t = (Double(day) - 2_451_545.5 - utcOffset) / 36525, t2 = t * t
        let anomaly = 357.52910 + 35999.05030 * t - 0.0001559 * t2 - 0.00000048 * t2 * t
        var longitude = 280.46645 + 36000.76983 * t + 0.0003032 * t2
        longitude += (1.914600 - 0.004817 * t - 0.000014 * t2) * sine(anomaly)
        longitude += (0.019993 - 0.000101 * t) * sine(2 * anomaly) + 0.000290 * sine(3 * anomaly)
        longitude -= 0.00569 + 0.00478 * sine(125.04 - 1934.136 * t)
        return Int((longitude / 30).rounded(.down)) %% 12
    }

    private static func sine(_ degrees: Double) -> Double { sin(degrees * .pi / 180) }
}

/// Gregorian days as whole numbers, so that adding days is adding.
enum JulianDay {
    static func number(year: Int, month: Int, day: Int) -> Int {
        let a = (14 - month) / 12, y = year + 4800 - a, m = month + 12 * a - 3
        return day + (153 * m + 2) / 5 + 365 * y + y / 4 - y / 100 + y / 400 - 32045
    }

    static func date(_ number: Int) -> (year: Int, month: Int, day: Int) {
        let a = number + 32044, b = (4 * a + 3) / 146_097, c = a - 146_097 * b / 4
        let d = (4 * c + 3) / 1461, e = c - 1461 * d / 4, m = (5 * e + 2) / 153
        return (100 * b + d - 4800 + m / 10, m + 3 - 12 * (m / 10), e - (153 * m + 2) / 5 + 1)
    }

    /// 0 is Monday.
    static func weekday(_ number: Int) -> Int { number %% 7 }

    static func length(ofMonth month: Int, year: Int) -> Int {
        switch month {
        case 2: year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400)) ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    /// The day in that month, or its last day when the month is shorter. Months outside 1...12 run into other years.
    static func clamped(year: Int, month: Int, day: Int) -> Int {
        let index = year * 12 + month - 1, year = (index - index %% 12) / 12, month = index %% 12 + 1
        return number(year: year, month: month, day: min(max(day, 1), length(ofMonth: month, year: year)))
    }
}

infix operator %%: MultiplicationPrecedence
/// The remainder that is never negative.
func %% (value: Int, modulus: Int) -> Int { ((value % modulus) + modulus) % modulus }
