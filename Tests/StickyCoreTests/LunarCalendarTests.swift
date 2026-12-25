import Foundation
import Testing
@testable import StickyCore

/// First day of the Vietnamese new year. 2020 to 2035 compared with the table in Wikipedia's article "Tết", and all of
/// them with `Calendar(identifier: .vietnamese)` of macOS 27.
@Test(arguments: [
    (2000, 2, 5), (2001, 1, 24), (2002, 2, 12), (2003, 2, 1), (2004, 1, 22), (2005, 2, 9), (2006, 1, 29), (2007, 2, 17),
    (2008, 2, 7), (2009, 1, 26), (2010, 2, 14), (2011, 2, 3), (2012, 1, 23), (2013, 2, 10), (2014, 1, 31), (2015, 2, 19),
    (2016, 2, 8), (2017, 1, 28), (2018, 2, 16), (2019, 2, 5), (2020, 1, 25), (2021, 2, 12), (2022, 2, 1), (2023, 1, 22),
    (2024, 2, 10), (2025, 1, 29), (2026, 2, 17), (2027, 2, 6), (2028, 1, 26), (2029, 2, 13), (2030, 2, 2), (2031, 1, 23),
    (2032, 2, 11), (2033, 1, 31), (2034, 2, 19), (2035, 2, 8),
])
func tet(year: Int, month: Int, day: Int) {
    #expect(LunarCalendar.lunar(year: year, month: month, day: day) == LunarDate(day: 1, month: 1, year: year))
    let solar = LunarCalendar.solar(LunarDate(day: 1, month: 1, year: year))
    #expect(solar.map { [$0.year, $0.month, $0.day] } == [year, month, day])
}

@Test func leapMonths() {
    let leaps = (2015...2035).compactMap { year in
        (1...12).first { LunarCalendar.solar(LunarDate(day: 1, month: $0, year: year, isLeapMonth: true)) != nil }.map { [year, $0] }
    }
    #expect(leaps == [[2017, 6], [2020, 4], [2023, 2], [2025, 6], [2028, 5], [2031, 3], [2033, 11]])
    // The leap month starts the day after the month it repeats.
    #expect(LunarCalendar.lunar(year: 2020, month: 5, day: 23) == LunarDate(day: 1, month: 4, year: 2020, isLeapMonth: true))
    #expect(LunarCalendar.lunar(year: 2025, month: 7, day: 25) == LunarDate(day: 1, month: 6, year: 2025, isLeapMonth: true))
}

/// Hanoi is an hour behind Beijing, so now and then a new moon or the solstice falls on the day before.
@Test func yearsInWhichVietnamAndChinaDiffer() {
    // China: 20 February 1985, 18 February 2007, 3 February 2030.
    #expect(LunarCalendar.lunar(year: 1985, month: 1, day: 21) == LunarDate(day: 1, month: 1, year: 1985))
    #expect(LunarCalendar.lunar(year: 1985, month: 2, day: 20) == LunarDate(day: 1, month: 2, year: 1985))
    #expect(LunarCalendar.lunar(year: 1985, month: 3, day: 21) == LunarDate(day: 1, month: 2, year: 1985, isLeapMonth: true))
    #expect(LunarCalendar.lunar(year: 1985, month: 4, day: 20) == LunarDate(day: 1, month: 3, year: 1985))
    #expect(LunarCalendar.lunar(year: 2007, month: 2, day: 18) == LunarDate(day: 2, month: 1, year: 2007))
    #expect(LunarCalendar.lunar(year: 2030, month: 2, day: 3) == LunarDate(day: 2, month: 1, year: 2030))
}

@Test func knownDays() {
    // The Hùng Kings' day, 10/3, a public holiday.
    #expect(LunarCalendar.solar(LunarDate(day: 10, month: 3, year: 2025)).map { [$0.year, $0.month, $0.day] } == [2025, 4, 7])
    #expect(LunarCalendar.solar(LunarDate(day: 10, month: 3, year: 2026)).map { [$0.year, $0.month, $0.day] } == [2026, 4, 26])
    // Mid-autumn.
    #expect(LunarCalendar.lunar(year: 2025, month: 10, day: 6) == LunarDate(day: 15, month: 8, year: 2025))
}

@Test(arguments: [
    LunarDate(day: 30, month: 12, year: 2026), // 29 days
    LunarDate(day: 0, month: 1, year: 2026), LunarDate(day: 31, month: 1, year: 2026),
    LunarDate(day: 1, month: 13, year: 2026), LunarDate(day: 1, month: 0, year: 2026),
    LunarDate(day: 1, month: 4, year: 2026, isLeapMonth: true),
])
func noSuchDay(_ date: LunarDate) {
    #expect(LunarCalendar.solar(date) == nil)
}

@Test func everyDayComesBack() {
    var previous = LunarCalendar.lunar(JulianDay.number(year: 1949, month: 12, day: 31))
    for number in JulianDay.number(year: 1950, month: 1, day: 1)...JulianDay.number(year: 2100, month: 12, day: 31) {
        let (year, month, day) = JulianDay.date(number)
        let lunar = LunarCalendar.lunar(year: year, month: month, day: day)
        let solar = LunarCalendar.solar(lunar)
        guard let solar, solar == (year, month, day) else {
            Issue.record("\(year)-\(month)-\(day) → \(lunar) → \(String(describing: solar))")
            return
        }
        // Days follow each other; a month has 29 or 30.
        guard lunar.day == previous.day + 1 && lunar.month == previous.month || lunar.day == 1 && previous.day >= 29 else {
            Issue.record("\(previous) is followed by \(lunar)")
            return
        }
        previous = lunar
    }
}

@Test func gregorianDays() {
    #expect(JulianDay.number(year: 2000, month: 1, day: 1) == 2_451_545)
    #expect(JulianDay.weekday(JulianDay.number(year: 2026, month: 12, day: 25)) == 4)
    #expect(JulianDay.length(ofMonth: 2, year: 2100) == 28)
    #expect(JulianDay.length(ofMonth: 2, year: 2000) == 29)
}
