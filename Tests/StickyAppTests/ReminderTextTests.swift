import Foundation
import StickyCore
import Testing
@testable import StickyApp

extension Localization {
    /// The strings of the repository: a test process has no bundle with them.
    static let vietnamese = Localization(bundle: Bundle(url: URL(fileURLWithPath: #filePath)
        .appendingPathComponent("../../../Resources/vi.lproj").standardizedFileURL)!, isVietnamese: true)
    static let english = Localization(bundle: .main, isVietnamese: false)
}

func inVietnamese<T>(_ body: () throws -> T) rethrows -> T { try Localization.$current.withValue(.vietnamese, operation: body) }

let hanoi: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
    return calendar
}()
/// "2026-12-26 21:00", in Vietnam.
func at(_ text: String) -> Date {
    try! Date(text.replacingOccurrences(of: " ", with: "T") + (text.count > 16 ? "" : ":00") + "+07:00", strategy: .iso8601)
}

/// Friday 25 December 2026, 22:00.
@Suite struct ReminderTextTests {
    private let text = ReminderText(now: at("2026-12-25 22:00"), calendar: hanoi, isMonthFirst: false, uses24Hours: true)
    private let american = ReminderText(now: at("2026-12-25 22:00"), calendar: hanoi, isMonthFirst: true, uses24Hours: false)

    @Test(arguments: [
        ("2026-12-26 21:00", "Thứ Bảy, 26 tháng 12, 21:00", "Saturday, 26 December, 21:00", "Saturday, December 26, 9:00 PM"),
        ("2026-12-27 00:05", "Chủ Nhật, 27 tháng 12, 00:05", "Sunday, 27 December, 00:05", "Sunday, December 27, 12:05 AM"),
        ("2027-02-10 12:00", "Thứ Tư, 10 tháng 2, 2027, 12:00", "Wednesday, 10 February 2027, 12:00", "Wednesday, February 10, 2027, 12:00 PM"),
    ])
    func theFullDate(date: String, vietnamese: String, english: String, us: String) {
        #expect(inVietnamese { text.full(at(date)) } == vietnamese)
        #expect(text.full(at(date)) == english)
        #expect(american.full(at(date)) == us)
        // A Vietnamese text on a Mac set to the United States.
        #expect(inVietnamese { american.full(at(date)) } == vietnamese)
    }

    @Test(arguments: [
        ("2026-12-25 23:00", "23:00", "23:00", "11:00 PM"),
        ("2026-12-25 08:00", "08:00", "08:00", "8:00 AM"),
        ("2026-12-26 21:00", "T7 21:00", "Sat 21:00", "Sat 9:00 PM"),
        ("2026-12-27 21:00", "CN 21:00", "Sun 21:00", "Sun 9:00 PM"),
        ("2026-12-24 21:00", "T5 21:00", "Thu 21:00", "Thu 9:00 PM"),
        ("2027-01-01 09:00", "1/1", "1/1", "1/1"),
        ("2026-12-15 09:00", "15/12", "15/12", "12/15"),
        ("2028-02-10 09:00", "10/2/2028", "10/2/2028", "2/10/2028"),
    ])
    func theShortDate(date: String, vietnamese: String, english: String, us: String) {
        #expect(inVietnamese { text.short(at(date)) } == vietnamese)
        #expect(text.short(at(date)) == english)
        #expect(american.short(at(date)) == us)
    }

    @Test func theMediumDate() {
        #expect(inVietnamese { text.medium(at("2026-12-30 14:00")) } == "T4 30/12, 14:00")
        #expect(text.abbreviated(at("2027-02-10 09:00")) == "Wed, 10 February 2027, 09:00")
        #expect(inVietnamese { text.abbreviated(at("2026-12-30 14:00")) } == "T4, 30 tháng 12, 14:00")
        #expect(american.medium(at("2026-12-30 14:00")) == "Wed 12/30, 2:00 PM")
    }

    @Test(arguments: [
        ("2026-12-25 22:00:20", "chưa đầy 1 phút nữa", "in less than a minute"),
        ("2026-12-25 22:01", "1 phút nữa", "in 1 minute"),
        ("2026-12-25 22:14:50", "15 phút nữa", "in 15 minutes"),
        ("2026-12-25 22:59:40", "1 tiếng nữa", "in 1 hour"),
        ("2026-12-25 23:30", "1 tiếng 30 phút nữa", "in 1 hour 30 min"),
        ("2026-12-26 00:00", "2 tiếng nữa", "in 2 hours"),
        ("2026-12-26 00:15", "2 tiếng 15 phút nữa", "in 2 hours 15 min"),
        ("2026-12-26 21:00", "23 tiếng nữa", "in 23 hours"),
        ("2026-12-26 23:00", "ngày mai", "tomorrow"),
        ("2026-12-27 09:00", "2 ngày nữa", "in 2 days"),
        ("2027-02-10 09:00", "47 ngày nữa", "in 47 days"),
    ])
    func howFarAway(date: String, vietnamese: String, english: String) {
        #expect(inVietnamese { text.distance(to: at(date)) } == vietnamese)
        #expect(text.distance(to: at(date)) == english)
    }

    @Test func thePastIsNotFarAway() { #expect(text.distance(to: at("2026-12-25 21:00")) == nil) }

    @Test(arguments: [
        ("2027-01-22 09:00", "rằm tháng Chạp", "15th of the 12th lunar month"),
        ("2027-02-10 09:00", "mùng 5 tháng Giêng", "5th of the 1st lunar month"),
        ("2027-04-16 09:00", "mùng 10 tháng 3 âm lịch", "10th of the 3rd lunar month"),
        ("2027-02-05 20:00", "ngày 29 tháng Chạp", "29th of the 12th lunar month"),
        // 2025 had two sixth months.
        ("2025-08-01 09:00", "mùng 8 tháng 6 nhuận âm lịch", "8th of the leap 6th lunar month"),
    ])
    func theLunarDate(date: String, vietnamese: String, english: String) {
        #expect(inVietnamese { text.lunar(at(date)) } == vietnamese)
        #expect(text.lunar(at(date)) == english)
    }

    @Test(arguments: [
        (Recurrence.daily, "Hàng ngày", "Every day"),
        (.weekdays, "Thứ Hai đến thứ Sáu hàng tuần", "Every weekday, Monday to Friday"),
        (.weekly(interval: 1), "Mỗi thứ Hai", "Every Monday"),
        (.weekly(interval: 2), "Hai tuần một lần, vào thứ Hai", "Every other Monday"),
        (.weekly(interval: 3), "3 tuần một lần, vào thứ Hai", "Every 3 weeks on Monday"),
        (.weeklyOn([1, 3]), "Mỗi thứ Hai và thứ Tư", "Every Monday and Wednesday"),
        (.weeklyOn([2, 7]), "Mỗi thứ Ba và Chủ Nhật", "Every Tuesday and Sunday"),
        (.weeklyOn([1, 3, 5]), "Mỗi T2, T4 và T6", "Every Mon, Wed and Fri"),
        (.monthly(day: 5), "Ngày 5 hàng tháng", "Every month on the 5th"),
        (.monthly(day: 22), "Ngày 22 hàng tháng", "Every month on the 22nd"),
        (.monthly(day: 31), "Ngày cuối cùng của mỗi tháng", "Every month on the last day"),
        (.yearly(day: 20, month: 12), "Ngày 20 tháng 12 hàng năm", "Every year on 20 December"),
        (.lunarMonthly(day: 1), "Mùng 1 âm lịch hàng tháng", "Every lunar month on the 1st"),
        (.lunarMonthly(day: 15), "Rằm hàng tháng", "Every lunar month at full moon"),
        (.lunarYearly(day: 10, month: 3), "Mùng 10 tháng 3 âm lịch hàng năm", "Every year on the 10th of the 3rd lunar month"),
        (.lunarYearly(day: 23, month: 12), "Ngày 23 tháng Chạp hàng năm", "Every year on the 23rd of the 12th lunar month"),
    ])
    func howItRepeats(recurrence: Recurrence, vietnamese: String, english: String) {
        #expect(inVietnamese { text.repetition(recurrence, due: at("2026-12-28 09:00")) } == vietnamese)
        #expect(text.repetition(recurrence, due: at("2026-12-28 09:00")) == english)
    }

    @Test func sundayInEveryLanguage() {
        #expect(inVietnamese { text.repetition(.weekly(interval: 1), due: at("2026-12-27 09:00")) } == "Mỗi Chủ Nhật")
        #expect(text.repetition(.weekly(interval: 1), due: at("2026-12-27 09:00")) == "Every Sunday")
    }
}
