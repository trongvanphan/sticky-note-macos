import Foundation
import StickyCore

/// Dates and repetitions in words. Written by hand, because the system's formatters are stiff in Vietnamese and know no
/// lunar dates. The time of day and the order of day and month follow the region of the Mac when the language is English.
struct ReminderText {
    var now = Date()
    /// Gives the time zone. The dates are always Gregorian.
    var calendar = Calendar.autoupdatingCurrent
    /// 12/26 and "December 26". The parser reads English dates the same way.
    var isMonthFirst = Self.regionIsMonthFirst
    var uses24Hours = Self.regionUses24Hours

    static var regionIsMonthFirst: Bool {
        let order = DateFormatter.dateFormat(fromTemplate: "Md", options: 0, locale: .autoupdatingCurrent) ?? ""
        guard let month = order.firstIndex(of: "M"), let day = order.firstIndex(of: "d") else { return false }
        return month < day
    }
    static var regionUses24Hours: Bool {
        DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .autoupdatingCurrent)?.contains("a") != true
    }

    private var isVietnamese: Bool { Localization.current.isVietnamese }
    private var gregorian: Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian
    }
    private func parts(_ date: Date) -> DateComponents {
        gregorian.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: date)
    }
    /// Midnights between now and the date.
    private func days(until date: Date) -> Int {
        gregorian.dateComponents([.day], from: gregorian.startOfDay(for: now), to: gregorian.startOfDay(for: date)).day ?? 0
    }

    // MARK: Dates

    /// "21:00", or "9:00 PM" where people write it so. Vietnamese always has 24 hours.
    func time(_ date: Date) -> String { time(hour: parts(date).hour!, minute: parts(date).minute!) }

    /// The hour of "tomorrow" in the menus.
    static var nineOClock: String { ReminderText().time(hour: 9, minute: 0) }

    private func time(hour: Int, minute: Int) -> String {
        if isVietnamese || uses24Hours { return String(format: "%02d:%02d", hour, minute) }
        return String(format: "%d:%02d %@", (hour + 11) % 12 + 1, minute, hour < 12 ? "AM" : "PM")
    }

    /// "Saturday, 26 December, 21:00". The year only when it is not this one.
    func full(_ date: Date) -> String { Self.capitalized(fullInSentence(date)) }
    /// For the middle of a sentence: Vietnamese weekdays start small.
    func fullInSentence(_ date: Date) -> String { "\(weekday(date)), \(dayAndMonth(date)), \(time(date))" }

    /// "Wed, 10 February 2027, 09:00".
    func abbreviated(_ date: Date) -> String { "\(shortWeekday(date)), \(dayAndMonth(date)), \(time(date))" }

    /// For places without room for the full date: "Sat 26/12, 21:00".
    func medium(_ date: Date) -> String { "\(shortWeekday(date)) \(numbers(date)), \(time(date))" }

    /// As short as it can be without a doubt: "21:00" today, "Sat 21:00" within a week, else "26/12".
    func short(_ date: Date) -> String {
        switch days(until: date) {
        case 0: time(date)
        case -6...6: "\(shortWeekday(date)) \(time(date))"
        default: numbers(date)
        }
    }

    /// "in 23 hours", or nil when it has passed.
    func distance(to date: Date) -> String? {
        let minutes = Int((date.timeIntervalSince(now) / 60).rounded())
        guard date > now else { return nil }
        if minutes < 1 { return L("in less than a minute") }
        if minutes == 1 { return L("in 1 minute") }
        if minutes < 60 { return String(format: L("in %ld minutes"), minutes) }
        if minutes < 180 {
            let hours = minutes < 120 ? L("in 1 hour") : String(format: L("in %ld hours"), 2)
            if minutes % 60 == 0 { return hours }
            return minutes < 120 ? String(format: L("in 1 hour %ld min"), minutes - 60)
                : String(format: L("in 2 hours %ld min"), minutes - 120)
        }
        if minutes < 1440 { return String(format: L("in %ld hours"), Int((Double(minutes) / 60).rounded())) }
        let days = days(until: date)
        return days <= 1 ? L("tomorrow") : String(format: L("in %ld days"), days)
    }

    private func weekday(_ date: Date) -> String { weekdays[parts(date).weekday! - 1] }
    private func shortWeekday(_ date: Date) -> String { shortWeekdays[parts(date).weekday! - 1] }
    private var weekdays: [String] {
        [L("Sunday"), L("Monday"), L("Tuesday"), L("Wednesday"), L("Thursday"), L("Friday"), L("Saturday")]
    }
    private var shortWeekdays: [String] { [L("Sun"), L("Mon"), L("Tue"), L("Wed"), L("Thu"), L("Fri"), L("Sat")] }
    /// "Monday and Wednesday", "Mon, Wed and Fri": more than two have to be short to fit on a line. 1 is Monday.
    private func list(ofWeekdays days: [Int]) -> String {
        let names = days.map { (days.count > 2 ? shortWeekdays : weekdays)[$0 % 7] }
        return String(format: L("%@ and %@"), names.dropLast().joined(separator: ", "), names.last ?? "")
    }
    private func month(_ month: Int) -> String {
        let names = [L("January"), L("February"), L("March"), L("April"), L("May"), L("June"), L("July"), L("August"),
                     L("September"), L("October"), L("November"), L("December")]
        return names[month - 1]
    }
    private func dayAndMonth(day: Int, month: Int) -> String {
        isMonthFirst && !isVietnamese ? "\(self.month(month)) \(day)" : "\(day) \(self.month(month))"
    }
    private func dayAndMonth(_ date: Date) -> String {
        let date = parts(date)
        let text = dayAndMonth(day: date.day!, month: date.month!)
        if date.year == parts(now).year { return text }
        return text + (isMonthFirst || isVietnamese ? ", " : " ") + String(date.year!)
    }
    private func numbers(_ date: Date) -> String {
        let date = parts(date)
        let text = isMonthFirst && !isVietnamese ? "\(date.month!)/\(date.day!)" : "\(date.day!)/\(date.month!)"
        return abs(date.year! - parts(now).year!) <= 1 ? text : text + "/\(date.year!)"
    }

    private static func capitalized(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    // MARK: The moon

    /// "rằm tháng Chạp", "15th of the 12th lunar month".
    func lunar(_ date: Date) -> String {
        let lunar = LunarCalendar.lunar(date, calendar: calendar)
        let format = lunar.isLeapMonth ? L("%@ of the leap %@ lunar month") : L("%@ of the %@ lunar month")
        return String(format: format, lunarDay(lunar.day), lunarMonth(lunar.month, isLeap: lunar.isLeapMonth))
    }

    /// "Friday, 16 April", and in Vietnamese the lunar day as well: there people live by both.
    func day(_ date: Date) -> String {
        let day = Self.capitalized("\(weekday(date)), \(dayAndMonth(date))")
        return isVietnamese ? "\(day) · \(lunar(date))" : day
    }

    /// The time on a card under a heading: what the heading does not say already.
    func upcoming(_ date: Date, in part: UpcomingPart, isLunar: Bool) -> String {
        switch part {
        case .today, .tomorrow: return time(date)
        case .due, .week, .later:
            return [medium(date), lunar(date, in: part, isLunar: isLunar)].compactMap(\.self).joined(separator: " · ")
        }
    }
    /// For VoiceOver, which does not read the heading with the card.
    func upcomingInFull(_ date: Date, in part: UpcomingPart, isLunar: Bool) -> String {
        [full(date), lunar(date, in: part, isLunar: isLunar)].compactMap(\.self).joined(separator: ", ")
    }
    private func lunar(_ date: Date, in part: UpcomingPart, isLunar: Bool) -> String? {
        guard ![.today, .tomorrow].contains(part), isLunar || isVietnamese && part == .later else { return nil }
        let lunar = LunarCalendar.lunar(date, calendar: calendar)
        return String(format: L("lunar %@"), "\(lunar.day)/\(lunar.month)")
    }

    /// Vietnamese has words of its own for these days and months; in English a number has to do.
    private func lunarDay(_ day: Int) -> String {
        guard isVietnamese else { return ordinal(day) }
        return day == 15 ? "rằm" : day <= 10 ? "mùng \(day)" : "ngày \(day)"
    }
    private func lunarMonth(_ month: Int, isLeap: Bool = false) -> String {
        guard isVietnamese else { return ordinal(month) }
        // "Giêng" and "Chạp" are only ever lunar, so nothing more has to be said.
        switch month {
        case 1 where !isLeap: return "tháng Giêng"
        case 12 where !isLeap: return "tháng Chạp"
        default: return isLeap ? "tháng \(month)" : "tháng \(month) âm lịch"
        }
    }

    private func ordinal(_ number: Int) -> String {
        guard !isVietnamese else { return "\(number)" }
        let ending = (11...13).contains(number % 100) ? "th" : [1: "st", 2: "nd", 3: "rd"][number % 10] ?? "th"
        return "\(number)\(ending)"
    }

    // MARK: Repetition

    /// "Every Monday". `due` tells the weekday, which the recurrence does not hold.
    func repetition(_ recurrence: Recurrence, due: Date) -> String {
        let text = switch recurrence {
        case .daily: L("Every day")
        case .everyDays(2): L("Every other day")
        case .everyDays(let days): String(format: L("Every %ld days"), days)
        case .weekdays: L("Every weekday, Monday to Friday")
        case .weekly(1): String(format: L("Every %@"), weekday(due))
        case .weekly(2): String(format: L("Every other %@"), weekday(due))
        case .weekly(let weeks): String(format: L("Every %ld weeks on %@"), weeks, weekday(due))
        case .weeklyOn(let days): String(format: L("Every %@"), list(ofWeekdays: days))
        case .monthly(31): L("Every month on the last day")
        case .monthly(let day): String(format: L("Every month on the %@"), ordinal(day))
        case .yearly(let day, let month): String(format: L("Every year on %@"), dayAndMonth(day: day, month: month))
        case .lunarMonthly(15): L("Every lunar month at full moon")
        case .lunarMonthly(let day): String(format: L("Every lunar month on the %@"), lunarDay(day))
        case .lunarYearly(let day, let month):
            String(format: L("Every year on the %@ of the %@ lunar month"), lunarDay(day), lunarMonth(month))
        }
        return Self.capitalized(text)
    }

    /// "Also 3 days before".
    func early(_ early: EarlyNotice) -> String { String(format: L("Also %@"), before(early)) }

    /// "3 days before".
    func before(_ early: EarlyNotice) -> String {
        switch early {
        case .minutes(1): L("1 minute before")
        case .minutes(60): L("1 hour before")
        case .minutes(let count) where count % 60 == 0: String(format: L("%ld hours before"), count / 60)
        case .minutes(let count): String(format: L("%ld minutes before"), count)
        case .days(1): L("1 day before")
        case .days(let count): String(format: L("%ld days before"), count)
        }
    }
}
