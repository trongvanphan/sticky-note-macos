import Foundation
import Testing
@testable import StickyCore

/// Friday 2026-12-25 22:00 in Asia/Ho_Chi_Minh, where context/04-data/reminder-phrases.md stands.
private let friday = "2026-12-25 22:00"

private func calendar(_ zone: String = "Asia/Ho_Chi_Minh") -> Calendar {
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

private func parse(
    _ text: String, at now: String = friday, zone: String = "Asia/Ho_Chi_Minh", monthFirst: Bool = false
) -> ReminderMatch? {
    ReminderParser.parse(text, now: formatter(zone).date(from: now)!, calendar: calendar(zone), monthFirst: monthFirst)
}

/// "2026-12-26 21:00 | alternative | past | lunar | recurrence", without the parts that do not hold; "nil" for no match.
private func describe(_ match: ReminderMatch?, zone: String = "Asia/Ho_Chi_Minh") -> String {
    guard let match else { return "nil" }
    let dates = formatter(zone)
    var parts = [dates.string(from: match.reminder.due)]
    if let alternative = match.alternative { parts.append("or " + dates.string(from: alternative)) }
    if match.isPast { parts.append("past") }
    if match.isLunar { parts.append("lunar") }
    if let recurrence = match.reminder.recurrence { parts.append(recurrence.rawValue) }
    if let early = match.reminder.early { parts.append(early.rawValue + " before") }
    return parts.joined(separator: " | ")
}

private func understood(_ text: String) -> String? {
    parse(text).map { (text as NSString).substring(with: $0.range) }
}

// MARK: - The table

/// The rows of reminder-phrases.md. Where a row is marked ⚠ without naming the other reading, the alternative is the one
/// the same rule gives in a row that does name it.
@Test(arguments: [
    (1, "nhắc tôi 9h tối mai", "2026-12-26 21:00"),
    (2, "21h mai họp", "2026-12-26 21:00"),
    (3, "9 giờ rưỡi tối mai", "2026-12-26 21:30"),
    (4, "9h30 sáng mai", "2026-12-26 09:30"),
    (5, "9g30 sáng mai", "2026-12-26 09:30"),
    (6, "9h kém 15 tối mai", "2026-12-26 20:45"),
    (7, "tối mai gọi mẹ", "2026-12-26 20:00"),
    (8, "sáng mai", "2026-12-26 09:00"),
    (9, "trưa mai", "2026-12-26 12:00"),
    (10, "3h chiều mai", "2026-12-26 15:00"),
    (11, "mai 9h", "2026-12-26 09:00 | or 2026-12-26 21:00"),
    (12, "9h30", "2026-12-26 09:30 | or 2026-12-26 21:30"),
    (13, "21h", "2026-12-26 21:00"),
    (14, "11h", "2026-12-26 11:00 | or 2026-12-25 23:00"),
    (15, "3h họp", "2026-12-26 15:00 | or 2026-12-26 03:00"),
    (16, "15p nữa", "2026-12-25 22:15"),
    (17, "nửa tiếng nữa", "2026-12-25 22:30"),
    (18, "1 tiếng rưỡi nữa", "2026-12-25 23:30"),
    (19, "2h nữa", "2026-12-26 00:00"),
    (20, "tối nay", "2026-12-25 20:00 | or 2026-12-25 23:00 | past"),
    (21, "9h tối nay", "2026-12-25 21:00 | or 2026-12-26 21:00 | past"),
    (22, "12h đêm nay", "2026-12-26 00:00"),
    (23, "1h sáng mai", "2026-12-26 01:00"),
    (24, "ngày kia", "2026-12-27 09:00"),
    (25, "mốt", "2026-12-27 09:00"),
    (26, "3 ngày nữa", "2026-12-28 09:00 | or 2026-12-28 22:00"),
    (27, "1 tuần nữa", "2027-01-01 09:00 | or 2027-01-01 22:00"),
    (28, "thứ hai 9h", "2026-12-28 09:00"),
    (29, "thứ hai tuần sau", "2026-12-28 09:00 | or 2027-01-04 09:00"),
    (30, "thứ 2 tuần sau nữa", "2027-01-04 09:00"),
    (31, "thứ 6", "2027-01-01 09:00"),
    (32, "thứ 6 tuần này", "2026-12-25 09:00 | or 2027-01-01 09:00 | past"),
    (33, "chiều T7", "2026-12-26 15:00"),
    (34, "CN 8h sáng", "2026-12-27 08:00"),
    (35, "tối thứ 4", "2026-12-30 20:00"),
    (36, "cuối tuần", "2026-12-26 09:00 | or 2026-12-27 09:00"),
    (37, "cuối tuần sau", "2027-01-02 09:00"),
    (38, "đầu tuần sau", "2026-12-28 09:00"),
    (39, "cuối tháng", "2026-12-31 09:00"),
    (40, "đầu tháng sau", "2027-01-01 09:00"),
    (41, "ngày 5", "2027-01-05 09:00"),
    (42, "mùng 5", "2027-01-05 09:00 | or 2027-01-12 09:00"),
    (43, "mùng 5 Tết", "2027-02-10 09:00 | lunar"),
    (44, "rằm này", "2027-01-22 09:00 | lunar"),
    (45, "30/12 lúc 14h", "2026-12-30 14:00"),
    (46, "5/1 9h", "2027-01-05 09:00"),
    (47, "ngày 20/12", "2026-12-20 09:00 | or 2027-12-20 09:00 | past"),
    (48, "giao thừa", "2027-02-05 20:00 | or 2026-12-31 20:00 | lunar"),
    (49, "mỗi sáng thứ 2", "2026-12-28 09:00 | weekly"),
    (50, "hàng ngày 8h sáng", "2026-12-26 08:00 | daily"),
    (51, "ngày 5 hàng tháng", "2027-01-05 09:00 | monthly:5"),
    (52, "mùng 1 âm hàng tháng", "2027-01-08 09:00 | lunar | lunar-monthly:1"),
    (53, "nhac toi 9h toi mai", "2026-12-26 21:00"),
    (54, "9h gọi chị Mai", "2026-12-26 09:00 | or 2026-12-26 21:00"),
    (55, "8h–9h sáng mai họp", "2026-12-26 08:00"),
])
func vietnameseRow(row: Int, phrase: String, expected: String) {
    #expect(describe(parse(phrase)) == expected, "row \(row): \(phrase)")
}

@Test(arguments: [
    (1, "remind me at 9pm tomorrow", "2026-12-26 21:00"),
    (2, "tomorrow at 9", "2026-12-26 09:00 | or 2026-12-26 21:00"),
    (3, "tomorrow 9:30am", "2026-12-26 09:30"),
    (4, "half past nine tomorrow", "2026-12-26 09:30 | or 2026-12-26 21:30"),
    (5, "quarter to 9 tomorrow night", "2026-12-26 20:45"),
    (6, "tomorrow morning", "2026-12-26 09:00"),
    (7, "tomorrow noon", "2026-12-26 12:00"),
    (8, "tomorrow afternoon", "2026-12-26 15:00"),
    // Rule 3 has night at 23:00; the rows 9 and 19 have English "night" at 20:00. The rows win.
    (9, "tomorrow night", "2026-12-26 20:00"),
    (10, "at 9", "2026-12-26 09:00"),
    (11, "at 11", "2026-12-25 23:00 | or 2026-12-26 11:00"),
    // Rule 4 would have the next time the clock shows 3, which is 03:00. The row wins.
    (12, "at 3", "2026-12-26 15:00 | or 2026-12-26 03:00"),
    (13, "21:00", "2026-12-26 21:00"),
    (14, "in 15 minutes", "2026-12-25 22:15"),
    (15, "in 15m", "2026-12-25 22:15"),
    (16, "in half an hour", "2026-12-25 22:30"),
    (17, "in an hour and a half", "2026-12-25 23:30"),
    (18, "in 2h", "2026-12-26 00:00"),
    (19, "tonight", "2026-12-25 20:00 | or 2026-12-25 23:00 | past"),
    (20, "tonight at 9", "2026-12-25 21:00 | or 2026-12-26 21:00 | past"),
    (21, "midnight", "2026-12-26 00:00"),
    (22, "tomorrow at midnight", "2026-12-27 00:00 | or 2026-12-26 00:00"),
    (23, "day after tomorrow", "2026-12-27 09:00"),
    (24, "in 3 days", "2026-12-28 09:00 | or 2026-12-28 22:00"),
    (25, "in a week", "2027-01-01 09:00 | or 2027-01-01 22:00"),
    (26, "Monday 9am", "2026-12-28 09:00"),
    (27, "next Monday", "2026-12-28 09:00 | or 2027-01-04 09:00"),
    (28, "Monday after next", "2027-01-04 09:00"),
    (29, "Friday", "2027-01-01 09:00"),
    (30, "this Friday", "2026-12-25 09:00 | or 2027-01-01 09:00 | past"),
    (31, "next Friday", "2027-01-01 09:00"),
    (32, "next Sunday", "2027-01-03 09:00 | or 2026-12-27 09:00"),
    (33, "Wed evening", "2026-12-30 20:00"),
    (34, "this weekend", "2026-12-26 09:00 | or 2026-12-27 09:00"),
    (35, "next weekend", "2027-01-02 09:00"),
    (36, "early next week", "2026-12-28 09:00"),
    (37, "next week", "2026-12-28 09:00"),
    (38, "next month", "2027-01-01 09:00 | or 2027-01-25 09:00"),
    (39, "end of the month", "2026-12-31 09:00"),
    (40, "on the 5th", "2027-01-05 09:00"),
    (41, "Dec 30 at 2pm", "2026-12-30 14:00"),
    (42, "5/1 at 9am", "2027-01-05 09:00"),
    (43, "New Year's Eve 8pm", "2026-12-31 20:00"),
    (44, "every Monday morning", "2026-12-28 09:00 | weekly"),
    (45, "every day at 8am", "2026-12-26 08:00 | daily"),
    (46, "weekdays at 8:30", "2026-12-28 08:30 | weekdays"),
    (47, "every other Friday", "2027-01-01 09:00 | weekly:2"),
    (48, "5th of every month", "2027-01-05 09:00 | monthly:5"),
])
func englishRow(row: Int, phrase: String, expected: String) {
    #expect(describe(parse(phrase)) == expected, "row \(row): \(phrase)")
}

@Test func monthFirstIsForEnglishOnly() {
    #expect(describe(parse("5/1 at 9am", monthFirst: true)) == "2027-05-01 09:00")
    #expect(describe(parse("call on 12/30 at 2pm", monthFirst: true)) == "2026-12-30 14:00")
    #expect(describe(parse("call on 30/12 at 2pm", monthFirst: true)) == "2026-12-30 14:00")
    #expect(describe(parse("5/1 9h họp", monthFirst: true)) == "2027-01-05 09:00")
    #expect(describe(parse("hop ngay 5/1", monthFirst: true)) == "2027-01-05 09:00")
}

// MARK: - No reminder where none is meant

@Test(arguments: [
    "", " ", "\n", "9", "Mua 3 kg cam", "phòng 305", "giá 9h30k", "0912345678", "0912 345 678", "Gọi 0912.345.678", "chị Mai",
    "gọi chị Mai", "gọi chị mai", "gặp em Mai", "Gặp Mai ở quán", "Mai Lan", "Mai Linh 0243.8.333.333", "ba mẹ", "năm người",
    "5/10 điểm", "được 5/10 điểm", "Lan được 9/10", "may I", "may I come in", "May I", "mai mốt rồi tính", "hoa mai vàng",
    "tôi", "tối", "tôi đi chợ", "toi di cho", "sang nhà bà", "sang nha ba", "chiều cao 170", "chiều dài 3m",
    "1/2 quả chanh", "3/4 cup sugar", "thêm 1/2 thìa muối", "hotline 24/7", "phiên bản 1.2.3", "v2.10", "tỷ lệ 16:9",
    "https://a.vn/2026/12/30", "uống ngày 2 lần", "ngày 3 viên", "học 3 tiếng", "ngủ trong 8h", "ngủ 8h/ngày", "chạy 40h/tuần",
    "lần thứ hai", "người thứ 3", "mỗi 2 giờ", "hôm qua họp 9h", "9h tối qua", "thứ 6 tuần trước", "yesterday at 9",
    "last Friday", "3 days ago", "công việc hàng ngày", "chi tiêu hàng tháng", "daily report", "hôm nay trời đẹp",
    "hiện nay", "ngày nay", "năm nay", "mấy hôm nay mệt", "lâu nay", "nhạc hay", "Good morning", "Sun cream", "she sat down",
    "march on", "at 9 people", "at 3 Main Street", "at home", "in 15 cm", "in 5 miles",
    "the 5th floor", "on the 5th floor", "thu 2 triệu", "thu 500k", "thu tien dien", "CN Hà Nội", "sân bay T3 đông", "RAM 16GB",
    "mua ram", "mốt mới", "ngay 5 viec", "làm ngay 5 việc", "32/12", "31/4", "ngày 45", "25h", "9h75", "99:99", "chín người mười ý",
    "mua 9g vàng", "100g thịt", "2-3 ngày", "lớp 5-6 tuổi", "2 tuần sau sinh", "ATM", "🍊🍊", "mai\u{0303}", "ngõ 5/1", "tỉ số 3/1", "số nhà 30/12", "uong ngay 2 lan", "9h trước", "làm 9h liên tục",
])
func noReminder(_ text: String) {
    #expect(describe(parse(text)) == "nil", "\(text)")
}

// MARK: - Sentences

/// The time, and exactly the words it was read from.
@Test(arguments: [
    ("Gọi khách lúc 14h ngày 30/12 về hợp đồng", "2026-12-30 14:00", "lúc 14h ngày 30/12"),
    ("🍊 Gọi khách lúc 14h ngày 30/12 về hợp đồng", "2026-12-30 14:00", "lúc 14h ngày 30/12"),
    ("Mua 3 kg cam, 9h tối mai gọi mẹ", "2026-12-26 21:00", "9h tối mai"),
    ("Mai họp với khách lúc 14h ở phòng 305", "2026-12-26 14:00", "Mai họp với khách lúc 14h"),
    ("☐ nhắc tôi 9h tối mai gọi chị Mai", "2026-12-26 21:00", "9h tối mai"),
    ("chị Mai mai 14h họp", "2026-12-26 14:00", "mai 14h"),
    ("nhắc em mai 14h nộp bài", "2026-12-26 14:00", "mai 14h"),
    ("Remind me to call Mai at 9pm tomorrow, please", "2026-12-26 21:00", "at 9pm tomorrow"),
    ("nhac toi mai 14h hop", "2026-12-26 14:00", "mai 14h"),
    ("nhac toi toi mai hop", "2026-12-26 20:00", "toi mai"),
    ("mai toi di 14h", "2026-12-26 14:00", "mai toi di 14h"),
    ("mai sang nhà bà", "2026-12-26 09:00", "mai"),
    ("mai sang nha ba", "2026-12-26 09:00", "mai"),
    ("nhắc tôi tối gọi mẹ", "2026-12-26 20:00", "tối"),
    ("NHẮC TÔI 9H TỐI MAI", "2026-12-26 21:00", "9H TỐI MAI"),
    ("MAI 14H HỌP", "2026-12-26 14:00", "MAI 14H"),
    ("chín giờ tối mai", "2026-12-26 21:00", "chín giờ tối mai"),
    ("họp 2 giờ 15 phút chiều mai", "2026-12-26 14:15", "2 giờ 15 phút chiều mai"),
    ("từ 8h đến 9h sáng mai", "2026-12-26 08:00", "từ 8h đến 9h sáng mai"),
    ("họp 8-9h sáng mai", "2026-12-26 08:00", "8-9h sáng mai"),
    ("họp 11h-1h chiều mai", "2026-12-26 11:00", "11h-1h chiều mai"),
    ("lunch 11am to 1pm tomorrow", "2026-12-26 11:00", "11am to 1pm tomorrow"),
    ("lunch 11-1pm tomorrow", "2026-12-26 11:00", "11-1pm tomorrow"),
    ("sáng mai 9h họp, 14h gặp khách", "2026-12-26 09:00", "sáng mai 9h"),
    ("Họp 14h ngày mai. Thứ 6 nghỉ", "2026-12-26 14:00", "14h ngày mai"),
    ("Hôm qua quên, 14h mai gọi lại", "2026-12-26 14:00", "14h mai"),
    ("thứ 4 ngày 30/12, 14h", "2026-12-30 14:00", "thứ 4 ngày 30/12, 14h"),
    ("Tuần sau, thứ 5 họp 14h", "2026-12-31 14:00", "Tuần sau, thứ 5 họp 14h"),
    ("thứ 5 14h tuần sau", "2026-12-31 14:00", "thứ 5 14h tuần sau"),
    ("Chủ Nhật này 14h đá bóng", "2026-12-27 14:00", "Chủ Nhật này 14h"),
    ("Dinner with Bob on Dec 30th, 2026 at 7:30 p.m.", "2026-12-30 19:30", "on Dec 30th, 2026 at 7:30 p.m."),
    ("meet on the 30th of December at noon", "2026-12-30 12:00", "on the 30th of December at noon"),
    ("giao hàng ngày 30/12", "2026-12-30 09:00", "ngày 30/12"),
    ("nhận hàng ngày mai", "2026-12-26 09:00", "ngày mai"),
    ("đi 30/12 - 2/1 nhé", "2026-12-30 09:00", "30/12 - 2/1"),
    ("nghỉ 28-30/12", "2026-12-28 09:00", "28-30/12"),
    ("30.12.2026 nộp thuế", "2026-12-30 09:00", "30.12.2026"),
    ("2026-12-30 15:30 demo", "2026-12-30 15:30", "2026-12-30 15:30"),
    ("deadline 5/1", "2027-01-05 09:00", "5/1"),
    ("uống thuốc 8h và 20h hàng ngày", "2026-12-26 08:00", "8h và 20h hàng ngày"),
    ("họp từ 9 đến 10h sáng mai", "2026-12-26 09:00", "từ 9 đến 10h sáng mai"),
    ("call from 9 to 10am", "2026-12-26 09:00", "from 9 to 10am"),
    ("thu 2 hop 14h", "2026-12-28 14:00", "thu 2 hop 14h"),
    ("ngày 5 Trang cưới", "2027-01-05 09:00", "ngày 5"),
    ("ngày 5 con thi", "2027-01-05 09:00", "ngày 5"),
    ("14h liên hệ khách", "2026-12-26 14:00", "14h"),
    ("14h trước khi đi", "2026-12-26 14:00", "14h"),
    ("mai:14h họp", "2026-12-26 14:00", "mai:14h"),
    ("2027/01/05 14h", "2027-01-05 14:00", "2027/01/05 14h"),
    ("nộp thuế 5/3 năm sau", "2027-03-05 09:00", "5/3 năm sau"),
])
func sentence(_ text: String, due: String, words: String) {
    #expect(describe(parse(text)).hasPrefix(due), "\(text): \(describe(parse(text)))")
    #expect(understood(text) == words)
}

@Test(arguments: [
    ("0h ngày 1/1", "2027-01-01 00:00"),
    ("12h đêm 31/12", "2027-01-01 00:00 | or 2026-12-31 00:00"),
    ("1h đêm nay", "2026-12-26 01:00"),
    ("12h trưa mai", "2026-12-26 12:00"),
    ("mai 12h", "2026-12-26 12:00"),
    ("mai 3h", "2026-12-26 15:00 | or 2026-12-26 03:00"),
    ("09:30", "2026-12-26 09:30"),
    ("9h kém 15", "2026-12-26 08:45 | or 2026-12-26 20:45"),
    ("nửa đêm", "2026-12-26 00:00"),
    ("chiều nay", "2026-12-25 15:00 | or 2026-12-26 15:00 | past"),
    ("1 tiếng 15 phút nữa", "2026-12-25 23:15"),
    ("1h30 nữa", "2026-12-25 23:30"),
    ("hai tiếng nữa", "2026-12-26 00:00"),
    ("15 phut nua", "2026-12-25 22:15"),
    ("nhắc tôi sau 30 phút", "2026-12-25 22:30"),
    ("nhắc tôi 2 tiếng sau", "2026-12-26 00:00"),
    ("in 1.5 hours", "2026-12-25 23:30"),
    ("an hour from now", "2026-12-25 23:00"),
    ("in 3 days at 2pm", "2026-12-28 14:00"),
    ("1 tháng nữa", "2027-01-25 09:00 | or 2027-01-25 22:00"),
    ("ngày 31", "2026-12-31 09:00"),
    ("ngày 5 tháng này", "2026-12-05 09:00 | or 2027-01-05 09:00 | past"),
    ("ngày 5 tháng sau", "2027-01-05 09:00"),
    ("ngày 5 tháng 1 năm 2028", "2028-01-05 09:00"),
    ("29/2", "2028-02-29 09:00"),
    ("cuối tháng 2", "2027-02-28 09:00"),
    ("đầu tháng 3", "2027-03-01 09:00"),
    ("30/7", "2027-07-30 09:00"),
    ("T2-T6 8h30", "2026-12-28 08:30 | weekdays"),
    ("8h30 thứ 2 đến thứ 6", "2026-12-28 08:30 | weekdays"),
    ("mỗi tối", "2026-12-26 20:00 | daily"),
    ("hàng đêm 23h", "2026-12-25 23:00 | daily"),
    ("nhắc tôi hàng ngày uống thuốc", "2026-12-26 09:00 | daily"),
    ("thứ 6 hàng tuần 17h", "2027-01-01 17:00 | weekly"),
    ("2 tuần một lần thứ 6", "2027-01-01 09:00 | weekly:2"),
    ("cuối mỗi tháng", "2026-12-31 09:00 | monthly:31"),
    ("ngày 31 hàng tháng", "2026-12-31 09:00 | monthly:31"),
    ("30/12 hàng năm", "2026-12-30 09:00 | yearly:30/12"),
    ("từ mai 8h hàng ngày", "2026-12-26 08:00 | daily"),
    ("every weekday at 7am", "2026-12-28 07:00 | weekdays"),
    ("hàng năm 20/10", "2027-10-20 09:00 | yearly:20/10"),
    ("hàng tuần thứ bảy 6h sáng", "2026-12-26 06:00 | weekly"),
    ("Meeting Thu 9am", "2026-12-31 09:00"),
    ("Remind Mai on Thu", "2026-12-31 09:00"),
    ("call Mai on Dec 30 at 2pm", "2026-12-30 14:00"),
    ("I sat at 9", "2026-12-26 09:00"),
    ("At 9 John comes", "2026-12-26 09:00"),
    ("every weekend", "2026-12-26 09:00 | weekly"),
    ("on the 31st of every month", "2026-12-31 09:00 | monthly:31"),
])
func ownCase(_ phrase: String, expected: String) {
    #expect(describe(parse(phrase)) == expected, "\(phrase)")
}

@Test(arguments: [
    ("rằm", "2027-01-22 09:00 | lunar"),
    ("rằm tháng 7", "2027-08-16 09:00 | lunar"),
    ("rằm tháng giêng", "2027-02-20 09:00 | lunar"),
    ("rằm hàng tháng", "2027-01-22 09:00 | lunar | lunar-monthly:15"),
    ("ngay ram", "2027-01-22 09:00 | lunar"),
    // F-22 names "mùng 1" as a lunar date, next to "rằm"; the table has only "mùng 5".
    ("mùng 1", "2027-01-08 09:00 | or 2027-01-01 09:00 | lunar"),
    ("10/3 âm lịch", "2027-04-16 09:00 | lunar"),
    ("ngày 10 tháng 3 âm lịch hàng năm", "2027-04-16 09:00 | lunar | lunar-yearly:10/3"),
    ("mùng 10 tháng 3", "2027-03-10 09:00 | or 2027-04-16 09:00"),
    ("giỗ ông 10/3", "2027-04-16 09:00 | or 2027-03-10 09:00 | lunar"),
    ("giỗ ông 10/3 dương lịch", "2027-03-10 09:00"),
    ("30 Tết", "2027-02-05 09:00 | lunar"),
    ("cuối tháng chạp", "2027-02-05 09:00 | lunar"),
    ("đầu tháng 2 âm lịch", "2027-03-08 09:00 | lunar"),
    ("23 tháng chạp", "2027-01-30 09:00 | lunar"),
])
func lunarPhrase(_ phrase: String, expected: String) {
    #expect(describe(parse(phrase)) == expected, "\(phrase)")
}

// MARK: - Understood completely, or not at all

/// Wednesday 2026-12-23 10:00. The second table of reminder-phrases.md is in here and in `withoutAccents`.
@Test(arguments: [
    // "chiều" is after noon, whatever the hour.
    ("8h chiều", "2026-12-23 20:00"),
    ("9h30 chiều", "2026-12-23 21:30"),
    ("11h chiều mai", "2026-12-24 23:00"),
    ("12h chiều", "2026-12-23 12:00"),
    ("5h chiều", "2026-12-23 17:00"),
    // The year and the leap month.
    ("rằm tháng 7 năm 2029", "2029-08-24 09:00 | lunar"),
    ("rằm tháng 7 âm lịch năm 2029", "2029-08-24 09:00 | lunar"),
    ("rằm tháng 5 nhuận", "2028-07-07 09:00 | lunar"),
    ("rằm tháng 5 nhuận năm 2029", "nil"),
    ("cuối tháng 3 năm 2028", "2028-03-31 09:00"),
    ("cuối tháng 2 năm 2028", "2028-02-29 09:00"),
    ("đầu tháng 3 năm 2028", "2028-03-01 09:00"),
    ("cuối tháng 3 năm sau", "2027-03-31 09:00"),
    ("cuối năm 2028", "2028-12-31 09:00"),
    ("cuối năm sau", "2027-12-31 09:00"),
    ("mùng 5 Tết năm 2028", "2028-01-30 09:00 | lunar"),
    ("New Year's Eve 2028", "2028-12-31 20:00"),
    ("Dec 30 next year", "2027-12-30 09:00"),
    ("29/2 năm sau", "nil"),
    ("giao thừa năm 2028", "nil"),
    // Minutes in words.
    ("chín giờ ba mươi tối nay", "2026-12-23 21:30"),
    ("7 giờ mười lăm tối nay", "2026-12-23 19:15"),
    ("chín giờ năm tối nay", "2026-12-23 21:05"),
    ("chín giờ mười ngày mai", "2026-12-24 09:10 | or 2026-12-24 21:10"),
    ("14 giờ ba mươi", "2026-12-23 14:30"),
    ("chín giờ bốn mươi lăm họp", "2026-12-24 09:45 | or 2026-12-23 21:45"),
    ("chín giờ ba mươi đến mười giờ tối nay", "2026-12-23 21:30"),
    ("9 giờ ba người họp", "2026-12-24 09:00 | or 2026-12-23 21:00"),
    ("9 giờ hai mươi người họp", "2026-12-24 09:00 | or 2026-12-23 21:00"),
    ("9 giờ ba mẹ đến", "2026-12-24 09:00 | or 2026-12-23 21:00"),
    ("9 giờ hai ngày nữa", "2026-12-25 09:00 | or 2026-12-25 21:00"),
    ("at nine thirty tomorrow", "2026-12-24 09:30 | or 2026-12-24 21:30"),
    // The month before the day.
    ("tháng sau ngày 20 9h", "2027-01-20 09:00"),
    ("tháng sau họp ngày 20", "2027-01-20 09:00"),
    ("tháng này ngày 20", "2026-12-20 09:00 | or 2027-01-20 09:00 | past"),
    ("tháng 3 ngày 5 14h", "2027-03-05 14:00"),
    ("tháng 3 âm lịch ngày 5", "2027-04-11 09:00 | lunar"),
    ("giỗ bà tháng 3 âm lịch", "nil"),
    ("giữa tháng này", "2026-12-15 09:00 | or 2027-01-15 09:00 | past"),
    ("mùng 5 Tết năm nay", "2027-02-10 09:00 | lunar"),
    ("tuần sau, 30/12 14h", "2026-12-30 14:00"),
    ("thứ 2 tháng sau", "nil"),
    // The day after the end of a range.
    ("7h tối đến 9h tối mai", "2026-12-24 19:00"),
    ("từ 8h sáng đến 5h chiều mai", "2026-12-24 08:00"),
    ("8h đến 5h chiều mai", "2026-12-24 08:00"),
    ("7h đến 9h tối mai", "2026-12-24 19:00"),
    ("10h tối đến 6h sáng mai", "2026-12-23 22:00"),
    ("22h đến 6h sáng mai", "2026-12-23 22:00"),
    ("10h tối đến 6h sáng thứ 7", "2026-12-25 22:00"),
    ("from 10pm to 6am tomorrow", "2026-12-23 22:00"),
    ("mai 10h tối đến 6h sáng", "2026-12-24 22:00"),
    // An hour with only a part of the day.
    ("9 tối mai", "2026-12-24 21:00"),
    ("nhắc tôi 9 tối gọi mẹ", "2026-12-23 21:00"),
    ("mai 9 tối", "2026-12-24 21:00"),
    ("3 chiều thứ 6", "2026-12-25 15:00"),
    ("phòng 9 tối mai họp", "2026-12-24 20:00"),
    ("nhắc ba tối mai gọi", "2026-12-24 20:00"),
    ("9 tonight", "2026-12-23 21:00"),
    ("call mum 9 tonight", "2026-12-23 21:00 | or 2026-12-23 20:00"),
    ("remind me to call mum 9 tonight", "2026-12-23 21:00 | or 2026-12-23 20:00"),
    ("Call Mum at 9 tonight", "2026-12-23 21:00"),
    ("remind me 7 this evening to take the bins out", "2026-12-23 19:00"),
    ("9 tomorrow night", "2026-12-24 21:00"),
    ("Dinner for 8 tonight", "2026-12-23 20:00"),
    ("room 9 tonight", "2026-12-23 20:00"),
    ("all 7 tonight", "2026-12-23 20:00"),
    ("take 2 tonight", "2026-12-23 20:00"),
    ("9 friday morning", "2026-12-25 09:00"),
    ("Order 12 tomorrow", "2026-12-24 09:00"),
    ("remind me to order 12 tomorrow morning", "2026-12-24 09:00"),
    // A number that counts, and a second one behind a time that is known.
    ("remind me to take 5 tonight", "2026-12-23 20:00"),
    ("remind me to buy 6 tonight", "2026-12-23 20:00"),
    ("remind me to order 10 tomorrow morning", "2026-12-24 09:00"),
    ("remind me to watch Game 7 tonight", "2026-12-23 20:00"),
    ("remind me to read chapters 5-7 tonight", "2026-12-23 20:00"),
    ("remind me to update to iOS 11 tonight", "2026-12-23 20:00"),
    ("remind me to finish week 5 tomorrow morning", "2026-12-24 09:00"),
    ("remind me at 9 or 10 tomorrow morning", "2026-12-24 09:00"),
    ("remind me at 7pm about Game 7 tomorrow night", "2026-12-24 19:00"),
    ("remind me at 8 to buy 6 tomorrow morning", "2026-12-24 08:00"),
    ("remind me at 11am to call flat 8 tomorrow morning", "2026-12-24 11:00"),
    ("7 to 9 tonight", "2026-12-23 19:00"),
    ("nhắc tôi bắt bus 7 sáng mai", "2026-12-24 07:00"),
    ("nhắc tôi ra gate 7 sáng mai", "2026-12-24 07:00"),
    // We have no way to leave out a day.
    ("mỗi ngày trừ chủ nhật 7h sáng", "nil"),
    ("hàng ngày 7h sáng uống thuốc, trừ CN", "nil"),
    ("hàng ngày 7h trừ ngày lễ", "nil"),
    ("every day except Sunday at 7am", "nil"),
    ("mai 14h trừ tiền nhà", "2026-12-24 14:00"),
    // Days, weeks and weekdays can skip every second time, months cannot. "Every other night" alone names no time.
    ("every other night", "nil"),
    ("remind me every other morning to water the plants", "2026-12-24 09:00 | daily:2"),
    ("eye drops every other evening at 9pm", "2026-12-23 21:00 | daily:2"),
    ("take the pill every other day at 8am", "2026-12-24 08:00 | daily:2"),
    ("the 5th of every other month", "nil"),
    ("every night", "2026-12-23 20:00 | daily"),
    ("every other Friday at 3pm", "2026-12-25 15:00 | weekly:2"),
    ("every other week on Friday at 3pm", "2026-12-25 15:00 | weekly:2"),
    ("call every other client tomorrow at 9am", "2026-12-24 09:00"),
    ("I run every other day. Call Mum tomorrow at 9am", "2026-12-24 09:00"),
    // It says something else than the reminder, which has a day of its own.
    ("remind me to call Mum tomorrow at 9am, I work every other night", "2026-12-24 09:00"),
    ("remind me tomorrow at 9am to ask the doctor about taking it every other day", "2026-12-24 09:00"),
    ("I work every other night, remind me in 2 hours to call Mum", "2026-12-23 12:00"),
    ("every other day starting tomorrow at 7am", "2026-12-24 07:00 | daily:2"),
    ("water the plants tomorrow at 9am and then every other day", "2026-12-24 09:00 | daily:2"),
    ("tomorrow take the pill every other day at 8am", "nil"),
    ("every other weekend", "2026-12-26 09:00 | weekly:2"),
    ("remind me every other weekend at 10am", "2026-12-26 10:00 | weekly:2"),
    ("every other weekday at 9am", "nil"),
    ("every other Mon-Fri at 8am", "nil"),
    ("9h năm sau", "nil"),
    // A year that belongs to something else.
    ("9h sáng mai họp kế hoạch năm 2028", "2026-12-24 09:00"),
    // "mai" is one word, "một giờ" the next.
    ("mai một giờ chiều họp", "2026-12-24 13:00"),
    ("mai dịch tài liệu 14h", "2026-12-24 14:00"),
    ("gọi Hoàng mai 14h", "2026-12-24 14:00"),
])
func understoodCompletely(_ phrase: String, expected: String) {
    #expect(describe(parse(phrase, at: "2026-12-23 10:00")) == expected, "\(phrase)")
}

/// Every few days (F-51), from Wednesday 2026-12-23 10:00.
@Test(arguments: [
    ("cách ngày 8h sáng", "2026-12-24 08:00 | daily:2"),
    ("uống thuốc cách ngày 8h", "2026-12-24 08:00 | daily:2"),
    ("mỗi 2 ngày 8h sáng", "2026-12-24 08:00 | daily:2"),
    ("2 ngày một lần 8h sáng tưới cây", "2026-12-24 08:00 | daily:2"),
    ("tuoi cay 3 ngay 1 lan 7h", "2026-12-24 07:00 | daily:3"),
    ("nhắc tôi tưới cây 3 ngày một lần", "2026-12-24 09:00 | daily:3"),
    ("every 2 days at 8am", "2026-12-24 08:00 | daily:2"),
    ("every 3rd day at 8am", "2026-12-24 08:00 | daily:3"),
    ("every second night at 9pm", "2026-12-23 21:00 | daily:2"),
    ("remind me every 3 mornings to water the plants", "2026-12-24 09:00 | daily:3"),
    ("every 10 days starting tomorrow at 7am", "2026-12-24 07:00 | daily:10"),
    ("every 1 days at 8am", "2026-12-24 08:00 | daily"),
    // A distance, not a repetition.
    ("còn cách ngày thi 2 tuần", "nil"),
    ("cách ngày cưới 2 tuần đi thử váy", "nil"),
    ("cách ngày bay 2 tuần gọi hãng lúc 9h", "2026-12-24 09:00 | or 2026-12-23 21:00"),
    ("cach ngay cuoi 2 tuan goi 9h", "2026-12-24 09:00 | or 2026-12-23 21:00"),
    ("cách ngày uống 2 viên lúc 8h sáng", "2026-12-24 08:00 | daily:2"),
    // A habit in the sentence before is not what is asked for.
    ("I run every other day. Remind me tomorrow at 2pm to call Mum", "2026-12-24 14:00"),
    ("I work every other night. Remind me in 2 hours", "2026-12-23 12:00"),
    ("Tôi tập gym cách ngày. Nhắc tôi 14h mai gọi mẹ", "2026-12-24 14:00"),
    // From which day on, after the time or before it.
    ("uống thuốc cách ngày lúc 20h bắt đầu từ thứ 6", "2026-12-25 20:00 | daily:2"),
    ("8h uống thuốc mỗi 2 ngày bắt đầu từ mai", "2026-12-24 08:00 | daily:2"),
    ("take the pill at 8pm every other day, first one tomorrow", "2026-12-24 20:00 | daily:2"),
    ("take the pill at 8pm every other day, call Mum tomorrow", "2026-12-23 20:00 | daily:2"),
    ("every other day until January 5 at 9am", "nil"),
    ("cách ngày mai 9h họp", "2026-12-24 09:00 | or 2026-12-24 21:00"),
    ("2 ngày nữa 8h", "2026-12-25 08:00 | or 2026-12-25 20:00"),
    ("mỗi ngày 2 lần 8h", "2026-12-24 08:00 | daily"),
    ("every 3rd of the month", "2027-01-03 09:00 | monthly:3"),
])
func everyFewDays(_ phrase: String, expected: String) {
    #expect(describe(parse(phrase, at: "2026-12-23 10:00")) == expected, "\(phrase)")
}

/// "Three days before" (F-52), from Wednesday 2026-12-23 10:00.
@Test(arguments: [
    ("giỗ ông 10/3 âm lịch, nhắc trước 3 ngày", "2027-04-16 09:00 | lunar | 3d before"),
    ("nhắc trước 3 ngày giỗ ông 10/3 âm lịch hàng năm", "2027-04-16 09:00 | lunar | lunar-yearly:10/3 | 3d before"),
    ("gio ong 10/3 am lich, nhac truoc 3 ngay", "2027-04-16 09:00 | lunar | 3d before"),
    ("giỗ ông 10/3 âm nhắc 3 ngày trước đó", "2027-04-16 09:00 | lunar | 3d before"),
    ("giỗ ông 10/3 âm nhắc sớm 3 ngày", "2027-04-16 09:00 | lunar | 3d before"),
    ("9h sáng mai họp, báo trước 30 phút", "2026-12-24 09:00 | 30m before"),
    ("9h sáng mai họp, nhắc trước nửa tiếng", "2026-12-24 09:00 | 30m before"),
    ("9h sáng mai họp, nhắc trước 2h", "2026-12-24 09:00 | 120m before"),
    ("báo mình trước 1 ngày, thứ 6 nộp bài", "2026-12-25 09:00 | 1d before"),
    ("thứ 2 hàng tuần 8h họp, nhắc trước 1 ngày", "2026-12-28 08:00 | weekly | 1d before"),
    ("cách ngày 7h, nhắc trước 1 tiếng", "2026-12-24 07:00 | daily:2 | 60m before"),
    ("hết hạn bảo hiểm 20/6, nhắc trước một tuần", "2027-06-20 09:00 | 7d before"),
    ("remind me 3 days before Dec 30", "2026-12-30 09:00 | 3d before"),
    ("meeting tomorrow at 9am, remind me 30 minutes early", "2026-12-24 09:00 | 30m before"),
    ("meeting tomorrow at 9am, remind me an hour before", "2026-12-24 09:00 | 60m before"),
    ("remind me a day in advance: rent due on the 5th", "2027-01-05 09:00 | 1d before"),
    // A clock time or a date after "trước" and "before", as before.
    ("nhắc tôi trước 3 giờ chiều mai", "2026-12-24 15:00"),
    ("nhắc tôi trước 5h", "2026-12-23 17:00 | or 2026-12-24 05:00"),
    ("nhắc tôi trước 5 tháng 3", "2027-03-05 09:00"),
    ("nhắc tôi gọi mẹ trước 9h tối mai", "2026-12-24 21:00"),
    ("remind me before 3pm tomorrow", "2026-12-24 15:00"),
    ("nhắc trước 2 ngày nữa", "2026-12-25 09:00 | or 2026-12-25 10:00"),
    ("nhắc tôi trước 10 tháng chạp lúc 9h", "2027-01-17 09:00 | lunar"),
    ("nhắc tôi trước 21h, họp 8h mai", "2026-12-23 21:00"),
    // But these are lengths of time.
    ("họp 9h sáng mai, nhắc trước 2h để chuẩn bị", "2026-12-24 09:00 | 120m before"),
    ("họp 9h sáng mai, nhắc trước 1 giờ nhé", "2026-12-24 09:00 | 60m before"),
    ("họp 9h sáng mai, nhắc trước 1 giờ đồng hồ", "2026-12-24 09:00 | 60m before"),
    ("meeting Dec 30 at 9am, remind me 72 hours before", "2026-12-30 09:00 | 3d before"),
    ("hop 9h sang mai, nhac truoc 30 phut", "2026-12-24 09:00 | 30m before"),
    // Longer than an early notice can be: nothing, and not a part of it.
    ("giỗ ông 10/3 âm lịch, nhắc trước 2 năm", "nil"),
    // Nor two lengths, of which one would be left out.
    ("họp 9h sáng 30/12, nhắc trước 1 ngày rưỡi", "nil"),
    ("họp 9h sáng 30/12, nhắc trước 1 ngày 2 tiếng", "nil"),
    ("meeting Dec 30 at 9am, remind me 1 day and 2 hours before", "nil"),
    // That moment is over: it is not promised. The next year has it.
    ("họp 11h sáng nay, nhắc trước 2 tiếng", "2026-12-23 11:00"),
    ("họp 11h sáng nay, nhắc trước 30 phút", "2026-12-23 11:00 | 30m before"),
    ("remind me 3 days before Dec 24 every year", "2026-12-24 09:00 | yearly:24/12 | 3d before"),
    // Somebody else is early, or it is music.
    ("Báo trước 3 ngày cho khách, giao hàng 9h sáng mai", "2026-12-24 09:00"),
    ("nghe nhac 30 phut truoc khi ngu luc 22h", "2026-12-23 22:00"),
    ("9h sáng mai họp nhắc mọi người đến trước 15 phút", "2026-12-24 09:00"),
    ("khách báo trước 3 ngày, 9h sáng mai giao", "2026-12-24 09:00"),
    // Not read yet: without the early notice, and with the first one only.
    ("trước 3 ngày nhắc tôi giỗ ông 10/3 âm", "2027-04-16 09:00 | lunar"),
    ("giỗ ông 10/3 âm, nhắc trước 3 ngày và 1 ngày", "2027-04-16 09:00 | lunar | 3d before"),
    // Before what?
    ("nhắc trước 5 ngày", "nil"),
    ("remind me 2 days ago", "nil"),
])
func earlyNotice(_ phrase: String, expected: String) {
    #expect(describe(parse(phrase, at: "2026-12-23 10:00")) == expected, "\(phrase)")
}

@Test func anEarlyNoticeIsPartOfWhatWasUnderstood() {
    #expect(understood("mua hoa. Giỗ ông 10/3 âm lịch, nhắc trước 3 ngày nhé") == "10/3 âm lịch, nhắc trước 3 ngày")
    #expect(understood("nhắc trước 3 ngày: 20/6 hết hạn") == "nhắc trước 3 ngày: 20/6")
    #expect(ReminderParser.asksToBeReminded("mai họp 9h, báo trước 30 phút"))
    #expect(!ReminderParser.asksToBeReminded("khách báo trước 3 ngày"))
}

/// The form is filled with what was understood, and reads it again.
@Test(arguments: [
    "remind me 30 minutes before 3pm tomorrow", "nhắc tôi trước 3 ngày giỗ ông 10/3 âm", "remind me 3 days before Dec 30 every year",
    "mai nhớ nhắc tôi trước 30 phút họp 9h sáng mai", "báo trước 2 ngày: 20/6 hết hạn", "hop 9h sang mai, nhac truoc 30 phut",
])
func whatWasUnderstoodMeansTheSameWhenReadAgain(_ phrase: String) throws {
    let match = try #require(parse(phrase)), again = parse(try #require(understood(phrase)))
    #expect(match.reminder.early != nil)
    #expect(describe(again) == describe(match), "\(phrase)")
}

@Test func aThousandNumbersAreReadQuickly() {
    #expect(describe(parse("remind me the " + String(repeating: "7 ", count: 5_000))) == "nil")
    #expect(describe(parse("mỗi " + String(repeating: "thứ 2, 3 ", count: 100))) == "2026-12-28 09:00 | weekly")
}

@Test func aDayTheMonthDoesNotHave() {
    #expect(describe(parse("ngày 31 tháng sau", at: "2027-01-31 08:00")) == "nil")
    #expect(describe(parse("tháng sau ngày 31 9h", at: "2027-01-31 08:00")) == "nil")
    #expect(describe(parse("ngày 28 tháng sau", at: "2027-01-31 08:00")) == "2027-02-28 09:00")
    #expect(describe(parse("rằm tháng 5 nhuận", at: "2028-01-05 10:00")) == "2028-07-07 09:00 | lunar")
}

/// People often type without accents. Wednesday 2026-12-23 10:00.
@Test(arguments: [
    ("nhac toi 9h toi nay", "2026-12-23 21:00"),
    ("nhac toi toi nay goi me", "2026-12-23 20:00"),
    ("nhac toi nay 9h goi me", "2026-12-23 21:00"),
    ("nhac toi 9h toi nay gọi mẹ", "2026-12-23 21:00"),
    ("mua do an cho toi nay", "2026-12-23 20:00"),
    ("nhac toi toi goi me", "2026-12-23 20:00"),
    ("moi toi 21h", "2026-12-23 21:00 | daily"),
    ("mai moi khach an 14h", "2026-12-24 14:00"),
    ("mai rua xe 14h", "2026-12-24 14:00"),
    ("mai linh luong 14h", "2026-12-24 14:00"),
    ("nhac ban mai 14h hop", "2026-12-24 14:00"),
    ("nhac chau mai 14h hop", "2026-12-24 14:00"),
    ("mai mot gio chieu hop", "2026-12-24 13:00"),
    ("mai sau gio toi hop", "2026-12-24 18:00"),
    ("sua may hom nay 14h", "2026-12-23 14:00"),
    ("mai toi qua nha me 14h", "2026-12-24 14:00"),
    ("mai sang qua nha me 14h", "2026-12-24 14:00"),
    ("14h lien he khach", "2026-12-23 14:00"),
    ("ngay 5 thang sau", "2027-01-05 09:00"),
    ("ram thang sau", "2027-01-22 09:00 | lunar"),
    ("ngay 10 thang 3 am lich", "2027-04-16 09:00 | lunar"),
    ("10/3 am lich", "2027-04-16 09:00 | lunar"),
    ("gio ong 10/3", "2027-04-16 09:00 | or 2027-03-10 09:00 | lunar"),
    ("chin gio ba muoi toi nay", "2026-12-23 21:30"),
    ("7h toi den 9h toi mai", "2026-12-24 19:00"),
    ("9 toi mai", "2026-12-24 21:00"),
    ("moi ngay tru chu nhat 7h sang", "nil"),
    ("tu do toi nay", "nil"),
    ("mai mot roi tinh", "nil"),
    ("hoa mai vang", "nil"),
])
func withoutAccents(_ phrase: String, expected: String) {
    #expect(describe(parse(phrase, at: "2026-12-23 10:00")) == expected, "\(phrase)")
}

/// Several weekdays (F-42), from Friday 2026-12-25 22:00.
@Test(arguments: [
    ("thứ 2 và thứ 4 hàng tuần", "2026-12-28 09:00 | weekly-on:1/3"),
    ("mỗi thứ 2, 4, 6", "2026-12-28 09:00 | weekly-on:1/3/5"),
    ("thứ 2, thứ 4, thứ 6 hàng tuần 8h", "2026-12-28 08:00 | weekly-on:1/3/5"),
    ("t2 t4 t6 hàng tuần", "2026-12-28 09:00 | weekly-on:1/3/5"),
    ("họp T2, T4, T6 hàng tuần 8h30", "2026-12-28 08:30 | weekly-on:1/3/5"),
    ("thứ 3 và chủ nhật hàng tuần", "2026-12-27 09:00 | weekly-on:2/7"),
    ("mỗi thứ 2,4,6 lúc 19h", "2026-12-28 19:00 | weekly-on:1/3/5"),
    ("thứ 2 4 6 hàng tuần", "2026-12-28 09:00 | weekly-on:1/3/5"),
    ("mỗi thứ 3, 5 và chủ nhật", "2026-12-27 09:00 | weekly-on:2/4/7"),
    ("mỗi thứ hai, tư, sáu", "2026-12-28 09:00 | weekly-on:1/3/5"),
    ("mỗi thứ hai và thứ năm 7h tối", "2026-12-28 19:00 | weekly-on:1/4"),
    ("mỗi tối thứ 3 và thứ 5", "2026-12-29 20:00 | weekly-on:2/4"),
    ("mỗi thứ 2, 4 buổi sáng", "2026-12-28 09:00 | weekly-on:1/3"),
    ("mỗi thứ 2, 4, 6 chiều", "2026-12-28 15:00 | weekly-on:1/3/5"),
    ("hàng tuần vào thứ 6 và thứ 2", "2026-12-28 09:00 | weekly-on:1/5"),
    ("mỗi thứ 2 và mỗi thứ 4", "2026-12-28 09:00 | weekly-on:1/3"),
    ("thứ 7, CN hàng tuần 6h sáng", "2026-12-26 06:00 | weekly-on:6/7"),
    ("mỗi thứ 6 và thứ 7 23h", "2026-12-25 23:00 | weekly-on:5/6"),
    ("nhắc tôi mỗi thứ 2, 4, 6 đi bơi lúc 17h", "2026-12-28 17:00 | weekly-on:1/3/5"),
    ("uống thuốc mỗi thứ 2, 4, 6 ngày 2 lần", "2026-12-28 09:00 | weekly-on:1/3/5"),
    // Midnight at the end of a day is the next one.
    ("12h đêm thứ 2 và thứ 4 hàng tuần", "2026-12-29 00:00 | weekly-on:2/4"),
    ("mỗi thứ 2, 3, 4, 5, 6", "2026-12-28 09:00 | weekdays"),
    ("mỗi thứ 2, 3, 4, 5, 6, 7 và chủ nhật", "2026-12-26 09:00 | daily"),
    ("thu 2 va thu 4 hang tuan", "2026-12-28 09:00 | weekly-on:1/3"),
    ("moi thu 2, 4, 6", "2026-12-28 09:00 | weekly-on:1/3/5"),
    ("thu 2, thu 4, thu 6 hang tuan 8h", "2026-12-28 08:00 | weekly-on:1/3/5"),
    ("thu hai va thu tu hang tuan", "2026-12-28 09:00 | weekly-on:1/3"),
    ("thu 3 va chu nhat hang tuan", "2026-12-27 09:00 | weekly-on:2/7"),
    ("every Monday and Wednesday", "2026-12-28 09:00 | weekly-on:1/3"),
    ("every Mon, Wed and Fri at 9", "2026-12-28 09:00 | weekly-on:1/3/5"),
    ("Mondays and Thursdays", "2026-12-28 09:00 | weekly-on:1/4"),
    ("gym on Mondays and Thursdays at 7pm", "2026-12-28 19:00 | weekly-on:1/4"),
    ("every Monday and every Wednesday at 8am", "2026-12-28 08:00 | weekly-on:1/3"),
    ("Tuesday, Thursday, and Saturday every week", "2026-12-26 09:00 | weekly-on:2/4/6"),
    ("every sat and sun", "2026-12-26 09:00 | weekly-on:6/7"),
    ("remind me every Tuesday & Friday evening", "2026-12-29 20:00 | weekly-on:2/5"),
])
func severalWeekdays(_ phrase: String, expected: String) {
    #expect(describe(parse(phrase)) == expected, "\(phrase)")
}

/// With dashes, slashes and ranges, from Friday 2026-12-25 22:00.
@Test(arguments: [
    ("thứ 2-4-6 hàng tuần", "2026-12-28 09:00 | weekly-on:1/3/5"),
    ("mỗi thứ 2/4/6", "2026-12-28 09:00 | weekly-on:1/3/5"),
    ("t2-4-6 hàng tuần", "2026-12-28 09:00 | weekly-on:1/3/5"),
    ("T2-T4-T6 hàng tuần", "2026-12-28 09:00 | weekly-on:1/3/5"),
    ("thứ 3-5-7 hàng tuần 18h", "2026-12-26 18:00 | weekly-on:2/4/6"),
    ("thu 3-5-7 hang tuan 18h", "2026-12-26 18:00 | weekly-on:2/4/6"),
    ("mỗi thứ 3-5", "2026-12-29 09:00 | weekly-on:2/4"),
    ("mỗi thứ 2 - 4 - 6 lúc 17h30", "2026-12-28 17:30 | weekly-on:1/3/5"),
    ("mỗi thứ 2-4-6 5-7h chiều", "2026-12-28 17:00 | weekly-on:1/3/5"),
    ("mỗi thứ 3-5 và CN", "2026-12-27 09:00 | weekly-on:2/4/7"),
    ("thứ 3-5 hàng tuần lớp yoga", "2026-12-29 09:00 | weekly-on:2/4"),
    ("every Mon/Wed/Fri", "2026-12-28 09:00 | weekly-on:1/3/5"),
    ("every Mon-Wed-Fri", "2026-12-28 09:00 | weekly-on:1/3/5"),
    ("every sat/sun at 8am", "2026-12-26 08:00 | weekly-on:6/7"),
    // A range.
    ("thứ 2-6 hàng tuần", "2026-12-28 09:00 | weekdays"),
    ("mỗi thứ 2-7", "2026-12-26 09:00 | weekly-on:1/2/3/4/5/6"),
    ("T2-T6 hàng tuần", "2026-12-28 09:00 | weekdays"),
    ("thứ 2 đến thứ 6 hàng tuần 8h", "2026-12-28 08:00 | weekdays"),
    ("thứ 3 đến thứ 5 hàng tuần", "2026-12-29 09:00 | weekly-on:2/3/4"),
    ("every Monday through Friday", "2026-12-28 09:00 | weekdays"),
    ("every Monday to Friday at 7am", "2026-12-28 07:00 | weekdays"),
    ("every Mon-Wed", "2026-12-28 09:00 | weekly-on:1/2/3"),
    ("Monday through Friday at 7am", "2026-12-28 07:00 | weekdays"),
    ("T2-T6 và CN hàng tuần", "2026-12-27 09:00 | weekly-on:1/2/3/4/5/7"),
    ("thứ 2 đến thứ 6 và CN hàng tuần 8h", "2026-12-27 08:00 | weekly-on:1/2/3/4/5/7"),
    ("T2-T6 và CN 8h", "2026-12-27 08:00 | weekly-on:1/2/3/4/5/7"),
    ("T2, T3, T5 tới T7 hàng tuần", "2026-12-26 09:00 | weekly-on:1/2/4/5/6"),
    ("T3-T5 hàng tuần", "2026-12-29 09:00 | weekly-on:2/4"),
    ("lớp thứ 2-4-6 hàng tuần", "2026-12-28 09:00 | weekly-on:1/3/5"),
    // Three numbers are days, also before a word that can count.
    ("mỗi thứ 2, 4, 6 lớp yoga", "2026-12-28 09:00 | weekly-on:1/3/5"),
    ("mỗi thứ 2, 4 ca tối", "2026-12-28 09:00 | weekly-on:1/3"),
])
func weekdaysWithDashes(_ phrase: String, expected: String) {
    #expect(describe(parse(phrase)) == expected, "\(phrase)")
}

/// What looks like several weekdays and is not, or not one that repeats.
@Test(arguments: [
    ("thứ 2 và thứ 4", "2026-12-28 09:00"),
    ("thứ 2, thứ 4 8h", "2026-12-28 08:00"),
    ("họp T2, T4", "2026-12-30 09:00"),
    ("Monday and Wednesday", "2026-12-28 09:00"),
    ("thứ 2 và thứ 4 tuần sau", "2026-12-28 09:00"),
    ("mỗi thứ 2, 4 người trực", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 4 bạn trực nhật", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 3 lớp", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 4 tiết toán", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 2 ca", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 5 suất cơm", "2026-12-28 09:00 | weekly"),
    ("moi thu 2, 4 tiet toan", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 5-7h chiều", "2026-12-28 17:00 | weekly"),
    ("mỗi thứ 2, 5-7 chiều", "2026-12-28 09:00 | weekly"),
    ("T2-T6 8h30", "2026-12-28 08:30 | weekdays"),
    ("T2-T6", "nil"),
    ("thứ 2 đến thứ 6", "nil"),
    ("thứ 2-4-6", "nil"),
    ("mỗi thứ 2-3 lần", "nil"),
    ("mỗi thứ 2-6h", "2026-12-26 14:00 | or 2026-12-26 02:00"),
    ("mỗi thứ 2/9", "nil"),
    ("mỗi thứ 2, 4h họp", "2026-12-28 16:00 | weekly"),
    ("mỗi thứ 2, 4 giờ chiều họp", "2026-12-28 16:00 | weekly"),
    ("mỗi thứ 2 4 chiều", "2026-12-28 16:00 | weekly"),
    ("mỗi thứ hai, ba mẹ đi chợ", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ hai, tư vấn khách", "2026-12-28 09:00 | weekly"),
    ("moi thu hai, tu 8h den 9h", "2026-12-28 08:00 | weekly"),
    ("mỗi thứ 2 họp, thứ 4 gặp khách", "2026-12-28 09:00 | weekly"),
    ("every Monday and sat down", "2026-12-28 09:00 | weekly"),
    ("every Monday, 4 people", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 4, 6 trừ ngày lễ", "nil"),
    ("I hate Mondays and Thursdays", "nil"),
    ("Mondays", "nil"),
])
func notSeveralWeekdays(_ phrase: String, expected: String) {
    #expect(describe(parse(phrase)) == expected, "\(phrase)")
}

/// One number after a weekday, before a part of the day or a word we do not know, is an hour or a count: Mondays, as in 1.3.
@Test(arguments: [
    ("thứ 2, 7 tối hàng tuần", "2026-12-28 20:00 | weekly"),
    ("thu 2, 7 toi hang tuan", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 5 chiều", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2 và 5 chiều", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 3 báo cáo", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 5 nhân viên", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 5 học sinh", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 2 xe", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 3 phòng", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2 và 3 đơn", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 4 thùng", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2, 5 email", "2026-12-28 09:00 | weekly"),
    ("moi thu 2, 5 nhan vien", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2 và 4 đi bơi", "2026-12-28 09:00 | weekly"),
    ("mỗi thứ 2 - 5 nhân viên", "2026-12-28 09:00 | weekly"),
    ("moi thu hai - 5 thang 3", "2027-03-05 09:00 | yearly:5/3"),
    // The same behind several days.
    ("mỗi thứ 2 và thứ 4 7 tối", "2026-12-28 19:00 | weekly-on:1/3"),
    ("mỗi thứ 2, thứ 4, 7 tối", "2026-12-28 09:00 | weekly-on:1/3"),
    ("mỗi thứ 2, 4, 6 7 tối", "2026-12-28 19:00 | weekly-on:1/3/5"),
    ("thứ 2-4-6 7 tối hàng tuần", "2026-12-28 19:00 | weekly-on:1/3/5"),
    ("mỗi T2-T6 7 tối", "2026-12-28 19:00 | weekdays"),
    ("mỗi thứ 2, 4, 6 5 nhân viên", "2026-12-28 09:00 | weekly-on:1/3/5"),
    // Still days: at the end, before a time, "hàng tuần" or "buổi sáng", and three of them.
    ("mỗi thứ 2, 4", "2026-12-28 09:00 | weekly-on:1/3"),
    ("mỗi thứ 2 và 4, họp", "2026-12-28 09:00 | weekly-on:1/3"),
    ("mỗi thứ 2, 4 lúc 19h", "2026-12-28 19:00 | weekly-on:1/3"),
    ("mỗi thứ 2, 4 19h", "2026-12-28 19:00 | weekly-on:1/3"),
    ("mỗi thứ 2, 4 đúng 19h", "2026-12-28 19:00 | weekly-on:1/3"),
    ("mỗi thứ 2, 4 bảy giờ tối", "2026-12-28 19:00 | weekly-on:1/3"),
    ("thứ 2, 4 hàng tuần", "2026-12-28 09:00 | weekly-on:1/3"),
    ("thu 2, 4 hang tuan", "2026-12-28 09:00 | weekly-on:1/3"),
    ("thứ 2 4 6 chiều hàng tuần", "2026-12-28 15:00 | weekly-on:1/3/5"),
    ("mỗi thứ 2, 4, 6 tối", "2026-12-28 20:00 | weekly-on:1/3/5"),
    ("mỗi thứ 2, 4, 6 học sinh trực", "2026-12-28 09:00 | weekly-on:1/3/5"),
    ("mỗi thứ 2-4 đi bơi", "2026-12-28 09:00 | weekly-on:1/3"),
])
func oneNumberAfterAWeekday(_ phrase: String, expected: String) {
    #expect(describe(parse(phrase)) == expected, "\(phrase)")
}

@Test func theWordsOfSeveralWeekdays() {
    #expect(understood("🍊 bơi mỗi thứ 2, 4, 6 nhé") == "mỗi thứ 2, 4, 6")
    #expect(understood("Gym every Mon, Wed and Fri at 9, please") == "every Mon, Wed and Fri at 9")
    #expect(understood("thứ 2 và thứ 4") == "thứ 2")
}

// MARK: - Other clocks

@Test func otherTimesOfDay() {
    // 14:00: nine in the evening is ahead, nine in the morning is not.
    #expect(describe(parse("hôm nay 9h", at: "2026-12-25 14:00")) == "2026-12-25 09:00 | or 2026-12-25 21:00 | past")
    #expect(describe(parse("9h", at: "2026-12-25 14:00")) == "2026-12-26 09:00 | or 2026-12-25 21:00")
    #expect(describe(parse("at 9", at: "2026-12-25 14:00")) == "2026-12-25 21:00 | or 2026-12-26 09:00")
    #expect(describe(parse("at 9", at: "2026-12-25 08:00")) == "2026-12-25 09:00")
    #expect(describe(parse("chiều nay", at: "2026-12-25 16:00")) == "2026-12-25 15:00 | or 2026-12-25 17:00 | past")
    #expect(describe(parse("tối nay", at: "2026-12-25 23:30")) == "2026-12-25 20:00 | or 2026-12-26 20:00 | past")
    // On Friday morning "thứ 6 15h" is this afternoon, or in a week.
    #expect(describe(parse("thứ 6 15h", at: "2026-12-25 08:00")) == "2026-12-25 15:00 | or 2027-01-01 15:00")
    // Said after midnight, "1h đêm nay" is in an hour.
    #expect(describe(parse("1h đêm nay", at: "2026-12-26 00:10")) == "2026-12-26 01:00")
    #expect(describe(parse("cuối tuần", at: "2026-12-26 10:00")) == "2026-12-27 09:00")
    #expect(describe(parse("cuối tuần", at: "2026-12-27 10:00")) == "2027-01-02 09:00 | or 2027-01-03 09:00")
    // A time that is now has passed.
    #expect(describe(parse("22h")) == "2026-12-26 22:00")
}

@Test func yearBoundariesAndLeapYears() {
    #expect(describe(parse("mai 14h", at: "2026-12-31 10:00")) == "2027-01-01 14:00")
    #expect(describe(parse("mai 14h", at: "2028-02-28 10:00")) == "2028-02-29 14:00")
    #expect(describe(parse("ngày 28/12", at: "2027-01-05 10:00")) == "2026-12-28 09:00 | or 2027-12-28 09:00 | past")
    #expect(describe(parse("1 tháng nữa 14h", at: "2027-01-31 10:00")) == "2027-02-28 14:00")
    #expect(describe(parse("ngày 31", at: "2027-01-31 10:00")) == "2027-03-31 09:00")
    #expect(describe(parse("ngày 31 hàng tháng", at: "2027-01-31 10:00")) == "2027-02-28 09:00 | monthly:31")
    #expect(describe(parse("5/3 năm sau", at: "2027-01-05 10:00")) == "2028-03-05 09:00")
    #expect(describe(parse("29/2 hàng năm", at: "2027-01-31 10:00")) == "2027-02-28 09:00 | yearly:29/2")
}

@Test func summerTime() {
    let zone = "America/New_York"
    // The clocks jump from 2:00 to 3:00 on 14 March 2027.
    #expect(describe(parse("tomorrow at 2:30am", at: "2027-03-13 12:00", zone: zone), zone: zone) == "2027-03-14 03:30")
    #expect(describe(parse("tomorrow 9am", at: "2027-03-13 12:00", zone: zone), zone: zone) == "2027-03-14 09:00")
    // Two hours are two hours.
    #expect(describe(parse("in 2 hours", at: "2027-03-14 01:30", zone: zone), zone: zone) == "2027-03-14 04:30")
    // 1:30 comes twice on 7 November; the first one counts.
    let twice = parse("tomorrow at 1:30am", at: "2027-11-06 12:00", zone: zone)!.reminder.due
    #expect(twice == ISO8601DateFormatter().date(from: "2027-11-07T05:30:00Z"))
}

@Test func aBuddhistCalendarChangesNothing() {
    var buddhist = Calendar(identifier: .buddhist)
    buddhist.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
    let now = formatter("Asia/Ho_Chi_Minh").date(from: friday)!
    #expect(describe(ReminderParser.parse("30/12 lúc 14h", now: now, calendar: buddhist)) == "2026-12-30 14:00")
}

@Test func decomposedTextIsReadTheSame() {
    let text = "🍊 Nhắc tôi 9h tối mai gọi mẹ".decomposedStringWithCanonicalMapping
    #expect(describe(parse(text)) == "2026-12-26 21:00")
    #expect(understood(text) == "9h tối mai")
    #expect(ReminderParser.asksToBeReminded(text))
}

@Test func asking() {
    for text in ["nhắc tôi 9h", "Nhắc mua sữa", "nhac toi mua sua", "NHẮC TÔI", "remind me", "Remind Lan at 9", "Đừng quên gọi mẹ"] {
        #expect(ReminderParser.asksToBeReminded(text), "\(text)")
    }
    for text in ["", "nhạc hay quá", "nhac tre", "mua sữa", "9h tối mai", "remaining work"] {
        #expect(!ReminderParser.asksToBeReminded(text), "\(text)")
    }
}

/// It runs while a person types. The bound is loose, for a debug build on a busy machine.
@Test func fastEnoughToTypeAlong() {
    let text = "Họp với chị Mai và anh Ba về hợp đồng số 305, giá 9h30k, mang theo 3 kg cam, 5/10 điểm, năm người, "
        + "gọi 0912 345 678 rồi sang nhà bà lấy hồ sơ, xong thì về văn phòng gửi thư cho khách lúc 14h ngày 30/12"
    #expect(text.utf16.count > 190)
    let time = ContinuousClock().measure { for _ in 0..<50 { _ = parse(text) } } / 50
    #expect(time < .milliseconds(20), "\(time)")
}

@Test(arguments: [
    ("mùng 5", false, true), ("giao thừa", true, false), ("rằm này", true, false), ("mai 9h", false, false),
    // The 15th of the month before last has passed, the next one is lunar too.
    ("rằm tháng 11 9h", true, true),
])
func theAlternativeSaysWhichCalendarItIsIn(text: String, isLunar: Bool, isAlternativeLunar: Bool) throws {
    let match = try #require(parse(text))
    #expect(match.isLunar == isLunar)
    #expect(match.isAlternativeLunar == isAlternativeLunar)
}
