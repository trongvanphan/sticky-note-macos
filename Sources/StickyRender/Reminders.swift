import AppKit
import StickyApp
import StickyCore

/// The bell, the chip, the banner and the form, in both languages.
@MainActor
enum Reminders {
    static let vietnamese = URL(fileURLWithPath: #filePath)
        .appendingPathComponent("../../../Resources/vi.lproj").standardizedFileURL

    static func draw(in scene: Scene) {
        for dark in [false, true] {
            for isVietnamese in [false, true] {
                let name = "\(isVietnamese ? "vi" : "en")-\(dark ? "dark" : "light")"
                let pictures = ReminderPictures(dark: dark, strings: isVietnamese ? vietnamese : nil)
                scene.save("reminder-notes-" + name, size: CGSize(width: 1180, height: 620), dark: dark) {
                    notes(isVietnamese, pictures, $0)
                }
                scene.save("reminder-forms-" + name, size: CGSize(width: 1060, height: 660), dark: dark) {
                    forms(isVietnamese, pictures, $0)
                }
                scene.save("reminder-library-" + name, size: CGSize(width: 820, height: 480), dark: dark) {
                    library(isVietnamese, pictures, $0)
                }
                scene.save("reminder-upcoming-" + name, size: CGSize(width: 960, height: 1340), dark: dark) {
                    upcoming(isVietnamese, pictures, $0)
                }
            }
        }
    }

    private static func notes(_ vi: Bool, _ pictures: ReminderPictures, _ scene: Scene) {
        func draw(_ paper: Paper, _ text: String, _ words: String, _ state: ReminderPictures.State, x: CGFloat, y: CGFloat,
                  size: CGSize = CGSize(width: 260, height: 240), isCollapsed: Bool = false, controls: Bool = false) {
            var sample = Sample(paper: paper, text: text, size: size)
            sample.isCollapsed = isCollapsed
            pictures.note(sample.note, body: sample.body, words: words, state, showsControls: controls)
                .map { scene.draw($0, at: CGPoint(x: x, y: y), isActive: state != .set) }
        }
        let list = vi ? "**Việc tuần này**\n- [x] Gia hạn hộ chiếu\n- [x] Đặt vé tàu đi Huế\n- [ ] Nộp tiền điện\n- [ ] Khám răng cho bé"
            : "**This week**\n- [x] Water the plants\n- [x] Call grandma\n- [ ] Pay the electricity\n- [ ] Dentist for Linh"
        let ask = vi ? "**Giỗ ông**\nMua hoa, trái cây, nhang\n\nnhắc tôi 9h tối mai gọi mẹ"
            : "**Mum**\nAsk about the recipe\n\nremind me to call at 9pm tomorrow"
        let long = vi ? "Một ghi chú dài vừa đủ để chữ chạm đến đáy tờ giấy.\n\nDòng bốn\nDòng năm\nDòng sáu\nDòng bảy\nnhắc tôi 14h thứ 4 họp nhóm, nhắc trước 1 ngày"
            : "A note just long enough for its text to reach the bottom of the paper.\n\nLine five\nLine six\nLine seven\nmeeting Wednesday 2pm, remind me a day before"
        let meet = vi ? "Họp với chị Lan\n- mang hợp đồng\n- hỏi về tháng Hai" : "Meeting with Lan\n- bring the contract\n- ask about February"
        draw(.mint, list, vi ? "9h tối mai" : "9pm tomorrow", .set, x: 40, y: 36)
        draw(.sky, list, vi ? "9h tối mai" : "9pm tomorrow", .set, x: 320, y: 36, controls: true)
        draw(.yellow, ask, vi ? "9h tối mai" : "9pm tomorrow", .chip, x: 600, y: 36)
        draw(.peach, long, vi ? "14h thứ 4, nhắc trước 1 ngày" : "wednesday 2pm, remind me a day before", .chip, x: 880, y: 36, controls: true)
        draw(.pink, meet, vi ? "9h sáng thứ 4" : "wednesday 9am", .early, x: 40, y: 312)
        draw(.graphite, list, vi ? "thứ 6 tuần này" : "this friday", .reading, x: 320, y: 312, controls: true)
        draw(.lilac, meet, vi ? "thứ 6 tuần này" : "this friday", .late, x: 600, y: 312, size: CGSize(width: 180, height: 190))
        draw(.sand, meet, vi ? "9h tối mai" : "9pm tomorrow", .due, x: 800, y: 312, size: CGSize(width: 160, height: 90))
        draw(.sand, ask, vi ? "9h tối mai" : "9pm tomorrow", .chip, x: 980, y: 312, size: CGSize(width: 160, height: 90))
        for (index, controls) in [false, true].enumerated() {
            draw(.yellow, ask, "5/1", .set, x: 800, y: 430 + CGFloat(index) * 44, isCollapsed: true, controls: controls)
        }
        draw(.pink, vi ? "Khám răng cho bé ở phòng khám quận Ba" : "Dentist appointment for Linh, bring the card",
             vi ? "9h tối mai" : "9pm tomorrow", .set, x: 800, y: 518, isCollapsed: true, controls: true)
        draw(.pink, vi ? "Khám răng" : "Dentist", vi ? "9h tối mai" : "9pm tomorrow", .set, x: 1080 - 100, y: 562,
             size: CGSize(width: 160, height: 90), isCollapsed: true, controls: true)
    }

    private static func library(_ vi: Bool, _ pictures: ReminderPictures, _ scene: Scene) {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("StickyRender-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        // A folder of its own is never in use, and an empty picture would show any other failure.
        guard let store = try? NoteStore(home: home) else { return }
        let words = vi ? ["9h tối mai", nil, "rằm này", "23h", nil, "cuối tháng"] : ["9pm tomorrow", nil, "on the 5th", "23:00", nil, "end of the month"]
        for (index, word) in words.enumerated() {
            let sample = Sample.paper(Paper.allCases[index])
            store.create(Note(created: Date(timeIntervalSince1970: 1_798_200_000 - Double(index) * 40_000), paper: sample.paper,
                              isOpen: index % 3 != 1, reminder: word.flatMap(pictures.reminder)), body: sample.body)
        }
        store.flush()
        pictures.library(store: store, size: NSSize(width: 740, height: 400)).map { scene.draw($0, at: CGPoint(x: 40, y: 30), isActive: true) }
    }

    private static func upcoming(_ vi: Bool, _ pictures: ReminderPictures, _ scene: Scene) {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("StickyRender-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        guard let store = try? NoteStore(home: home) else { return }
        let words = vi ? ["9h tối thứ 6 tuần này", "23h", "9h sáng mai", "cách ngày 20h", "thứ 2 hàng tuần 8h30", "10/3 âm lịch hàng năm, nhắc trước 3 ngày", "20/6"]
            : ["this friday at 9pm", "23:00", "9am tomorrow", "every other day at 8pm", "every monday at 8:30", "every year on 10/2", "20/6"]
        for (index, word) in words.enumerated() {
            let sample = Sample.paper(Paper.allCases[index])
            store.create(Note(paper: sample.paper, isOpen: index % 3 != 1, reminder: pictures.reminder(word)), body: sample.body)
        }
        store.flush()
        pictures.library(store: store, showsUpcoming: true, size: NSSize(width: 880, height: 1260)).map { scene.draw($0, at: CGPoint(x: 40, y: 30), isActive: true) }
    }

    private static func forms(_ vi: Bool, _ pictures: ReminderPictures, _ scene: Scene) {
        let papers: [Paper] = [.yellow, .sky, .pink, .mint, .graphite, .peach, .lilac, .sand]
        let words = vi ? ["", "mai 9h", "rằm này", "9h tối nay", "giỗ ông 10/3 âm hàng năm, nhắc trước 3 ngày", "mua sữa", "mùng 5", ""]
            : ["", "tomorrow at 9", "10/2/2027", "tonight at 9", "every Monday morning, remind me 30 minutes before", "buy milk", "next Sunday", ""]
        var y: [CGFloat] = [30, 30, 30]
        for (index, text) in words.enumerated() {
            let current = index == 7 || index == 4 ? pictures.reminder(vi ? "rằm hàng tháng" : "weekdays at 8:30") : nil
            guard let form = pictures.form(text, paper: papers[index], current: current, isDenied: index == 7 || index == 2) else { continue }
            let column = y.firstIndex(of: y.min()!)!
            scene.draw(form, at: CGPoint(x: 40 + CGFloat(column) * 340, y: y[column]), isActive: true)
            y[column] += form.size.height + 28
        }
    }
}
