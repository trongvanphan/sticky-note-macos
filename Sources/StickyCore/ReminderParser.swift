import Foundation

public struct ReminderMatch: Equatable, Sendable {
    public var reminder: Reminder
    /// The other reading worth offering.
    public var alternative: Date?
    /// The phrase named a day and time that have passed; `alternative` is then the next possible time.
    public var isPast: Bool
    public var isLunar: Bool
    /// "Mùng 5" can be the fifth of either calendar.
    public var isAlternativeLunar = false
    /// "Mai", "thứ 2": the words say from which day on, and not only how often.
    public var namesDay = false
    /// UTF-16 range of the words that were understood.
    public var range: NSRange

    public init(reminder: Reminder, alternative: Date? = nil, isPast: Bool = false, isLunar: Bool = false, range: NSRange) {
        self.reminder = reminder
        self.alternative = alternative
        self.isPast = isPast
        self.isLunar = isLunar
        self.range = range
    }
}

/// Reads "nhắc tôi 9h tối mai" and "remind me at 9pm tomorrow". Behaviour: context/04-data/reminder-phrases.md.
///
/// Three steps, in this order below: the text becomes words and numbers (`Token`); a `Reader` finds the pieces that
/// speak of time ("9h", "tối", "mai") and joins those that belong together; a `Resolver` turns them into a date.
public enum ReminderParser {
    /// Whether the text asks for a reminder: "nhắc", "nhac toi", "remind" and the like.
    public static func asksToBeReminded(_ text: String) -> Bool {
        let reader = Reader(text)
        return reader.asks || reader.earlyNotice() != nil
    }

    /// The first time the text speaks of, or nil. `monthFirst` is how the system region writes dates such as 5/1; it is
    /// used for English text only.
    public static func parse(_ text: String, now: Date, calendar: Calendar, monthFirst: Bool = false) -> ReminderMatch? {
        let whole = Reader(text)
        func match(_ reader: Reader) -> (phrase: Phrase, match: ReminderMatch)? {
            var reader = reader
            reader.monthFirst = monthFirst && !whole.isVietnamese
            guard let phrase = reader.phrase(), var match = Resolver(now: now, clock: WallClock(calendar))
                .match(phrase, range: reader.range(phrase.tokens)) else { return nil }
            match.namesDay = phrase.day != nil
            return (phrase, match)
        }
        // "nhắc trước 3 ngày" says nothing about the day itself: the rest is read without it.
        let notice = whole.earlyNotice()
        // Longer than a notice can be, or two lengths. Without it, the phrase would be understood in part.
        if let notice, notice.early == nil { return nil }
        if let notice, let rest = match(Reader(text, without: notice.range)), !notice.isClock || rest.phrase.time != nil {
            var found = rest.match
            found.reminder.early = notice.early
            // Over already, and there is no next time that has it: nothing to promise.
            if found.reminder.recurrence == nil, found.alternative == nil,
               let time = found.reminder.notice(calendar: calendar), time <= now { found.reminder.early = nil }
            // With the word that asks: without it, the same words would not mean an early notice when they are read again.
            found.range = found.range.union(notice.asking)
            return found
        }
        return match(whole)?.match
    }
}

// MARK: - What a phrase can say

private enum Period: Equatable, Sendable {
    case morning, noon, afternoon, evening, night

    var defaultHour: Int {
        switch self {
        case .morning: 9
        case .noon: 12
        case .afternoon: 15
        case .evening: 20
        case .night: 23
        }
    }

    /// Hours still worth offering when the default hour has passed today.
    var laterHours: [Int] {
        switch self {
        case .morning: [11]
        case .afternoon: [17]
        case .evening: [23]
        case .noon, .night: []
        }
    }

    /// The hour of the day meant by a clock that shows `hour` (0 to 12). 24 and more is after midnight, the next day.
    func hour(_ hour: Int) -> Int {
        switch self {
        case .morning: hour % 12
        case .noon: hour <= 3 ? hour + 12 : hour
        case .afternoon: hour == 12 ? 12 : hour + 12
        case .evening, .night: hour % 12 < 5 ? hour % 12 + 24 : hour + 12
        }
    }
}

private struct ClockTime: Equatable, Sendable {
    var hour: Int
    var minute = 0
    /// "9h kém 15": minutes to take off.
    var less = 0
    /// Written as on a 24-hour clock: 21:00, 09:30, 0h.
    var isLiteral = false
    var isPM: Bool?
    /// "noon" and "midnight" say it themselves.
    var period: Period?
    var isEnglish = false
    /// `hour` counts from the midnight before, whatever part of the day the phrase names: see `settle`.
    var isSettled = false
    /// English "9" with nothing but a day behind it, and another word before it: it may count something after all.
    var isBare = false
    /// "22h đến 6h sáng mai": the day that follows is the one the range ends on.
    var startsDayBefore = false
}

private enum Week: Equatable, Sendable {
    /// The next one to come, today included.
    case nearest
    case this
    case after(Int)
    /// English "next Sunday": next week's, though some mean the nearest.
    case englishNext
}

/// Weekdays count from 0, Monday. Months given as `ahead` count from the current one.
private enum DayName: Equatable, Sendable {
    case fromToday(Int)
    case after(days: Int, months: Int)
    case weekday(Int, Week)
    case week(Int)
    case weekend(Int)
    case monthDay(Int, ahead: Int?)
    case monthEnd(ahead: Int?)
    case nextMonth
    /// A year below 100 counts from this one: 1 is next year.
    case date(day: Int, month: Int, year: Int?)
    case endOfMonth(Int, year: Int?)
    case lunarMonthDay(Int, ahead: Int?)
    case lunarDate(day: Int, month: Int, isLeap: Bool, year: Int?)
    case lunarNewYearsEve

    var isLunar: Bool {
        switch self {
        case .lunarMonthDay, .lunarDate, .lunarNewYearsEve: true
        default: false
        }
    }

    var isDate: Bool {
        switch self {
        case .monthDay, .date: true
        default: isLunar
        }
    }

    /// Whether "every" can stand before it.
    var canRepeat: Bool {
        switch self {
        case .weekday(_, .nearest), .weekend(0), .monthEnd: true
        default: isDate
        }
    }
}

private enum Cycle: Equatable, Sendable {
    case day, days(Int), weekdays, week(Int), month, year
    /// "every", and what it repeats follows from the rest: a weekday, a date, or a part of the day. 2 is "every other", and only of weekdays.
    case each(Int)

    /// It goes from day to day, whatever day it begins on.
    var countsDays: Bool {
        switch self {
        case .day, .days, .weekdays: true
        default: false
        }
    }
}

private extension EarlyNotice {
    /// A month is thirty days here, and shown as such.
    init?(_ elapsed: Elapsed) {
        let days = elapsed.days + 30 * elapsed.months + elapsed.seconds / 86_400
        self.init(rawValue: elapsed.seconds % 86_400 > 0 ? "\(elapsed.seconds / 60)m" : "\(days)d")
    }
}

private struct Elapsed: Equatable, Sendable {
    var seconds = 0, days = 0, months = 0
}

// MARK: - Words and numbers

private struct Token {
    enum Kind { case word, number, symbol, lineBreak }
    var kind: Kind
    /// Lowercase, composed.
    var text: String
    /// Without accents.
    var bare: String
    var start: Int
    var end: Int
    /// Nothing between this token and the one before.
    var isGlued: Bool
    var isCapitalized = false
    var isAccented: Bool { text != bare }
    var number: Int? { kind == .number && text.utf8.count <= 6 ? Int(text) : nil }

    static func split(_ text: String) -> [Token] {
        var tokens: [Token] = [], offset = 0, glued = false, buffer = ""
        var kind = Kind.symbol, start = 0
        func isPart(_ character: Character) -> Kind? {
            if character.isASCII, character.isNumber { return .number }
            return character.isLetter ? .word : nil
        }
        func close() {
            guard !buffer.isEmpty else { return }
            tokens.append(Token(kind, buffer, start: start, end: offset, isGlued: glued))
            buffer = ""
            glued = true
        }
        let characters = Array(text)
        for (index, character) in characters.enumerated() {
            let length = character.utf16.count
            defer { offset += length }
            // o'clock, New Year's
            let isApostrophe = (character == "'" || character == "’") && kind == .word && !buffer.isEmpty
                && index + 1 < characters.count && characters[index + 1].isLetter
            if let part = isApostrophe ? .word : isPart(character) {
                if part != kind { close() }
                if buffer.isEmpty { (kind, start) = (part, offset) }
                buffer.append(isApostrophe ? "'" : character)
                continue
            }
            close()
            if character.isNewline || !character.isWhitespace {
                kind = character.isNewline ? .lineBreak : .symbol
                start = offset
                tokens.append(Token(kind, String(character), start: start, end: offset + length, isGlued: glued))
            }
            glued = !character.isWhitespace
        }
        close()
        return tokens
    }

    init(_ kind: Kind, _ raw: String, start: Int, end: Int, isGlued: Bool) {
        (self.kind, self.start, self.end, self.isGlued) = (kind, start, end, isGlued)
        text = kind == .word ? raw.lowercased().precomposedStringWithCanonicalMapping : raw
        bare = kind == .word ? Self.removeAccents(text) : text
        // "Mai", but not "MAI": capitals throughout say nothing.
        isCapitalized = kind == .word && raw.first!.isUppercase && (raw.count == 1 || raw != raw.uppercased())
    }

    static func removeAccents(_ text: String) -> String {
        guard text.utf8.contains(where: { $0 >= 0x80 }) else { return text }
        var bare = String.UnicodeScalarView()
        for scalar in text.decomposedStringWithCanonicalMapping.unicodeScalars
        where scalar.properties.generalCategory != .nonspacingMark {
            bare.append(scalar == "đ" ? "d" : scalar)
        }
        return String(bare)
    }
}

/// Phrases and what they mean. Alternatives are separated by `|`; of several that fit, the longest wins.
private struct Table<Value: Sendable>: Sendable, ExpressibleByDictionaryLiteral {
    struct Word: Sendable { var text, bare: String }
    private var entries: [String: [(words: [Word], value: Value)]] = [:]

    init(dictionaryLiteral elements: (String, Value)...) { self.init(elements) }

    init(_ elements: [(String, Value)]) {
        for (phrases, value) in elements {
            for phrase in phrases.split(separator: "|") {
                let words = phrase.split(separator: " ").map {
                    let text = String($0).precomposedStringWithCanonicalMapping
                    return Word(text: text, bare: Token.removeAccents(text))
                }
                var list = entries[words[0].bare] ?? []
                list.insert((words, value), at: list.firstIndex { $0.words.count < words.count } ?? list.count)
                entries[words[0].bare] = list
            }
        }
    }

    subscript(first: String) -> [(words: [Word], value: Value)] { entries[first] ?? [] }
}

// MARK: - Vocabulary

private enum Words {
    static let requests: Table<Bool> = [
        "nhắc|nhắc tôi|nhắc mình|nhắc em|nhắc anh|nhắc chị|nhắc tớ|nhắc con|nhắc nhở|nhắc nhở tôi|nhắc cho tôi": true,
        "đừng quên|báo thức|remind|remind me|reminds me|reminder|don't forget|do not forget|wake me|alert me": true,
    ]
    static let numbers: Table<Int> = {
        let ones = ["", "một", "hai", "ba", "bốn", "năm", "sáu", "bảy", "tám", "chín"]
        let tens = [1: "mười", 2: "hai mươi", 3: "ba mươi", 4: "bốn mươi", 5: "năm mươi"]
        var list: [(String, Int)] = (1...9).map { (ones[$0], $0) } + [("tư", 4), ("bẩy", 7)]
        let english = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
        list += english.enumerated().map { ($1, $0 + 1) } + [("fifteen", 15)]
        for (ten, name) in [(20, "twenty"), (30, "thirty"), (40, "forty"), (50, "fifty")] {
            list.append((name, ten))
            for one in 1...9 { list.append(("\(name) \(english[one - 1])", ten + one)) }
        }
        for (ten, name) in tens {
            list.append((name, ten * 10))
            for one in 1...9 { list.append(("\(name) \(ones[one])", ten * 10 + one)) }
            list += [("\(name) lăm", ten * 10 + 5), ("\(name) mốt", ten * 10 + 1), ("\(name) tư", ten * 10 + 4)]
        }
        return Table(list)
    }()

    static let periods: Table<Period> = [
        "sáng|sáng sớm|morning|in the morning": .morning, "trưa": .noon,
        "chiều|afternoon|in the afternoon": .afternoon,
        // English "night" is when people are still up: 20:00, like "tối".
        "tối|chiều tối|evening|night|in the evening|at night": .evening, "đêm|khuya": .night,
    ]
    static let longPeriods: Table<Period> = [
        "buổi sáng": .morning, "buổi trưa": .noon, "buổi chiều": .afternoon, "buổi tối": .evening,
    ]
    static let todayPeriods: Table<Period> = [
        "tonight": .evening, "this morning": .morning, "this afternoon": .afternoon, "this evening": .evening,
    ]
    static let relativeDays: Table<Int> = [
        "hôm nay|bữa nay|today|nay": 0, "mai|ngày mai|sớm mai|tomorrow|tmr|tmrw": 1,
        "ngày kia|mốt|ngày mốt|bữa mốt|day after tomorrow|the day after tomorrow": 2, "ngày kìa": 3,
    ]
    static let past: Table<Bool> = [
        "hôm qua|hôm kia|hôm trước|hôm nọ|tối qua|đêm qua|sáng qua|chiều qua|trưa qua|tuần trước|tuần qua": true,
        "tháng trước|tháng qua|năm ngoái|năm trước|yesterday|last night|last week|last month|last year|ago": true,
    ]
    static let weekdays: Table<Int> = [
        "thứ hai|thứ 2|monday": 0, "thứ ba|thứ 3|tuesday": 1, "thứ tư|thứ 4|wednesday": 2,
        "thứ năm|thứ 5|thursday": 3, "thứ sáu|thứ 6|friday": 4, "thứ bảy|thứ bẩy|thứ 7|saturday": 5,
        "chủ nhật|chúa nhật|sunday": 6,
    ]
    /// Only in a list, where they repeat: "Mondays and Thursdays".
    static let pluralWeekdays: Table<Int> = [
        "mondays": 0, "tuesdays": 1, "wednesdays": 2, "thursdays": 3, "fridays": 4, "saturdays": 5, "sundays": 6,
    ]
    static let untilWeekday: Table<Bool> = ["đến|tới|to|until|till|through|thru": true]
    static let shortWeekdays: Table<Int> = [
        "t 2": 0, "t 3": 1, "t 4": 2, "t 5": 3, "t 6": 4, "t 7": 5, "cn": 6,
    ]
    static let shortEnglishWeekdays: Table<Int> = [
        "mon": 0, "tue|tues": 1, "wed": 2, "thu|thur|thurs": 3, "fri": 4, "sat": 5, "sun": 6,
    ]
    static let beforeWeekday: Table<Week?> = [
        "next": .englishNext, "this": .this, "coming|this coming": .nearest, "last|past|previous": nil,
    ]
    static let afterWeekday: Table<Week?> = [
        "tuần sau nữa|tuần tới nữa|after next": .after(2), "tuần sau|tuần tới|next week": .after(1),
        "tuần này|this week": .this, "này|tới": .nearest, "tuần trước|tuần qua|last week": nil,
    ]

    struct Span: Sendable {
        var day: DayName
        var period: Period?
        var cycle: Cycle?
        init(_ day: DayName, _ period: Period? = nil, every cycle: Cycle? = nil) {
            (self.day, self.period, self.cycle) = (day, period, cycle)
        }
    }
    static let spans: Table<Span> = [
        "cuối tuần|cuối tuần này|this weekend|the weekend|this coming weekend": Span(.weekend(0)),
        "every weekend": Span(.weekend(0), every: .each(1)),
        "every other weekend": Span(.weekend(0), every: .each(2)),
        "cuối tuần sau|cuối tuần tới|next weekend": Span(.weekend(1)),
        "cuối tuần sau nữa|cuối tuần tới nữa|weekend after next": Span(.weekend(2)),
        "đầu tuần": Span(.weekday(0, .nearest)),
        "tuần sau|tuần tới|đầu tuần sau|đầu tuần tới|next week|early next week": Span(.week(1)),
        "beginning of next week|start of next week": Span(.week(1)),
        "tuần sau nữa|tuần tới nữa|đầu tuần sau nữa|week after next": Span(.week(2)),
        "giữa tuần sau|giữa tuần tới|middle of next week": Span(.weekday(2, .after(1))),
        "end of the week|end of this week|end of week": Span(.weekday(4, .nearest)),
        "end of next week|late next week": Span(.weekday(4, .after(1))),
        "cuối tháng|end of the month|end of month": Span(.monthEnd(ahead: nil)),
        "cuối tháng này|end of this month": Span(.monthEnd(ahead: 0)),
        "cuối tháng sau|cuối tháng tới|end of next month|late next month": Span(.monthEnd(ahead: 1)),
        "cuối mỗi tháng|cuối hàng tháng|end of every month|end of each month": Span(.monthEnd(ahead: nil), every: .month),
        "đầu mỗi tháng|đầu hàng tháng": Span(.monthDay(1, ahead: nil), every: .month),
        "đầu tháng": Span(.monthDay(1, ahead: nil)), "giữa tháng": Span(.monthDay(15, ahead: nil)),
        "đầu tháng này": Span(.monthDay(1, ahead: 0)), "giữa tháng này": Span(.monthDay(15, ahead: 0)),
        "đầu tháng sau|đầu tháng tới|early next month": Span(.monthDay(1, ahead: 1)),
        "beginning of next month|start of next month|first of next month": Span(.monthDay(1, ahead: 1)),
        "giữa tháng sau|giữa tháng tới|middle of next month": Span(.monthDay(15, ahead: 1)),
        "tháng sau|tháng tới|next month": Span(.nextMonth),
        "cuối năm|cuối năm nay|end of the year|end of year": Span(.date(day: 31, month: 12, year: nil)),
        "đầu năm sau|đầu năm tới": Span(.date(day: 1, month: 1, year: nil)),
        "new year's eve": Span(.date(day: 31, month: 12, year: nil), .evening),
        "new year's day": Span(.date(day: 1, month: 1, year: nil)),
        "giao thừa|đêm giao thừa|tối giao thừa": Span(.lunarNewYearsEve, .evening),
    ]

    static let cycles: Table<Cycle> = [
        "hàng ngày|hằng ngày|mỗi ngày|every day|each day|everyday|daily": .day,
        "cách ngày|cách nhật": .days(2),
        "hàng tuần|hằng tuần|mỗi tuần|every week|each week|weekly": .week(1),
        "cách tuần|every other week|biweekly": .week(2),
        "hàng tháng|hằng tháng|mỗi tháng|every month|each month|of every month|of each month|monthly": .month,
        "hàng năm|hằng năm|mỗi năm|every year|each year|yearly|annually": .year,
        "weekdays|on weekdays|every weekday|ngày trong tuần|các ngày trong tuần": .weekdays,
    ]
    static let each: Table<Int> = ["mỗi|hằng|every|each": 1, "every other|every second": 2]
    /// "every 2 nights"
    static let nights: Table<Period> = ["mornings": .morning, "afternoons": .afternoon, "evenings|nights": .evening]
    /// "cách ngày cưới hai tuần": the distance to a day, and no repetition.
    static let namedDays: Set<String> = [
        "cưới", "sinh", "thi", "giỗ", "lễ", "tết", "hẹn", "đám", "dự", "hết", "khởi", "khai", "ra", "về", "nhập", "nghỉ",
    ]
    /// They ask only when an early notice follows. `false`: not in the middle of a sentence, where a customer may "báo trước 3 ngày".
    static let tells: Table<Bool> = [
        "nhắc|báo tôi|báo mình|báo em|báo cho tôi|báo cho mình|báo cho em": true, "báo": false,
    ]
    static let before: Table<Bool> = ["before|early|earlier|ahead|ahead of time|in advance|beforehand|prior|prior to|before that": true]
    static let nightly: Table<Period> = ["hàng sáng": .morning, "hàng tối": .evening, "hàng đêm": .night]

    static let monthNames: Table<Int> = [
        "january|jan": 1, "february|feb": 2, "march|mar": 3, "april|apr": 4, "may": 5, "june|jun": 6, "july|jul": 7,
        "august|aug": 8, "september|sep|sept": 9, "october|oct": 10, "november|nov": 11, "december|dec": 12,
    ]
    /// How many months ahead; nil has passed.
    static let whichMonth: Table<Int?> = [
        "tháng này|of this month": 0, "tháng sau|tháng tới|of next month": 1, "tháng trước|of last month": nil,
    ]
    static let whichYear: Table<Int> = ["năm nay|this year": 0, "năm sau|năm tới|sang năm|next year": 1]
    static let lunarMonths: Table<Int> = ["tháng giêng": 1, "tháng chạp": 12]
    static let calendars: Table<Bool> = ["âm|âm lịch|al": true, "dương|dương lịch|dl": false]

    enum Unit: Sendable { case second, minute, hour, clockHour, day, week, month, year }
    static let units: Table<Unit> = [
        "giây|second|seconds|sec|secs": .second, "phút|p|ph|'|minute|minutes|min|mins": .minute,
        "tiếng|tiếng đồng hồ|hour|hours|hr|hrs": .hour, "h|giờ": .clockHour,
        "ngày|hôm|bữa|day|days": .day, "tuần|week|weeks": .week, "tháng|month|months": .month, "năm|year|years": .year,
    ]
    static let half: Table<Bool> = ["nửa|half a|half an|half": true]
    static let andHalf: Table<Bool> = ["rưỡi|rưởi|and a half": true]
    /// "nửa" for "nữa" is a common slip.
    static let fromNow: Table<Bool> = ["nữa|nửa|from now|from today": true]
    static let lasting: Table<Bool> = ["nữa|trước|liền|liên tục|đồng hồ|ago": true, "trước khi": false]
    static let noon: Table<Bool> = ["noon|midday|giữa trưa": true]
    static let midnight: Table<Bool> = ["midnight|nửa đêm|giữa đêm": true]
    static let at: Table<Bool> = ["lúc|at|at about|at around|lúc khoảng": true]
    static let to: Table<Bool> = ["-|–|—|đến|tới|to|until|till": true]

    /// Phrases with a time word in them that do not speak of a time. False: only in a text with accents, because without
    /// them the same letters are ordinary words, "tối nay", "mai mời khách", "nhắc cháu mai …".
    static let idioms: Table<Bool> = [
        "mai mốt|mai kia|nay mai|sao mai|hoa mai|cây mai|tương lai mai": true,
        "mai sau|ban mai|cành mai|chậu mai|mai vàng|mai mối|mai táng|mai rùa|mai châu|mai linh|mai thúy": false,
        "hoàng mai|bạch mai|tới nay|mấy hôm nay|mấy ngày nay|mấy bữa nay": false,
        "hiện nay|ngày nay|lâu nay|xưa nay|năm nay|đến nay": true,
        "từ đó tới nay|từ trước tới nay|từ xưa tới nay|từ nhỏ tới nay": true,
        "cho tôi|gọi tôi|giúp tôi|báo tôi|với tôi|của tôi|gọi cho tôi|tôi cần|tôi phải|tôi sẽ": true,
        "good morning|good afternoon|good evening|good night|black friday|24 / 7|chào buổi sáng": true,
    ]
    /// Between a day and what repeats from it on.
    static let joinsRepetition: Set<String> = [
        ",", "and", "then", "starting", "start", "beginning", "from", "after", "that", "first", "one",
        "bắt", "đầu", "kể", "rồi", "sau", "đó", "bat", "dau", "ke", "roi", "do",
    ]
    static let ends: Set<String> = ["until", "till"]
    /// Before a day that is left out of a repetition. We cannot do that.
    static let exceptions: Table<Bool> = [
        "trừ|trừ ra|ngoại trừ|không tính|không kể|except|except on|except for|excluding|but not|but not on": true,
    ]
    static let holidays: Set<String> = ["ngày", "ngay", "lễ", "le", "tết", "tet", "holidays", "weekends"]
    static let leadIns: Set<String> = ["lúc", "vào", "từ", "khoảng", "đúng", "trong", "at", "on", "by", "from"]
    /// Words that may stand between two pieces that belong together.
    static let links: Set<String> = ["lúc", "vào", "ngày", "của", "từ", "khoảng", "at", "on", "of", "in", "the", "from", "(", "-"]
    static let and: Set<String> = ["và", "va", "and", "&", ","]
    /// After these a number of hours is how long, not when.
    static let howLong: Set<String> = ["trong", "mất", "suốt", "vòng", "dài", "mỗi", "cách", "hơn", "for", "within", "every"]
    static let titles: Set<String> = [
        "chị", "anh", "em", "cô", "chú", "bác", "dì", "cậu", "mợ", "thím", "bé", "ông", "bà", "cụ", "ms", "mr", "mrs",
        "chi", "co", "chu", "bac", "cau", "be", "miss",
    ]
    /// "lần thứ hai" is the second time.
    static let ordinals: Set<String> = [
        "lần", "người", "đứng", "xếp", "hạng", "trí", "con", "bài", "câu", "tầng", "bước", "chương", "tập", "phần", "điều",
        "lớp", "đời", "giải", "kỳ", "vòng", "hiệp", "cái", "ga", "terminal", "tòa", "toà", "lô", "block", "khu", "cửa",
    ]
    /// A number in front of one of these counts something.
    static let measures: Set<String> = [
        "điểm", "người", "kg", "g", "gr", "km", "m", "cm", "mm", "lít", "ml", "l", "ly", "cốc", "chai", "lon", "quả", "trái",
        "thìa", "muỗng", "củ", "bát", "chén", "cái", "chiếc", "hộp", "gói", "bịch", "miếng", "lạng", "ký", "kí", "cân",
        "phần", "lần", "viên", "bữa", "tiếng", "giờ", "phút", "giây", "ngày", "tuần", "tháng", "buổi", "trang", "tuổi", "tấm",
        "việc", "viec",
        "triệu", "nghìn", "ngàn", "trăm", "tỷ", "tỉ", "đồng", "k", "tr", "usd", "vnd", "đ", "%", "$", "suất", "bộ", "đôi",
        "trieu", "nguoi", "diem", "lan", "vien", "coc", "nghin", "ngan", "phut", "tieng", "bua",
        "cup", "cups", "tsp", "tbsp", "oz", "lb", "lbs", "people", "points", "pieces", "items", "hours", "hour", "minutes",
        "days", "weeks", "months", "years", "times", "percent", "degrees", "miles", "dollars", "of", "inch", "inches",
    ]
    /// "ngõ 5/1", "tỉ số 3/1"
    static let addresses: Set<String> = [
        "ngõ", "ngách", "hẻm", "kiệt", "số", "so", "nhà", "phòng", "căn", "mã", "đơn", "lệ", "được", "đạt", "ngo", "ngach", "hem",
    ]
    static let streets: Set<String> = ["street", "st", "avenue", "ave", "road", "rd", "lane", "drive", "boulevard", "blvd"]
    static let afterOrdinal: Set<String> = [
        "floor", "street", "st", "avenue", "ave", "row", "page", "time", "day", "try", "attempt", "place", "level", "line",
        "grade", "anniversary", "birthday", "edition", "chapter", "one",
    ]
    /// "phòng 9 tối mai" is a room, tomorrow evening.
    static let numbered: Set<String> = ["phong", "lop", "so", "ban", "tang", "thang", "ngay", "doi", "nhom", "quan", "bai", "room"]
    /// The number after these is no hour: "Game 7 tonight", "take 5 tonight". For English only: "đi bus 7 sáng mai" is a time.
    static let counting: Set<String> = [
        "of", "all", "the", "number", "no", "x", "table", "gate", "flat", "apartment", "apt", "bus", "train", "flight",
        "platform", "line", "route", "track", "lane", "exit", "level", "stage", "step", "part", "episode", "episodes", "ep", "season",
        "chapter", "chapters", "ch", "page", "pages", "lesson", "lessons", "unit", "units", "question", "questions", "exercise",
        "exercises", "module", "volume", "book", "game", "round", "match", "week", "day", "month", "year", "grade", "class", "group",
        "team", "version", "ios", "macos", "windows", "iphone", "size", "top", "least", "about", "over", "under", "only",
        "take", "buy", "order", "pay", "print", "bring", "feed", "get", "make", "cook", "bake", "send", "read", "write", "do", "add",
        "pack", "grab", "need", "want", "invite", "pick", "sell", "run", "walk", "finish", "return", "ship", "post", "wash", "water",
    ]
    static let family: Set<String> = ["ong", "ba", "bo", "me", "cu", "co", "chu", "bac", "to", "noi", "ngoai", "cha"]
    /// Bare words that are no Vietnamese words of their own, so they are read even in a text with accents.
    static let onlyLazy: Set<String> = ["toi", "chieu", "trua", "nua", "gio", "tuan", "phut", "tieng", "nhac"]
    static let vietnamese: Set<String> = [
        "ngay", "luc", "mai", "nhac", "gio", "h", "sang", "chieu", "trua", "toi", "dem", "thang", "tuan", "mung", "hop",
        "hang", "moi", "nam", "nua", "goi", "di", "voi", "cho", "nha", "tien", "nop", "mua", "va", "cn", "tet",
    ]
    static let english: Set<String> = [
        "at", "on", "the", "tomorrow", "with", "and", "pm", "remind", "for", "next", "call", "meet", "meeting", "me", "my",
        "is", "of", "every", "from",
    ]
}

// MARK: - Finding the pieces

/// Tokens `from..<to`, and what they say.
private struct Piece {
    enum Strength {
        case alone
        /// Counts when the phrase has another piece, or the text asks for a reminder.
        case withOther
        /// Counts next to another piece, or when the text asks for a reminder.
        case nextToOther
        /// Counts only next to another piece.
        case onlyNextToOther
    }
    var from: Int
    var to: Int
    var strength = Strength.alone
    var day: DayName?
    /// All the days of "thứ 2, 4, 6", from 0, Monday; `day` is the first one named. Empty for a single day.
    var weekdays: [Int] = []
    /// The same words in the other calendar.
    var otherDay: DayName?
    var time: ClockTime?
    var period: Period?
    var cycle: Cycle?
    var elapsed: Elapsed?
    var isPast = false
    /// "trừ chủ nhật", "every other night"
    var isException = false
    /// Of the exceptions, "every other night". Beside a reminder with a day of its own it can be about something else.
    var isEveryOther = false
}

private struct Phrase {
    var tokens: Range<Int>
    var day: DayName?
    var weekdays: [Int] = []
    var otherDay: DayName?
    var time: ClockTime?
    var period: Period?
    var cycle: Cycle?
    var elapsed: Elapsed?

    /// Whether it says "every" of all its weekdays.
    var repeatsOnWeekdays: Bool {
        guard case .weekday(let first, .nearest)? = day, weekdays.first == first else { return false }
        return cycle == .each(1) || cycle == .week(1)
    }
}

private struct Reader {
    let tokens: [Token]
    let hasAccents: Bool
    let isVietnamese: Bool
    var monthFirst = false
    /// Whether "thứ 2 và thứ 4" is read as one piece: see `phrase()`.
    private var readsLists = false
    private(set) var asks = false
    /// Positions right after the words that ask, "nhắc tôi | tối gọi mẹ", with where those words begin.
    private var requests: [Int: Int] = [:]
    private var requestEnds: Set<Int> { Set(requests.keys) }

    init(_ text: String) {
        tokens = Token.split(text)
        hasAccents = tokens.contains(where: \.isAccented)
        // Words of both languages mix: "call Mai at 9", "gặp team at 9". The larger share decides.
        var share = tokens.contains { $0.kind == .word } ? 0 : 1
        for (index, token) in tokens.enumerated() where token.kind == .word {
            let isName = token.text == "mai" && token.isCapitalized && index > 0
            if token.isAccented || Words.vietnamese.contains(token.text) && !isName { share += 1 }
            if Words.english.contains(token.text) { share -= 1 }
        }
        isVietnamese = share > 0
        for index in tokens.indices {
            // "nhac" alone, without accents, is music.
            if let (_, next) = find(Words.requests, at: index), next > index + 1 || tokens[index].text != "nhac" {
                asks = true
                requests[next] = min(requests[next] ?? index, index)
            }
        }
    }

    /// The text with a gap, so that every position stays what it was.
    init(_ text: String, without range: NSRange) {
        self.init((text as NSString).replacingCharacters(in: range, with: String(repeating: " ", count: range.length)))
    }

    func range(_ range: Range<Int>) -> NSRange {
        let start = tokens[range.lowerBound].start
        return NSRange(location: start, length: tokens[range.upperBound - 1].end - start)
    }

    // MARK: Looking at tokens

    private func token(_ index: Int) -> Token? { tokens.indices.contains(index) ? tokens[index] : nil }
    private func text(_ index: Int) -> String { token(index)?.text ?? "" }
    private func isOne(of symbols: String, at index: Int) -> Bool {
        token(index).map { $0.kind == .symbol && symbols.contains($0.text) } ?? false
    }

    /// The value of the longest phrase that starts at `index`, and the position after it. Accents decide when they are
    /// there; a word without them is read with accents only in a text that has none.
    private func find<Value>(_ table: Table<Value>, at index: Int) -> (value: Value, next: Int)? {
        guard let first = token(index) else { return nil }
        for (words, value) in table[first.bare] where index + words.count <= tokens.count {
            let fits = words.indices.allSatisfy { offset in
                let token = tokens[index + offset], word = words[offset]
                return token.text == word.text || (token.text == word.bare && (!hasAccents || Words.onlyLazy.contains(word.bare)))
            }
            if fits { return (value, index + words.count) }
        }
        return nil
    }

    private func number(at index: Int) -> (value: Int, next: Int)? {
        if let value = token(index)?.number { return (value, index + 1) }
        return find(Words.numbers, at: index)
    }

    /// Whether something may start here: not in the middle of a word, a longer number, a path or a price.
    private func startsClean(_ index: Int) -> Bool {
        guard let token = token(index), token.isGlued, let before = self.token(index - 1) else { return true }
        return before.kind == .lineBreak || before.kind == .symbol && !"/.:_@#$+=-,".contains(before.text)
            || before.kind == .symbol && "-,:".contains(before.text) && self.token(index - 2)?.kind != .number
    }

    /// Whether something may end before `index`: "9h30" does not end in "9h30k", nor "9h" in "9h/ngày".
    private func endsClean(_ index: Int) -> Bool {
        guard let token = token(index), token.isGlued else { return true }
        if token.kind != .symbol { return token.kind == .lineBreak }
        if "/%$€₫".contains(token.text) { return false }
        let continues = self.token(index + 1).map { $0.isGlued && $0.kind == .number } ?? false
        let afterNumber = self.token(index - 1)?.kind == .number
        return !(continues && (afterNumber && ".:-,".contains(token.text) || text(index - 1) == "h" && ".:".contains(token.text)))
    }

    /// With a capital it is a name: "ngày 5 Trang cưới".
    private func isMeasure(_ index: Int) -> Bool {
        Words.measures.contains(text(index)) && !(tokens[index].isCapitalized && tokens[index].text.count > 1)
    }

    private func isLink(_ index: Int) -> Bool {
        Words.links.contains(text(index)) || !hasAccents && ["luc", "vao", "ngay", "tu"].contains(text(index))
    }

    private func endsSentence(_ index: Int) -> Bool {
        guard let token = token(index) else { return true }
        if token.kind == .lineBreak { return true }
        return ";!?".contains(token.text) || token.text == "." && !(self.token(index + 1)?.isGlued ?? false)
    }

    // MARK: From pieces to a phrase

    /// Several weekdays count only when they repeat. Without that, the text is read as if there were no lists.
    func phrase() -> Phrase? {
        if tokens.indices.contains(where: { weekdayList(at: $0) != nil }) {
            var lists = self
            lists.readsLists = true
            if let phrase = lists.firstPhrase(), phrase.repeatsOnWeekdays { return phrase }
        }
        return firstPhrase()
    }

    private func firstPhrase() -> Phrase? {
        let found = findPieces(), pieces = supported(found.filter { !$0.isException })
        var phrase: Phrase?, count = 0, stands = false, isTold = false
        /// Repetitions that were left out.
        var others: [Piece] = []
        func isEnough() -> Bool { phrase != nil && (stands || count > 1 || asks) }
        for (index, piece) in pieces.enumerated() {
            var piece = piece
            let end = phrase?.tokens.upperBound ?? piece.from
            if (end..<piece.from).contains(where: endsSentence) {
                // "I run every other day. Remind me tomorrow at 2pm": a habit, and then what is asked for.
                let isHabit = if case .days? = phrase?.cycle { phrase?.day == nil && phrase?.time == nil } else { false }
                if isEnough(), !(isHabit && pieces[index...].contains { $0.day != nil || $0.time != nil || $0.elapsed != nil }) { break }
                phrase = nil
            }
            if piece.isPast {
                // "hôm qua họp 9h" tells what happened. It ends where another day is named.
                if phrase?.day != nil {
                    // "mai toi qua nha me 14h": "tôi qua", not "tối qua".
                    if isBareQua(piece) { continue }
                    break
                }
                (phrase, isTold) = (nil, true)
                continue
            }
            // "I work every other night, remind me in 2 hours", "call Mum tomorrow, I run every other day": about something else, unless it
            // stands right beside the day.
            if let known = phrase, !(end..<piece.from).allSatisfy({ isLink($0) || Words.joinsRepetition.contains(text($0)) }) {
                if case .days? = piece.cycle, known.day != nil || known.elapsed != nil {
                    others.append(piece)
                    continue
                }
                if case .days? = known.cycle, known.day == nil, piece.day != nil || piece.elapsed != nil {
                    // A repetition that ends is none we can keep.
                    if (end..<piece.from).contains(where: { Words.ends.contains(text($0)) }) { return nil }
                    if known.time != nil, isEnough() { break }
                    phrase = nil
                }
            }
            // "remind me at 9 or 10 tomorrow morning", "at 7pm about Game 7 tomorrow": the time is known, and the day comes after.
            if piece.time?.isBare ?? false, phrase?.time != nil { continue }
            // "Hôm qua quên, 14h mai gọi lại": this time belongs to the day after it.
            let next = pieces.indices.contains(index + 1) ? pieces[index + 1] : nil
            let hasDay = piece.day != nil || next.map { $0.day != nil && touch(piece, $0) } ?? false
            if isTold, !hasDay, piece.elapsed == nil, piece.cycle == nil { continue }
            isTold = false
            if let day = piece.day, let known = phrase, known.day == nil, known.time?.startsDayBefore ?? false {
                guard let before = dayBefore(day) else { return nil }
                piece.day = before
                piece.weekdays = piece.weekdays.map { ($0 + 6) % 7 }
            }
            guard let joined = join(phrase, piece) else {
                // "thứ 2 tháng sau", "tuần sau ngày 30": two names that belong together, and we do not know how.
                if let day = piece.day, let known = phrase?.day, isLoose(day) || isLoose(known),
                   (end..<piece.from).allSatisfy(isLink) { return nil }
                // "8h và 20h hàng ngày", "rằm và mùng 1 hàng tháng": the first counts, and what follows may be about both.
                if (end..<piece.from).allSatisfy({ Words.and.contains(text($0)) }) { continue }
                break
            }
            if phrase == nil { (count, stands) = (0, false) }
            phrase = joined
            count += 1
            stands = stands || piece.strength != .withOther
            if piece.elapsed != nil, joined.day == nil { break }
        }
        guard isEnough(), var phrase, !isLeftOver(around: phrase, found.filter(\.isException)),
              // "tomorrow take the pill every other day at 8am"
              !others.contains(where: { phrase.tokens.contains($0.from) }) else { return nil }
        while let before = token(phrase.tokens.lowerBound - 1),
              Words.leadIns.contains(before.text) || !hasAccents && ["luc", "vao"].contains(before.text) {
            phrase.tokens = phrase.tokens.lowerBound - 1..<phrase.tokens.upperBound
        }
        return phrase
    }

    /// Whether words beside the phrase change its meaning, and were not read: "9h năm sau", "hàng ngày 7h trừ chủ nhật".
    private func isLeftOver(around phrase: Phrase, _ exceptions: [Piece]) -> Bool {
        let tokens = phrase.tokens
        if let (year, _) = year(at: tokens.upperBound), year != 0 { return true }
        // "thứ 2 tháng sau", "thứ sáu cuối tháng"
        if ["nhuận", "nhuan"].contains(text(tokens.upperBound)) || find(Words.spans, at: tokens.upperBound) != nil { return true }
        for start in requestEnds.union([0]) where start < tokens.lowerBound {
            guard let (year, next) = year(at: start), year != 0 else { continue }
            if (next..<max(next, tokens.lowerBound)).allSatisfy({ isLink($0) || text($0) == "," }) { return true }
        }
        return exceptions.contains { exception in
            let between = exception.from < tokens.lowerBound ? exception.to..<tokens.lowerBound
                : min(tokens.upperBound, exception.from)..<exception.from
            if between.contains(where: endsSentence) { return false }
            // "call Mum tomorrow at 9am, I work every other night", but not "every other day starting tomorrow at 7am"
            guard exception.isEveryOther, phrase.day != nil || phrase.elapsed != nil else { return true }
            return between.allSatisfy { isLink($0) || Words.joinsRepetition.contains(text($0)) }
        }
    }

    private func isBareQua(_ piece: Piece) -> Bool {
        !hasAccents && text(piece.to - 1) == "qua" && ["toi", "sang", "trua", "chieu", "dem"].contains(text(piece.from))
    }

    /// A stretch of days, which another name can narrow down.
    private func isLoose(_ day: DayName) -> Bool {
        switch day {
        case .week, .nextMonth: true
        default: false
        }
    }

    private func dayBefore(_ day: DayName) -> DayName? {
        switch day {
        case .fromToday(let days): .fromToday(days - 1)
        case .weekday(let day, let week) where day > 0 || week == .nearest: .weekday((day + 6) % 7, week)
        default: nil
        }
    }

    /// The phrase with one more piece, or nil when it already says something else there: "9h họp, 14h gặp khách".
    private func join(_ phrase: Phrase?, _ piece: Piece) -> Phrase? {
        var joined = phrase ?? Phrase(tokens: piece.from..<piece.to)
        joined.tokens = joined.tokens.lowerBound..<piece.to
        if let elapsed = piece.elapsed, elapsed.seconds > 0 {
            guard phrase == nil else { return nil }
            joined.elapsed = elapsed
            return joined
        }
        if let day = piece.day ?? piece.elapsed.map({ .after(days: $0.days, months: $0.months) }) {
            if let known = joined.day {
                let between = phrase!.tokens.upperBound..<piece.from
                let touches = between.allSatisfy { isLink($0) || isOne(of: ",", at: $0) }
                guard let day = join(known, day, touches: touches) else { return nil }
                if day == piece.day, day != known { joined.otherDay = piece.otherDay }
                joined.day = day
            } else {
                (joined.day, joined.otherDay, joined.weekdays) = (day, piece.otherDay, piece.weekdays)
            }
        }
        if let time = piece.time {
            guard joined.time == nil else { return nil }
            joined.time = time
        }
        if let period = piece.period {
            guard joined.period == nil || joined.period == period else { return nil }
            joined.period = period
        }
        if let cycle = piece.cycle {
            switch (joined.cycle, cycle) {
            case (nil, _), (.each, _): joined.cycle = cycle
            case (_, .each): break
            default: return nil
            }
        }
        return joined
    }

    /// Two names of one day: "thứ hai … tuần sau", "thứ tư 30/12", "mai, thứ bảy".
    private func join(_ one: DayName, _ two: DayName, touches: Bool) -> DayName? {
        switch (one, two) {
        case (.weekday(let day, .nearest), .week(let weeks)), (.week(let weeks), .weekday(let day, .nearest)):
            return .weekday(day, .after(weeks))
        case (.nextMonth, .monthDay(let day, nil)): return .monthDay(day, ahead: 1)
        case (.nextMonth, .lunarMonthDay(let day, nil)): return .lunarMonthDay(day, ahead: 1)
        // "tuần sau, 30/12"
        case (.week, .date), (.nextMonth, .date): return touches ? two : nil
        case (.date, .week), (.date, .nextMonth): return touches ? one : nil
        case (.weekday, _) where touches && two.isDate, (.fromToday, _) where touches && two.isDate: return two
        case (_, .weekday) where touches && one.isDate, (_, .fromToday) where touches && one.isDate: return one
        case (.fromToday, .weekday) where touches: return one
        default: return nil
        }
    }

    /// Without the pieces that mean a time only in company, and have none.
    private func supported(_ pieces: [Piece]) -> [Piece] {
        func touch(_ one: Int, _ two: Int) -> Bool {
            pieces.indices.contains(one) && pieces.indices.contains(two) && self.touch(pieces[one], pieces[two])
        }
        return pieces.indices.filter { index in
            let piece = pieces[index]
            if piece.period != nil, piece.to == piece.from + 1, !hasAccents, ["toi", "sang"].contains(text(piece.from)) {
                // "tôi" or "tối", "sang" or "sáng"? The time stands right after it, or a clock time right before.
                let next = pieces.indices.contains(index + 1) ? pieces[index + 1] : nil
                let previous = index > 0 ? pieces[index - 1] : nil
                // "nhac toi toi goi me", "moi toi"
                if text(piece.from) == "toi", text(piece.from - 1) == "toi", requestEnds.contains(piece.from) { return true }
                if previous?.to == piece.from, case .each? = previous?.cycle { return true }
                return next?.from == piece.to && (next?.day != nil || next?.time != nil)
                    || previous?.to == piece.from && previous?.time != nil
            }
            switch piece.strength {
            case .alone, .withOther: return true
            case .nextToOther: return asks || touch(index - 1, index) || touch(index, index + 1)
            case .onlyNextToOther:
                return touch(index - 1, index) || touch(index, index + 1)
                    || piece.period != nil && requestEnds.contains(piece.from)
            }
        }.map { pieces[$0] }
    }

    private func touch(_ one: Piece, _ two: Piece) -> Bool { (one.to..<two.from).allSatisfy(isLink) }

    private func findPieces() -> [Piece] {
        var pieces: [Piece] = [], index = 0
        while index < tokens.count {
            if let next = idiom(at: index) ?? find(Words.requests, at: index)?.next {
                // "nhắc chị Mai": the name is looked at with its title.
                // "cho toi nay" is "cho tối nay": nobody says "tôi nay".
                index = !hasAccents && text(next - 1) == "toi" && text(next) == "nay" ? next - 1 : next
            } else if let piece = piece(at: index, afterDay: pieces.last.map { $0.day != nil && $0.to == index } ?? false) {
                pieces.append(piece)
                index = piece.to
            } else {
                index += 1
            }
        }
        return pieces
    }

    /// The end of the idiom that starts here.
    private func idiom(at index: Int) -> Int? {
        guard let (isAlsoBare, next) = find(Words.idioms, at: index) else { return nil }
        // In a text with some accents "toi nay" is still "tối nay".
        if !isAlsoBare, !hasAccents || text(index) == "toi" { return nil }
        if text(index) == "mai" {
            // "mai một giờ", "mai sau gio"
            if time(at: next - 1) != nil { return nil }
        } else if text(next - 1) == "mai", index > 0, tokens[index].isCapitalized, !tokens[next - 1].isCapitalized {
            return nil // "gọi Hoàng mai 9h"
        }
        return next
    }

    /// `afterDay`: a day was named right before.
    private func piece(at index: Int, afterDay: Bool = false) -> Piece? {
        if let (_, next) = find(Words.exceptions, at: index), Words.holidays.contains(text(next)) || piece(at: next) != nil {
            return Piece(from: index, to: next, isException: true)
        }
        if let next = everyOther(at: index) { return Piece(from: index, to: next, isException: true, isEveryOther: true) }
        if let (_, next) = find(Words.past, at: index) { return Piece(from: index, to: next, isPast: true) }
        return duration(at: index) ?? cycle(at: index) ?? date(at: index) ?? weekday(at: index)
            ?? span(at: index) ?? relativeDay(at: index) ?? time(at: index, afterDay: afterDay) ?? period(at: index)
    }

    // MARK: Durations

    /// "15p nữa", "sau 2 tiếng", "in an hour and a half", "3 days from now".
    private func duration(at index: Int) -> Piece? {
        let isIn = text(index) == "in", isAfter = text(index) == "sau"
        let start = isIn || isAfter ? index + 1 : index
        guard startsClean(start), let (elapsed, next, unit) = amount(at: start, afterIn: isIn), endsClean(next) else { return nil }
        if let (_, end) = find(Words.fromNow, at: next) { return Piece(from: index, to: end, elapsed: elapsed) }
        if isIn { return Piece(from: index, to: next, elapsed: elapsed) }
        // "sau 5h" is after five o'clock.
        if isAfter, unit != .clockHour, asks { return Piece(from: index, to: next, elapsed: elapsed) }
        if text(next) == "sau", asks, token(next + 1).map({ $0.kind == .symbol || $0.kind == .lineBreak }) ?? true {
            return Piece(from: index, to: next + 1, elapsed: elapsed)
        }
        return nil
    }

    private func amount(at index: Int, afterIn: Bool) -> (Elapsed, next: Int, Words.Unit)? {
        /// Halves, so that "1.5 hours" is a whole number.
        var halves: Int, next: Int
        if let (_, after) = find(Words.half, at: index) {
            (halves, next) = (1, after)
        } else if ["a", "an"].contains(text(index)) {
            (halves, next) = (2, index + 1)
        } else if let (value, after) = number(at: index), value < 10_000 {
            (halves, next) = (value * 2, after)
            if isOne(of: ".,", at: next), text(next + 1) == "5", token(next + 1)!.isGlued { (halves, next) = (halves + 1, next + 2) }
            if let (_, after) = find(Words.andHalf, at: next) { (halves, next) = (halves + 1, after) }
        } else {
            return nil
        }
        // "in 15m" is never metres or months; elsewhere "15m" may be metres.
        let isMinuteM = afterIn && text(next) == "m"
        guard halves > 0, let (unit, after) = isMinuteM ? (.minute, next + 1) : find(Words.units, at: next) else { return nil }
        next = after
        if let (_, after) = find(Words.andHalf, at: next), unit == .hour || unit == .clockHour {
            (halves, next) = (halves + 1, after)
        }
        switch unit {
        case .second: return (Elapsed(seconds: halves / 2), next, unit)
        case .minute: return (Elapsed(seconds: halves * 30), next, unit)
        case .hour, .clockHour:
            var seconds = halves * 1800
            // "1 tiếng 15 phút", "1h30", "1 hour and 15 minutes"
            if let (minutes, after) = number(at: text(next) == "and" ? next + 1 : next), minutes < 60 {
                if case (.minute, let end)? = find(Words.units, at: after) {
                    (seconds, next) = (seconds + minutes * 60, end)
                } else if token(next)!.isGlued {
                    (seconds, next) = (seconds + minutes * 60, after)
                }
            }
            return (Elapsed(seconds: seconds), next, unit)
        case .day: return (halves % 2 == 1 ? Elapsed(seconds: halves * 43_200) : Elapsed(days: halves / 2), next, unit)
        case .week: return (Elapsed(days: halves * 7 / 2), next, unit)
        case .month: return (halves == 1 ? Elapsed(days: 15) : Elapsed(months: halves / 2), next, unit)
        case .year: return (Elapsed(months: halves * 6), next, unit)
        }
    }

    // MARK: Early notice

    /// "nhắc tôi trước 3 ngày", "báo trước 30 phút", "remind me 2 hours before". Only right after the word that asks: "đến trước 15 phút"
    /// is about the person. `isClock`: "nhắc trước 2h" is two hours if the text names a time of its own, else two o'clock.
    /// `early` is nil for one that is too long, or that has two lengths. `asking` is `range` with the word that asks in front.
    func earlyNotice() -> (early: EarlyNotice?, range: NSRange, asking: NSRange, isClock: Bool)? {
        var starts = requests
        for index in tokens.indices {
            guard let (isSure, next) = find(Words.tells, at: index), isSure || token(index - 1).map({ $0.kind != .word }) ?? true else { continue }
            starts[next] = min(starts[next] ?? index, index)
        }
        for (start, asking) in starts.sorted(by: { $0.key < $1.key }) {
            let isFirst = ["trước", "truoc", "sớm", "som"].contains(text(start))
            // "nghe nhac 30 phut truoc khi ngu" is music.
            if !isFirst, text(start - 1) == "nhac", !requestEnds.contains(start) { continue }
            guard let (elapsed, end, unit) = amount(at: isFirst ? start + 1 : start, afterIn: false), endsClean(end) else { continue }
            // "1 ngày rưỡi", "1 ngày 2 tiếng", "1 day and 2 hours before"
            if let end = secondLength(at: end), isFirst || ["trước", "truoc"].contains(text(end)) || find(Words.before, at: end) != nil {
                return (nil, range(start..<end), range(asking..<end), false)
            }
            var next = end
            if !isFirst {
                if ["trước", "truoc"].contains(text(next)) { next += 1 } else if let (_, after) = find(Words.before, at: next) { next = after } else { continue }
            }
            // "trước 2 ngày nữa", "trước 5 tháng 3", "trước 3 tuần tới"
            if find(Words.fromNow, at: next) != nil || ["tới", "sau", "toi"].contains(text(next)) && isFirst { continue }
            if unit == .month, isFirst, number(at: next) != nil || find(Words.whichMonth, at: next - 1) != nil
                || find(Words.lunarMonths, at: next - 1) != nil { continue }
            // "Báo trước 3 ngày cho khách"
            if text(next) == "cho", !["tôi", "mình", "em", "toi", "minh"].contains(text(next + 1)) { continue }
            let isClock = unit == .clockHour
            // "trước 3 giờ chiều", "trước 9h mai", "trước 21h"
            if isClock, isFirst, elapsed.seconds > 4 * 3600 || number(at: next) != nil
                || piece(at: next).map({ $0.day != nil || $0.period != nil }) == true { continue }
            if isClock, ["đồng", "dong"].contains(text(next)), ["hồ", "ho"].contains(text(next + 1)) { next += 2 }
            return (EarlyNotice(elapsed), range(start..<next), range(asking..<next), isClock && isFirst)
        }
        return nil
    }

    /// Where a length ends that goes on after `end`, or nil.
    private func secondLength(at end: Int) -> Int? {
        if let (_, next) = find(Words.andHalf, at: end) { return next }
        guard let (_, next, unit) = amount(at: ["and", "và"].contains(text(end)) ? end + 1 : end, afterIn: false),
              [.hour, .minute].contains(unit) else { return nil }
        return next
    }

    // MARK: Repetition

    private func cycle(at index: Int) -> Piece? {
        if let (value, next) = find(Words.cycles, at: index) {
            if case .days = value, isGoods(next) || Words.namedDays.contains(text(next)) || isDistance(from: next) { return nil }
            // "giao hàng ngày 30/12", "nhận hàng tuần sau": goods, not "every".
            if ["hàng", "hang"].contains(text(index)), isGoods(next) { return nil }
            return Piece(from: index, to: next, strength: .withOther, cycle: value)
        }
        if let (period, next) = find(Words.nightly, at: index), piece(at: next)?.day == nil {
            return Piece(from: index, to: next, period: period, cycle: .each(1))
        }
        // "2 tuần một lần", "every 2 weeks", "mỗi 2 tuần"
        let each = find(Words.each, at: index)
        if let (count, next) = number(at: each?.next ?? index), (1...52).contains(count),
           case (.week, let end)? = find(Words.units, at: next) {
            if each != nil { return Piece(from: index, to: end, strength: .withOther, cycle: .week(count)) }
            if number(at: end)?.value == 1, ["lần", "lan"].contains(text(end + 1)) {
                return Piece(from: index, to: end + 2, strength: .withOther, cycle: .week(count))
            }
        }
        if let days = days(at: index, each) { return days }
        if let each, let what = piece(at: each.next), what.day?.canRepeat ?? (what.period != nil) {
            return Piece(from: index, to: each.next, cycle: .each(each.value))
        }
        return nil
    }

    /// "cách ngày | bay 2 tuần gọi hãng": an amount of days or more in the same part of the sentence. "Trong 2 tuần" is how long it goes on.
    private func isDistance(from start: Int) -> Bool {
        var index = start
        while let token = token(index), !endsSentence(index), token.text != "," {
            if token.kind == .number, !Words.howLong.contains(text(index - 1)), let (_, next) = number(at: index),
               let (unit, _) = find(Words.units, at: next), [.day, .week, .month, .year].contains(unit) { return true }
            index += 1
        }
        return false
    }

    /// "every other day", "every other night", "every 3 days", "mỗi 2 ngày", "2 ngày một lần"
    private func days(at index: Int, _ each: (value: Int, next: Int)?) -> Piece? {
        func piece(_ count: Int, to end: Int, _ period: Period? = nil) -> Piece? {
            guard (1...366).contains(count) else { return nil }
            return Piece(from: index, to: end, strength: .withOther, period: period, cycle: count == 1 ? .day : .days(count))
        }
        if let each, each.value == 2 {
            if case (.day, let end)? = find(Words.units, at: each.next) { return piece(2, to: end) }
            return find(Words.periods, at: each.next).flatMap { piece(2, to: $0.next, $0.value) }
        }
        guard let (count, after) = number(at: each?.next ?? index) else { return nil }
        // "every 3rd day"
        let next = each == nil ? after : ordinal(at: after).next
        if each != nil, let (period, end) = find(Words.nights, at: next) { return piece(count, to: end, period) }
        guard case (.day, var end)? = find(Words.units, at: next) else { return nil }
        let isOnce = number(at: end)?.value == 1 && ["lần", "lan"].contains(text(end + 1))
        if isOnce { end += 2 }
        return each != nil || isOnce ? piece(count, to: end) : nil
    }

    /// The end of "every other month" or "every other weekday". A note cannot repeat like that, and every month would be as wrong as once.
    private func everyOther(at index: Int) -> Int? {
        guard let (count, next) = find(Words.each, at: index), count > 1, find(Words.cycles, at: index) == nil else { return nil }
        if let (unit, end) = find(Words.units, at: next) { return unit == .week || unit == .day ? nil : end }
        if ["weekday", "weekdays"].contains(text(next)) { return next + 1 }
        guard let what = piece(at: next) else { return nil }
        if what.cycle == .weekdays { return what.to }
        switch what.day {
        case .weekday, .weekend: return nil
        case nil: return nil
        default: return what.to
        }
    }

    /// Whether what follows "hàng ngày", "hàng tuần" and so on belongs to the second word: "ngày | mai", "tháng | 5".
    private func isGoods(_ next: Int) -> Bool {
        if ["sau", "tới", "này", "nay", "trước", "mai", "mốt", "kia", "kìa", "toi", "truoc"].contains(text(next)) { return true }
        guard token(next)?.kind == .number, ["ngày", "ngay", "tháng", "thang"].contains(text(next - 1)) else { return false }
        return ![text(next + 1), text(next + 2)].contains { ["h", "giờ", "gio", ":"].contains($0) }
    }

    // MARK: Dates

    private func date(at index: Int) -> Piece? {
        guard startsClean(index) else { return nil }
        guard var piece = isoDate(at: index) ?? fullMoon(at: index) ?? vietnameseDate(at: index)
            ?? numericDate(at: index) ?? englishDate(at: index) else { return nil }
        // "28/12 - 30/12": the first day counts.
        if let (_, second) = find(Words.to, at: piece.to), let end = isoDate(at: second) ?? numericDate(at: second), !piece.isPast {
            (piece.to, piece.strength) = (end.to, .alone)
        }
        return piece
    }

    /// 2026-12-30, 2026/12/30
    private func isoDate(at index: Int) -> Piece? {
        guard token(index)?.text.count == 4, let year = token(index)?.number, ["-", "/"].contains(text(index + 1)),
              text(index + 3) == text(index + 1),
              let month = token(index + 2)?.number, let day = token(index + 4)?.number, endsClean(index + 5),
              isValid(day: day, month: month, year: year, isLunar: false) else { return nil }
        return Piece(from: index, to: index + 5, day: .date(day: day, month: month, year: year))
    }

    /// "rằm này", "rằm tháng 7"
    private func fullMoon(at index: Int) -> Piece? {
        let start = ["ngày", "ngay"].contains(text(index)) ? index + 1 : index
        guard ["rằm", "ram"].contains(text(start)) else { return nil }
        var next = start + 1, day = DayName.lunarMonthDay(15, ahead: nil)
        if let (month, _, after) = self.month(at: next) {
            return finish(from: index, to: after, day: 15, month: month, year: nil, isLunar: true)
        } else if let (ahead, after) = find(Words.whichMonth, at: next) {
            guard let ahead else { return Piece(from: index, to: after, isPast: true) }
            (day, next) = (.lunarMonthDay(15, ahead: ahead), after)
        } else if ["này", "nay", "tới"].contains(text(next)) {
            next += 1
        } else if text(start) == "ram", start == index, find(Words.cycles, at: next) == nil {
            return nil // memory, not the moon
        }
        if case (true, let after)? = find(Words.calendars, at: next) { next = after }
        return Piece(from: index, to: next, day: day)
    }

    /// "tháng 7", "tháng giêng"
    private func month(at index: Int) -> (month: Int, isLunar: Bool, next: Int)? {
        if let (month, next) = find(Words.lunarMonths, at: index) { return (month, true, next) }
        // "thang sau" is next month; June is "thang 6" for people who write without accents.
        guard ["tháng", "thang"].contains(text(index)), text(index + 1) != "sau",
              let (month, next) = number(at: index + 1), (1...12).contains(month),
              endsClean(next), !isMeasure(next) || dayOfMonth(at: next) != nil else { return nil }
        return (month, false, next)
    }

    /// "ngày 5", "mùng 5 Tết", "ngày 10 tháng 3 âm lịch", "30/12", "ngày 5 tháng sau"
    private func vietnameseDate(at index: Int) -> Piece? {
        // "tháng 3 ngày 5", "tháng này ngày 28"
        if let (month, isLunar, next) = month(at: index) {
            let mark = find(Words.calendars, at: next), year = year(at: mark?.next ?? next)
            guard let day = dayOfMonth(at: year?.next ?? mark?.next ?? next) else { return nil }
            return finish(from: index, to: day.next, day: day.value, month: month, year: year?.value,
                          isLunar: mark?.value ?? (isLunar ? true : nil))
        }
        if let (ahead, next) = find(Words.whichMonth, at: index), let ahead, let day = dayOfMonth(at: next) {
            return Piece(from: index, to: day.next, day: .monthDay(day.value, ahead: ahead))
        }
        let isEarly = ["mùng", "mồng", "mung", "mong"].contains(text(index))
        let isNamed = isEarly || ["ngày", "ngay"].contains(text(index)) && !(hasAccents && text(index) == "ngay")
        let start = isNamed ? index + 1 : index
        guard let (day, afterDay) = number(at: start), (1...31).contains(day), !(isEarly && day > 10) else { return nil }
        if isNamed, let piece = numericDate(at: start, isNamed: true, isEarly: isEarly) {
            return Piece(from: index, to: piece.to, day: piece.day, otherDay: piece.otherDay)
        }
        guard endsClean(afterDay) else { return nil }
        if ["tết", "tet"].contains(text(afterDay)), isEarly {
            // "Tết năm nay" is the next one, also in December.
            let end = find(Words.whichYear, at: afterDay + 1).flatMap { $0.value == 0 ? $0.next : nil }
            return finish(from: index, to: end ?? afterDay + 1, day: day, month: 1, year: nil, isLunar: true)
        }
        if ["tết", "tet"].contains(text(afterDay)), day >= 23 && day <= 30 {
            return Piece(from: index, to: afterDay + 1, day: .lunarDate(day: day, month: 12, isLeap: false, year: nil))
        }
        if let (month, isLunar, next) = month(at: afterDay) {
            return finish(from: index, to: next, day: day, month: month, year: nil, isLunar: isLunar ? true : nil, isEarly: isEarly)
        }
        // "ngày 2 lần" is twice a day.
        guard !isMeasure(afterDay) || find(Words.whichMonth, at: afterDay) != nil else { return nil }
        if let (isLunar, next) = find(Words.calendars, at: afterDay), isNamed || isLunar && text(afterDay) != "am",
           !["tháng", "thang"].contains(text(index - 1)) {
            if isLunar, day > 30 { return nil }
            return Piece(from: index, to: next, day: isLunar ? .lunarMonthDay(day, ahead: nil) : .monthDay(day, ahead: nil))
        }
        guard isNamed, token(start)?.kind == .number || isEarly else { return nil }
        if let (ahead, next) = find(Words.whichMonth, at: afterDay) {
            guard let ahead else { return Piece(from: index, to: next, isPast: true) }
            return Piece(from: index, to: next, day: .monthDay(day, ahead: ahead))
        }
        let next = ["này", "tới"].contains(text(afterDay)) ? afterDay + 1 : afterDay
        let solar = DayName.monthDay(day, ahead: nil), lunar = DayName.lunarMonthDay(day, ahead: nil)
        // The first of the month is kept by the moon, like "rằm" (F-22). Other days with "mùng" are read both ways.
        if isEarly, day == 1 { return Piece(from: index, to: next, day: lunar, otherDay: solar) }
        return Piece(from: index, to: next, day: solar, otherDay: isEarly ? lunar : nil)
    }

    /// "ngày 5", and nothing that makes it another kind of date.
    private func dayOfMonth(at index: Int) -> (value: Int, next: Int)? {
        guard ["ngày", "ngay"].contains(text(index)), let (day, next) = number(at: index + 1), (1...31).contains(day),
              endsClean(next), !isMeasure(next), !["/", "-"].contains(text(next)) else { return nil }
        return (day, next)
    }

    /// "năm 2028", "năm sau". Below 100 it counts from this one.
    private func year(at index: Int) -> (value: Int, next: Int)? {
        if ["năm", "nam"].contains(text(index)), let value = token(index + 1)?.number, value > 1900 { return (value, index + 2) }
        return find(Words.whichYear, at: index)
    }

    /// 30/12, 30/12/2026, 30.12.2026, 28-30/12
    private func numericDate(at index: Int, isNamed: Bool = false, isEarly: Bool = false) -> Piece? {
        guard let first = token(index)?.number, text(index).count <= 2, token(index + 1)?.isGlued ?? false,
              let second = token(index + 2)?.number, token(index + 2)!.isGlued, text(index + 2).count <= 2 else { return nil }
        let separator = text(index + 1)
        if separator == "-", first < second, text(index + 3) == "/", let last = numericDate(at: index + 2, isNamed: true),
           case .date(_, let month, let year)? = last.day {
            return finish(from: index, to: last.to, day: first, month: month, year: year)
        }
        guard ["/", "-", "."].contains(separator) else { return nil }
        var next = index + 3, year: Int?
        if text(next) == separator, let value = token(next + 1)?.number, token(next + 1)!.isGlued {
            guard [2, 4].contains(text(next + 1).count) else { return nil }
            year = value < 100 ? 2000 + value : value
            next += 2
        }
        let hasLongYear = year != nil && text(next - 1).count == 4
        guard endsClean(next), separator == "/" || isNamed || hasLongYear else { return nil }
        var (day, month) = monthFirst && !isNamed ? (second, first) : (first, second)
        if month > 12, !isVietnamese { swap(&day, &month) }
        guard var piece = finish(from: index, to: next, day: day, month: month, year: year, isEarly: isEarly) else { return nil }
        guard !isNamed, piece.to == next, year == nil else { return piece }
        // "5/10 điểm", "1/2 quả chanh". What may be a fraction needs something beside it, or stands first.
        if isMeasure(next) || Words.addresses.contains(text(index - 1)) { return nil }
        let isFirst = index == 0 || !tokens[..<index].contains { $0.kind == .word || $0.kind == .number }
        let isDeadline = ["on", "by", "hạn", "deadline", "due", "before", "trước"].contains(text(index - 1))
        if first <= second, !isFirst, !isDeadline { piece.strength = .nextToOther }
        return piece
    }

    /// What may follow a day and month: the year, a leap month, which calendar.
    private func finish(
        from: Int, to: Int, day: Int, month: Int, year: Int?, isLunar known: Bool? = nil, isEarly: Bool = false
    ) -> Piece? {
        var next = to, year = year, isLunar = known, isLeap = false
        if ["nhuận", "nhuan"].contains(text(next)) { (isLeap, isLunar, next) = (true, true, next + 1) }
        // "am" is "âm" after a month, but the morning in English.
        func readCalendar() {
            guard let (value, after) = find(Words.calendars, at: next),
                  text(next) != "am" || isVietnamese || text(next + 1) == "lich" else { return }
            (isLunar, next) = (value, after)
        }
        readCalendar()
        if year == nil, let (value, after) = self.year(at: next) { (year, next) = (value, after) }
        readCalendar()
        let isDeathDay = self.isDeathDay, isAnniversary = isLunar == nil && isDeathDay
        // A giỗ in a leap month is kept every year, in the month it repeats.
        let lunar = DayName.lunarDate(day: day, month: month, isLeap: isLeap && !isDeathDay, year: year)
        let solar = DayName.date(day: day, month: month, year: year)
        let canBeLunar = isValid(day: day, month: month, year: year, isLunar: true)
        let canBeSolar = isValid(day: day, month: month, year: year, isLunar: false)
        guard isLunar == true ? canBeLunar : canBeSolar || isAnniversary && canBeLunar else { return nil }
        if isLunar == true { return Piece(from: from, to: next, day: lunar) }
        // A giỗ is kept by the moon.
        if isAnniversary, canBeLunar { return Piece(from: from, to: next, day: lunar, otherDay: canBeSolar ? solar : nil) }
        return Piece(from: from, to: next, day: solar, otherDay: isEarly && isLunar == nil ? lunar : nil)
    }

    private var isDeathDay: Bool {
        tokens.indices.contains { index in
            if text(index) == "giỗ" { return true }
            // "gio" is "giờ" too.
            guard !hasAccents, text(index) == "gio" else { return false }
            return ["dam", "cung", "an", "lam", "ngay"].contains(text(index - 1)) || index == 0 && Words.family.contains(text(1))
        }
    }

    private func isValid(day: Int, month: Int, year: Int?, isLunar: Bool) -> Bool {
        let year = year.flatMap { $0 < 100 ? nil : $0 } ?? 2000
        guard (1...12).contains(month), (1900...2200).contains(year) else { return false }
        return (1...(isLunar ? 30 : JulianDay.length(ofMonth: month, year: year))).contains(day)
    }

    /// "Dec 30", "30th of December 2026", "on the 5th", "5th of every month"
    private func englishDate(at index: Int) -> Piece? {
        guard !isVietnamese else { return nil }
        if let (month, next) = monthName(at: index), let day = token(next)?.number {
            let (end, isOrdinal) = ordinal(at: next + 1)
            guard endsClean(end), !isMeasure(end), isOrdinal || isMonth(index) else { return nil }
            return withEnglishYear(from: index, to: end, day: day, month: month)
        }
        let start = text(index) == "the" ? index + 1 : index
        guard let day = token(start)?.number, (1...31).contains(day) else { return nil }
        let (next, isOrdinal) = ordinal(at: start + 1)
        let name = text(next) == "of" ? next + 1 : next
        if let (month, end) = monthName(at: name), isOrdinal || isMonth(name) || name > next {
            return withEnglishYear(from: index, to: end, day: day, month: month)
        }
        guard isOrdinal, endsClean(next) else { return nil }
        if let (ahead, end) = find(Words.whichMonth, at: next) {
            return Piece(from: index, to: end, day: ahead.map { .monthDay(day, ahead: $0) }, isPast: ahead == nil)
        }
        let isRepeated = find(Words.cycles, at: next) != nil || ["every", "each"].contains(text(index - 1))
        guard isRepeated || text(index - 1) == "on" && start > index && !Words.afterOrdinal.contains(text(next)) else { return nil }
        return Piece(from: index, to: next, day: .monthDay(day, ahead: nil))
    }

    private func monthName(at index: Int) -> (value: Int, next: Int)? { find(Words.monthNames, at: index) }

    /// "may I", "march on": those need a capital letter.
    private func isMonth(_ index: Int) -> Bool {
        !["may", "march", "mar"].contains(text(index)) || tokens[index].isCapitalized || ["on", "of"].contains(text(index - 1))
    }

    private func ordinal(at index: Int) -> (next: Int, Bool) {
        let isOrdinal = ["st", "nd", "rd", "th"].contains(text(index)) && tokens[index].isGlued
        return (isOrdinal ? index + 1 : index, isOrdinal)
    }

    private func withEnglishYear(from: Int, to: Int, day: Int, month: Int) -> Piece? {
        let start = text(to) == "," ? to + 1 : to
        let year = text(start).count == 4 ? token(start)?.number : nil
        if year == nil, let (ahead, next) = find(Words.whichYear, at: to) {
            return Piece(from: from, to: next, day: .date(day: day, month: month, year: ahead))
        }
        guard isValid(day: day, month: month, year: year, isLunar: false) else { return nil }
        return Piece(from: from, to: year == nil ? to : start + 1, day: .date(day: day, month: month, year: year))
    }

    // MARK: Weekdays and other days

    private func weekday(at index: Int) -> Piece? {
        let before = find(Words.beforeWeekday, at: index), start = before?.next ?? index
        let list = readsLists && before == nil ? weekdayList(at: start) : nil
        guard startsClean(start), let (day, isShort, next) = list?.name ?? weekdayName(at: start), endsClean(next) else { return nil }
        if let before, before.value == nil { return Piece(from: index, to: next, isPast: true) }
        // "lần thứ 6", but "2 tuần một lần, thứ 6"
        // and "lớp thứ 2-4-6" is a class on these days.
        if Words.ordinals.contains(text(start - 1)), !["một", "1", "mot"].contains(text(start - 2)),
           list == nil || text(start - 1) != "lớp" { return nil }
        var piece = Piece(from: index, to: next, weekdays: list?.days ?? [])
        if list?.repeats ?? false {
            piece.cycle = .each(1)
            // "I hate Mondays and Thursdays"
            if start > 0, text(start - 1) != "on", find(Words.each, at: start - 1) == nil { piece.strength = .withOther }
        }
        var week = (before?.value ?? nil) ?? .nearest
        if let after = find(Words.afterWeekday, at: next) {
            guard let value = after.value else { return Piece(from: index, to: after.next, isPast: true) }
            if value != .nearest { week = value }
            piece.to = after.next
        } else if before == nil, text(start - 1) != "on" {
            // "T7 đi chợ", "đi chợ CN", but not "CN Hà Nội". "Sun" and "Sat" are words too.
            let isLast = next == tokens.count, isFirst = start == 0 && !(token(next)?.isCapitalized ?? false)
            let isAlone = isVietnamese ? isFirst || isLast : isFirst && isLast
            // "thu hai" without accents may be "thu hái", "Thu" a name; "thứ nhất … thứ hai" counts.
            let isBare = !hasAccents && ["thu", "chu"].contains(text(start)) && token(start + 1)?.kind == .word
            let counts = zip(tokens, tokens.dropFirst()).contains { $0.text == "thứ" && ["nhất", "1"].contains($1.text) }
            if isShort && !isAlone || isBare || counts { piece.strength = .nextToOther }
            if text(start) == "thu", isMeasure(next) { return nil }
        }
        if let (_, second) = find(Words.to, at: piece.to) ?? find(Words.untilWeekday, at: piece.to), let (last, _, end) = weekdayName(at: second), endsClean(end) {
            piece.to = end
            if day == 0, last == 4 { return Piece(from: index, to: end, strength: .withOther, cycle: .weekdays) }
        }
        piece.day = .weekday(day, week)
        return piece
    }

    /// How a weekday follows the one before it: "và", a comma or nothing; "-" or "/"; "đến".
    private enum Link: Equatable { case and, dash, slash, to }

    /// "thứ 2 và thứ 4", "thứ 2, 4, 6", "thứ 2-4-6", "Mon, Wed and Fri", "T2-T6 và CN": two days or more. `name` is the
    /// first day, with the end of the list. `repeats`: it needs no "every", like "Mondays and Thursdays".
    private func weekdayList(at start: Int) -> (name: (day: Int, isShort: Bool, next: Int), days: [Int], repeats: Bool)? {
        func name(at index: Int) -> (day: Int, isShort: Bool, next: Int, isPlural: Bool)? {
            if let (day, next) = find(Words.pluralWeekdays, at: index) { return (day, false, next, true) }
            return weekdayName(at: index).map { ($0.day, $0.isShort, $0.next, false) }
        }
        guard let first = name(at: start) else { return nil }
        var named: [(day: Int, link: Link)] = [(first.day, .and)], next = first.next, isPlural = first.isPlural
        // "thứ 2, 4", but not "chủ nhật, 4" or "Monday, 4".
        var takesNumbers = first.next == start + 2 && first.day < 6
        var isLowerShort = first.isShort && !tokens[start].isCapitalized
        /// Whether the day before is a number alone, and what stood before it.
        var number: (isLast: Bool, link: Link?) = (false, nil)
        while named.count <= 7 {
            var index = next, link = Link.and
            if isOne(of: "-–—", at: next) {
                (index, link) = (next + 1, .dash)
            } else if isOne(of: "/", at: next) {
                (index, link) = (next + 1, .slash)
            } else if let (_, after) = find(Words.untilWeekday, at: next) {
                (index, link) = (after, .to)
            } else {
                while Words.and.contains(text(index)) { index += 1 }
                if index > next, let each = find(Words.each, at: index), each.value == 1 { index = each.next }
            }
            if let another = name(at: index) {
                // "thứ 2, thứ 4 tuần sau" is more than a list. "T5 tới T7" is a range, "T5 tới" the next one.
                let isRange = find(Words.untilWeekday, at: another.next).map { name(at: $0.next) != nil } ?? false
                guard isRange || find(Words.afterWeekday, at: another.next) == nil else { break }
                takesNumbers = another.next == index + 2 && another.day < 6
                isLowerShort = another.isShort && !tokens[index].isCapitalized
                (next, isPlural, number) = (another.next, isPlural || another.isPlural, (false, nil))
                named.append((another.day, link))
            } else if isLowerShort, index > next, let (day, end) = find(Words.shortEnglishWeekdays, at: index) {
                // "every sat and sun", where "sun" alone is a word.
                next = end
                named.append((day, link))
            } else if takesNumbers, link != .to {
                let own = index > next ? link : nil
                let isAlone = !number.isLast || own == nil && number.link != nil
                guard let (day, end) = weekdayNumber(at: index, after: own, isAlone: isAlone) else { break }
                (next, number) = (end, (true, own))
                named.append((day, link))
            } else {
                break
            }
        }
        let days = days(of: named)
        guard Set(days).count > 1, named.count <= 7, endsClean(next) else { return nil }
        // "T2-T6" repeats by itself, so what is added to it does too.
        let isWorkingWeek = named.count > 2 && days.starts(with: [0, 1, 2, 3, 4]) && named[1].day == 4
        return ((first.day, first.isShort, next), days, isPlural || isWorkingWeek)
    }

    /// The days that are meant, with those inside a range. A dash between two is a range in English. In Vietnamese "thứ 3-5"
    /// is two days, as classes are written, and only a stretch from Monday to Friday or later, or up to Sunday, a range.
    private func days(of named: [(day: Int, link: Link)]) -> [Int] {
        var days: [Int] = []
        for (index, (day, link)) in named.enumerated() {
            guard index > 0, link == .to || link == .dash else { days.append(day); continue }
            let before = named[index - 1], isChain = before.link == .dash || index + 1 < named.count && named[index + 1].link == .dash
            let isRange = link == .to || !isChain && (!isVietnamese || before.day == 0 && day >= 4 || day == 6)
            days += isRange ? (1...7).map { (before.day + $0) % 7 }.prefix((day - before.day) %% 7) : [day]
        }
        return days
    }

    /// The 4 of "thứ 2, 4, 6" and "thứ 2-4-6", the "tư" of "thứ hai, tư", and nothing that counts or is an hour. `link` is
    /// nil when nothing stands before it. `isAlone`: no other number goes before it in the same way.
    private func weekdayNumber(at index: Int, after link: Link?, isAlone: Bool) -> (day: Int, next: Int)? {
        guard let (value, next) = number(at: index), (2...7).contains(value) else { return nil }
        // "thứ 2-4 | -6", but not the five of "thứ 2, 5-7h" or "thứ 2, 5/3".
        let goesOn = link == .dash && isOne(of: "-–—", at: next) || link == .slash && isOne(of: "/", at: next)
        guard goesOn || endsClean(next) && find(Words.to, at: next) == nil || text(next) == ",",
              hourUnit(at: next) == nil, meridiem(at: next) == nil, find(Words.andHalf, at: next) == nil,
              month(at: next) == nil, !isMeasure(next) || find(Words.longPeriods, at: next) != nil
                || ["ngày", "ngay"].contains(text(next)) && token(next + 1)?.kind == .number // "thứ 2, 4, 6 ngày 2 lần"
        else { return nil }
        let after = token(next)
        // Without lists, or a list in a list in a list would be read again and again.
        var plain = self
        plain.readsLists = false
        let isBeforeWord = after?.kind == .word && !Words.and.contains(after!.text) && !isLink(next) && !Words.leadIns.contains(after!.text)
            && weekdayName(at: next) == nil && find(Words.requests, at: next) == nil && plain.piece(at: next) == nil
        // One number is as likely an hour or a count: "thứ 2, 7 tối", "thứ 2, 3 báo cáo", "T2-T6 7 tối". Three are days: "thứ 2,
        // 4, 6 lớp yoga", and so are "thứ 3-5 lớp yoga" and "thứ 2, 4 ca tối".
        let isTight = link == .slash || link == .dash && tokens[index].isGlued
        if isAlone, !isTight, isBeforeWord || find(Words.periods, at: next) != nil,
           text(next) != "ca" || find(Words.periods, at: next + 1) == nil { return nil }
        // "thứ hai, ba mẹ", "thứ hai, tư vấn"; without accents "tu 8h" and "sau 8h" are "từ" and "sau".
        if tokens[index].kind == .word, link == nil || isBeforeWord || !hasAccents && after?.kind == .number { return nil }
        return (value - 2, next)
    }

    private func weekdayName(at index: Int) -> (day: Int, isShort: Bool, next: Int)? {
        if let (day, next) = find(Words.weekdays, at: index) { return (day, false, next) }
        if let (day, next) = find(Words.shortWeekdays, at: index), next == index + 1 || tokens[index + 1].isGlued {
            return (day, true, next)
        }
        guard !isVietnamese, let (day, next) = find(Words.shortEnglishWeekdays, at: index) else { return nil }
        // "I sat at 9"
        let isWord = ["sat", "sun"].contains(text(index)) && token(index)?.isCapitalized == false
            && index > 0 && find(Words.beforeWeekday, at: index - 1) == nil && !["on", "every"].contains(text(index - 1))
        if isWord { return nil }
        return (day, true, next)
    }

    private func span(at index: Int) -> Piece? {
        // "2 tuần sau" is not "tuần sau".
        guard token(index - 1)?.kind != .number, let (span, next) = find(Words.spans, at: index), endsClean(next) else { return nil }
        var piece = Piece(from: index, to: next, day: span.day, period: span.period, cycle: span.cycle)
        if let (month, isLunar, after) = month(at: next - 1) {
            // "cuối tháng 3", "đầu tháng chạp", "đầu tháng 2 âm lịch năm 2028"
            let first: Int? = switch span.day {
            case .monthEnd(nil): 1
            case .monthDay(let day, nil): day
            default: nil
            }
            guard let first, var date = finish(from: index, to: after, day: first, month: month, year: nil, isLunar: isLunar ? true : nil)
            else { return piece }
            if span.day == .monthEnd(ahead: nil) {
                date.otherDay = nil
                switch date.day {
                case .date(_, _, let year): date.day = .endOfMonth(month, year: year)
                case .lunarDate(_, _, let isLeap, let year): date.day = .lunarDate(day: 30, month: month, isLeap: isLeap, year: year)
                default: break
                }
            }
            return date
        }
        if case .date(let day, let month, nil) = span.day {
            // "cuối năm | sau", "cuối năm 2028", "New Year's Eve 2028"
            if let (year, after) = year(at: next - 1) ?? year(at: next) {
                (piece.day, piece.to) = (.date(day: day, month: month, year: year), max(after, next))
            } else if !isVietnamese, let year = token(next)?.number, (2000...2200).contains(year), text(next).count == 4 {
                (piece.day, piece.to) = (.date(day: day, month: month, year: year), next + 1)
            }
        }
        return piece
    }

    private func relativeDay(at index: Int) -> Piece? {
        if let (period, next) = find(Words.todayPeriods, at: index) {
            return Piece(from: index, to: next, day: .fromToday(0), period: period)
        }
        guard let (days, next) = find(Words.relativeDays, at: index), endsClean(next) else { return nil }
        let isOneWord = next == index + 1
        if isOneWord, text(index) == "mai", isName(index) { return nil }
        // "mốt" is fashion too, and "mot" is one.
        if isOneWord, days == 2, text(index) == "mot" || ["mới", "nhất", "thời", "quần", "áo"].contains(text(next)) { return nil }
        let strength: Piece.Strength = days > 0 ? .alone : text(index) == "nay" ? .onlyNextToOther : .withOther
        return Piece(from: index, to: next, strength: strength, day: .fromToday(days))
    }

    /// "chị Mai", "gặp Mai", "Mai Lan", "Mai 0912…"
    private func isName(_ index: Int) -> Bool {
        let before = token(index - 1), after = token(index + 1)
        let isCapitalized = tokens[index].isCapitalized
        // "nhắc em mai 9h" is said by "em".
        if text(index - 1) == "em", requestEnds.contains(index), !isCapitalized { return false }
        if let before, Words.titles.contains(before.text) { return true }
        if after?.kind == .number, after!.text.count > 4 { return true }
        guard isCapitalized else { return false }
        if let before, before.kind == .word {
            // "Sáng Mai", "nhắc tôi Mai 9h", but "nhắc Mai".
            if ["nhắc", "remind"].contains(before.text) { return true }
            return !requestEnds.contains(index) && find(Words.periods, at: index - 1) == nil
        }
        return after.map { $0.isCapitalized && $0.text != "mai" } ?? false
    }

    private func period(at index: Int) -> Piece? {
        if let (period, next) = find(Words.longPeriods, at: index) {
            return Piece(from: index, to: next, strength: .withOther, period: period)
        }
        guard let (period, next) = find(Words.periods, at: index) else { return nil }
        return Piece(from: index, to: next, strength: .onlyNextToOther, period: period)
    }

    // MARK: Clock times

    private func time(at index: Int, afterDay: Bool = false) -> Piece? {
        let at = find(Words.at, at: index), start = at?.next ?? index
        guard startsClean(start), !Words.howLong.contains(text(index - 1)) else { return nil }
        if at == nil, let range = timeRange(at: start) { return range }
        guard var (time, next) = clock(at: start, afterAt: at != nil, afterDay: afterDay) else { return nil }
        time.isEnglish = !isVietnamese
        // "8h–9h", "9am to 10am", "7h tối đến 9h tối": the start counts, and takes "pm" from the end.
        let period = find(Words.periods, at: next)
        if let (_, second) = find(Words.to, at: period?.next ?? next), startsClean(second) || tokens[second].isGlued,
           let (end, after) = clock(at: second, afterAt: false), endsClean(after) {
            next = after
            if time.isPM == nil, !time.isLiteral, period == nil {
                time.isPM = end.isPM.map { time.hour % 12 <= end.hour % 12 ? $0 : !$0 }
            }
            settle(&time, period?.value, until: end, find(Words.periods, at: after)?.value)
        }
        // "2h nữa" went before; "2h trước" is past, "24 giờ liền" how long.
        guard endsClean(next), !isLasting(next) else { return nil }
        return Piece(from: index, to: next, time: time)
    }

    /// "9h liền" is how long; "9h lien he" is "liên hệ".
    private func isLasting(_ index: Int) -> Bool {
        if !hasAccents, text(index) == "lien", ["he", "lac", "quan", "hoan"].contains(text(index + 1)) { return false }
        return find(Words.lasting, at: index)?.value ?? false
    }

    /// The start of a range, when parts of the day say where it lies: "9h-5h chiều" starts in the morning, "22h đến 6h
    /// sáng mai" the evening before.
    private func settle(_ time: inout ClockTime, _ own: Period?, until end: ClockTime, _ period: Period?) {
        guard time.period == nil, end.period == nil else { return }
        guard own != nil || period != nil || time.hour > 12 || time.isPM != nil else { return }
        func minutes(_ hour: Int, _ time: ClockTime) -> Int { hour * 60 + time.minute - time.less }
        func fixed(_ time: ClockTime, _ period: Period?) -> Int? {
            if let isPM = time.isPM { return time.hour % 12 + (isPM ? 12 : 0) }
            return time.hour > 12 ? time.hour : period.map { $0.hour(time.hour) }
        }
        let known = fixed(time, own)
        // "7h tối đến 9h": the next nine o'clock.
        let last = fixed(end, period) ?? (minutes(end.hour, end) <= minutes(known!, time) && end.hour < 12 && !end.isLiteral
            ? end.hour + 12 : end.hour)
        var hour = known ?? time.hour % 12 + 24
        while known == nil, minutes(hour, time) >= minutes(last, end) { hour -= 12 }
        time.startsDayBefore = hour < 0 || minutes(hour, time) >= minutes(last, end)
        (time.hour, time.isSettled) = (hour < 0 ? hour + 24 : hour, true)
    }

    /// "8-9h", "from 9 to 10am"
    private func timeRange(at index: Int) -> Piece? {
        guard let first = token(index)?.number, first < 24, let (_, second) = find(Words.to, at: index + 1),
              case (var time, let next)? = clock(at: second, afterAt: false), endsClean(next),
              find(Words.fromNow, at: next) == nil else { return nil }
        let end = time
        if let isPM = time.isPM { time.isPM = first % 12 <= time.hour % 12 ? isPM : !isPM }
        (time.hour, time.minute, time.less) = (first, 0, 0)
        time.isBare = time.isBare && index > 0 && !requestEnds.contains(index) && text(index - 1) != "from"
        (time.isLiteral, time.isEnglish) = (first > 12 || first == 0, !isVietnamese)
        settle(&time, nil, until: end, find(Words.periods, at: next)?.value)
        return Piece(from: index, to: next, time: time)
    }

    private func clock(at index: Int, afterAt: Bool, afterDay: Bool = false) -> (ClockTime, next: Int)? {
        if let (_, next) = find(Words.noon, at: index) { return (ClockTime(hour: 12, period: .noon), next) }
        if let (_, next) = find(Words.midnight, at: index) { return (ClockTime(hour: 12, period: .night), next) }
        if let spoken = spokenClock(at: index, afterAt: afterAt) { return spoken }
        guard let (hour, afterHour) = number(at: index), hour <= 24 else { return nil }
        let isDigits = tokens[index].kind == .number
        var time = ClockTime(hour: hour, isLiteral: hour > 12 || hour == 0 || isDigits && text(index).hasPrefix("0"))
        var next = afterHour
        if isDigits, isOne(of: ":.", at: next), token(next)!.isGlued, let minute = token(next + 1)?.number,
           token(next + 1)!.isGlued, text(next + 1).count == 2 {
            time.minute = minute
            let isPoint = text(next) == "."
            next += 2
            if let (isPM, after) = meridiem(at: next) {
                (time.isPM, next) = (hour > 12 ? nil : isPM, after)
            } else if isPoint {
                return nil
            }
        } else if let (isPM, after) = meridiem(at: next), (1...12).contains(hour) {
            (time.isPM, next) = (isPM, after)
        } else if text(next) == "o'clock" {
            next += 1
        } else if let after = hourUnit(at: next) {
            // "anh Hai giờ này": a name.
            if !isDigits, Words.titles.contains(text(index - 1)) { return nil }
            next = after
            minutes(of: &time, next: &next)
        } else if let (_, after) = find(Words.andHalf, at: next), text(next) != "and", hour > 0,
                  afterAt || find(Words.periods, at: after) != nil {
            (time.minute, next) = (30, after)
        } else if isHour(hour, from: index, to: next, afterDay: afterDay) {
            // "9 tối mai"
            time.isBare = !isVietnamese && !afterAt && index > 0 && !requestEnds.contains(index)
        } else {
            // "at 9", but not "at 9 people" or "at 3 Main Street"
            guard afterAt, hour > 0, !isMeasure(next), find(Words.units, at: next) == nil else { return nil }
            if (next + 1...next + 2).contains(where: { Words.streets.contains(text($0)) }) { return nil }
            // "at nine thirty"
            if !isVietnamese, token(next)?.kind == .word, let (minute, after) = number(at: next), minute >= 10, !isMeasure(after) {
                (time.minute, next) = (minute, after)
                if let (isPM, after) = meridiem(at: next) { (time.isPM, next) = (isPM, after) }
            }
        }
        guard time.minute < 60, hour < 24 || time.minute == 0 else { return nil }
        return (time, next)
    }

    /// Whether a number with nothing but a part of the day after it is an hour: "9 tối mai", "mai 9 tối", "nhắc tôi 9 tối",
    /// "9 tonight", "9 tomorrow night".
    private func isHour(_ hour: Int, from index: Int, to next: Int, afterDay: Bool) -> Bool {
        guard (1...12).contains(hour), let before = token(index - 1) ?? tokens.first,
              index == 0 || !Words.numbered.contains(before.bare) && !Words.ordinals.contains(before.text) else { return false }
        // Only from five to eleven: "2 tonight" counts pills, "12 tomorrow morning" a dozen.
        if !isVietnamese, (5...11).contains(hour), !isCounted(index), let day = relativeDay(at: next) ?? weekday(at: next),
           day.day != nil, day.period != nil || find(Words.periods, at: day.to) != nil {
            return true
        }
        guard let (_, end) = find(Words.periods, at: next) else { return false }
        // "ba tối mai" is dad, "anh Bảy" a name.
        if tokens[index].kind == .word, hour < 7 || tokens[index].isCapitalized || Words.titles.contains(before.text) { return false }
        return afterDay || requestEnds.contains(index) || piece(at: end)?.day != nil
    }

    /// "chapters 5-7 tonight", "pages 5, 6 and 7": the word before the first number says what they are.
    private func isCounted(_ index: Int) -> Bool {
        var first = index
        while first >= 2, tokens[first - 2].number != nil, ["-", "–", "to", ",", "and", "or", "&"].contains(text(first - 1)) { first -= 2 }
        return Words.counting.contains(text(first - 1))
    }

    /// "half past nine", "quarter to 9", "20 past 9"
    private func spokenClock(at index: Int, afterAt: Bool) -> (ClockTime, next: Int)? {
        var next = text(index) == "a" ? index + 1 : index
        let minutes: Int
        switch text(next) {
        case "half": minutes = 30
        case "quarter": minutes = 15
        default:
            guard let (value, _) = number(at: next), value < 60 else { return nil }
            minutes = value
        }
        next += 1
        let isLong = text(next) == "minutes"
        if isLong { next += 1 }
        let isPast = text(next) == "past", isTo = text(next) == "to" && (isLong || afterAt || text(next - 1) == "quarter")
        guard isPast || isTo, let (hour, end) = number(at: next + 1), (1...12).contains(hour) else { return nil }
        let half = meridiem(at: end)
        return (ClockTime(hour: hour, minute: isPast ? minutes : 0, less: isPast ? 0 : minutes, isPM: half?.isPM), half?.next ?? end)
    }

    private func hourUnit(at index: Int) -> Int? {
        if ["h", "giờ", "gio"].contains(text(index)) { return index + 1 }
        // The South writes 9g30. "9g" alone is nine grams.
        guard text(index) == "g", tokens[index].isGlued else { return nil }
        let hasMinutes = token(index + 1).map { $0.isGlued && $0.number != nil && $0.text.count == 2 } ?? false
        return hasMinutes || find(Words.periods, at: index + 1) != nil ? index + 1 : nil
    }

    /// What follows "9h": "30", "15 phút", "rưỡi", "kém 15".
    private func minutes(of time: inout ClockTime, next: inout Int) {
        if let (_, after) = find(Words.andHalf, at: next) {
            (time.minute, next) = (30, after)
        } else if ["kém", "kem"].contains(text(next)), let (less, after) = number(at: next + 1), less < 60 {
            (time.less, next) = (less, after)
            if case (.minute, let end)? = find(Words.units, at: next) { next = end }
        } else if let (minute, after) = number(at: next), minute < 60 {
            if case (.minute, let end)? = find(Words.units, at: after) {
                (time.minute, next) = (minute, end)
            } else if tokens[next].kind == .number, tokens[next].isGlued || text(next).count == 2 && endsClean(after)
                        && (token(after)?.kind != .word || piece(at: after) != nil) && ![":", "/"].contains(text(after)) {
                // "9 giờ 30 họp" stays nine o'clock: it could be thirty of anything.
                (time.minute, next) = (minute, after)
            } else if isMinute(minute, from: next, to: after) {
                (time.minute, next) = (minute, after)
            }
        }
    }

    /// Whether a number in words after "9 giờ" is minutes: "chín giờ ba mươi tối nay", but not "9 giờ ba người họp".
    private func isMinute(_ minute: Int, from index: Int, to next: Int) -> Bool {
        let isBeforeDay = ["ngày", "ngay"].contains(text(next)) && piece(at: next)?.day != nil
        guard tokens[index].kind == .word, !isMeasure(next) || isBeforeDay, !["khách", "khach"].contains(text(next)),
              // "9 giờ năm nay", "9 giờ ba mươi tháng chạp"
              idiom(at: index) == nil, date(at: index) == nil else { return false }
        // Fifteen and more is no small count.
        if minute >= 15 { return true }
        if minute < 10, tokens[index].isCapitalized, index > 0, !tokens[index - 1].isCapitalized { return false }
        guard let after = token(next), after.kind != .symbol, after.kind != .lineBreak else {
            if let (_, second) = find(Words.to, at: next) { return clock(at: second, afterAt: false) != nil }
            return true
        }
        if let (_, second) = find(Words.to, at: next), clock(at: second, afterAt: false) != nil { return true }
        // "9 gio ba sang": "bà sang" is as likely.
        if !hasAccents, ["toi", "sang"].contains(after.text) { return piece(at: next + 1)?.day != nil }
        return after.kind == .word && piece(at: next) != nil
    }

    private func meridiem(at index: Int) -> (isPM: Bool, next: Int)? {
        let letter = text(index)
        if ["am", "pm"].contains(letter) { return (letter == "pm", index + 1) }
        guard ["a", "p"].contains(letter), text(index + 1) == ".", text(index + 2) == "m", tokens[index + 2].isGlued else {
            return nil
        }
        return (letter == "p", index + (text(index + 3) == "." ? 4 : 3))
    }
}

// MARK: - From a phrase to a date

private struct Resolver {
    let now: Date
    let clock: WallClock
    let today: Int

    /// A day and month without a year that passed at most this many days ago is one that was missed; longer ago, the
    /// next one is meant.
    private static let recentDays = 60

    init(now: Date, clock: WallClock) {
        (self.now, self.clock, today) = (now, clock, clock.day(of: now))
    }

    func match(_ phrase: Phrase, range: NSRange) -> ReminderMatch? {
        if let elapsed = phrase.elapsed {
            return ReminderMatch(reminder: Reminder(due: now.addingTimeInterval(Double(elapsed.seconds))), range: range)
        }
        let (minutes, other) = minutes(of: phrase)
        var match: ReminderMatch?
        if let cycle = phrase.cycle {
            match = repeated(cycle, phrase, minutes, range)
        } else if let day = phrase.day {
            match = onDay(day, phrase, minutes, other, range)
        } else {
            match = soon(phrase, minutes, other, range)
        }
        match?.isLunar = phrase.day?.isLunar ?? false
        guard var match else { return nil }
        match.isAlternativeLunar = isAlternativeLunar(match, phrase)
        return match
    }

    private func isAlternativeLunar(_ match: ReminderMatch, _ phrase: Phrase) -> Bool {
        guard let alternative = match.alternative else { return false }
        if clock.day(of: alternative) == clock.day(of: match.reminder.due) || match.isPast { return match.isLunar }
        if let other = phrase.otherDay { return other.isLunar }
        // The other New Year's Eve is 31 December.
        return match.isLunar && phrase.day != .lunarNewYearsEve
    }

    private func moment(_ day: Int, _ minutes: Int) -> Date? { clock.date(day: day, time: minutes * 60) }

    /// Minutes since midnight, and the other reading of a clock that shows 1 to 12.
    private func minutes(of phrase: Phrase) -> (Int, other: Int?) {
        guard let time = phrase.time else { return ((phrase.period?.defaultHour ?? 9) * 60, nil) }
        func total(_ hour: Int) -> Int { hour * 60 + time.minute - time.less }
        if time.isSettled { return (total(time.hour), nil) }
        if let isPM = time.isPM { return (total(time.hour % 12 + (isPM ? 12 : 0)), nil) }
        if let period = time.period ?? phrase.period {
            guard time.hour <= 12 else { return (total(time.hour), nil) }
            let hour = period.hour(time.hour)
            // "Tomorrow at midnight" ends tomorrow for us; for some it starts it.
            if time.isBare { return (total(hour), period.defaultHour * 60) }
            return (total(hour), time.hour == 12 && hour == 24 ? total(0) : nil)
        }
        if time.isLiteral { return (total(time.hour), nil) }
        if time.hour <= 6 { return (total(time.hour + 12), total(time.hour)) }
        return (total(time.hour), total((time.hour + 12) % 24))
    }

    /// No day was named: the next time the clock shows it.
    private func soon(_ phrase: Phrase, _ minutes: Int, _ other: Int?, _ range: NSRange) -> ReminderMatch? {
        func next(_ minutes: Int) -> Date? { (0...2).lazy.compactMap { moment(today + $0, minutes %% 1440) }.first { $0 > now } }
        guard let due = next(minutes) else { return nil }
        var match = ReminderMatch(reminder: Reminder(due: due), range: range)
        guard let time = phrase.time, time.period == nil, phrase.period == nil, let second = other.flatMap(next) else { return match }
        match.alternative = second
        if time.isEnglish, time.hour > 6 {
            match.alternative = second < due ? due : nil
            match.reminder.due = min(due, second)
        }
        return match
    }

    private func onDay(_ day: DayName, _ phrase: Phrase, _ minutes: Int, _ other: Int?, _ range: NSRange) -> ReminderMatch? {
        let (days, isNamed) = days(of: day)
        var minutes = minutes
        // "1h đêm nay", said after midnight, is today.
        if minutes >= 1440, day == .fromToday(0), clock.time(of: now) < 5 * 3600,
           let early = moment(today, minutes - 1440), early > now {
            minutes -= 1440
        }
        let moments = days.compactMap { moment($0, minutes) }
        guard let due = isNamed ? moments.first : moments.first(where: { $0 > now }),
              let index = moments.firstIndex(of: due) else { return nil }
        var match = ReminderMatch(reminder: Reminder(due: due), isPast: due <= now, range: range)
        var others: [Date?] = []
        let isNear = switch day { case .fromToday, .after: true; default: false }
        let hasPeriod = phrase.period != nil || phrase.time?.period != nil
        if let other, hasPeriod || isNear && phrase.time?.hour != 12 { others.append(moment(days[index], other)) }
        if match.isPast {
            if day == .fromToday(0), phrase.time == nil {
                others += (phrase.period?.laterHours ?? [12, 15, 20, 23]).map { hour in moment(today, hour * 60) }
            }
            others += moments.dropFirst(index + 1).map(Optional.some)
        } else {
            others += otherDays(for: day, chosen: days[index]).map { moment($0, minutes) }
            if let second = phrase.otherDay {
                others.append(self.days(of: second).days.lazy.compactMap { moment($0, minutes) }.first { $0 > now })
            }
            if case .after = day, phrase.time == nil, phrase.period == nil {
                others.append(clock.date(day: days[index], time: clock.time(of: now)))
            }
        }
        match.alternative = others.lazy.compactMap(\.self).first { $0 > now && $0 != due }
        return match
    }

    /// Another day some people mean by the same words.
    private func otherDays(for name: DayName, chosen: Int) -> [Int] {
        switch name {
        case .weekday(_, .nearest) where chosen == today: return [chosen + 7]
        case .weekday(_, .after(1)) where chosen - today < 7: return [chosen + 7]
        case .weekday(_, .englishNext):
            return chosen - today > 7 ? [chosen - 7] : chosen - today < 7 ? [chosen + 7] : []
        case .weekend where JulianDay.weekday(chosen) == 5 && chosen - today < 7: return [chosen + 1]
        case .nextMonth: return [day(monthsAhead: 1, JulianDay.date(today).day)]
        case .lunarNewYearsEve: return days(of: .date(day: 31, month: 12, year: nil)).days.filter { $0 >= today }
        default: return []
        }
    }

    private func day(monthsAhead months: Int, _ day: Int) -> Int {
        let (year, month, _) = JulianDay.date(today)
        return JulianDay.clamped(year: year, month: month + months, day: day)
    }

    /// The days a name can stand for, in order. `isNamed`: the first was said so clearly that it stays, though it may
    /// have passed; the others then are the next possible ones.
    private func days(of name: DayName) -> (days: [Int], isNamed: Bool) {
        let monday = today - JulianDay.weekday(today), year = JulianDay.date(today).year
        switch name {
        case .fromToday(let days): return ([today + days, today + days + 1], true)
        case .after(let days, let months):
            return ([months > 0 ? day(monthsAhead: months, JulianDay.date(today).day) : today + days], true)
        case .weekday(let day, .nearest):
            let next = today + (day - JulianDay.weekday(today)) %% 7
            return ([next, next + 7], false)
        case .weekday(let day, .this): return ([monday + day, monday + day + 7], true)
        case .weekday(let day, .after(let weeks)): return ([monday + day + 7 * weeks], true)
        case .weekday(let day, .englishNext): return ([monday + day + 7], true)
        case .week(let weeks): return ([monday + 7 * weeks], true)
        case .weekend(0): return ([monday + 5, monday + 6, monday + 12], false)
        case .weekend(let weeks): return ([monday + 5 + 7 * weeks], true)
        case .monthDay(let day, let ahead):
            let months = (0...3).map { (ahead ?? 0) + $0 }
            // Not every month has a 31st.
            let days = months.map { self.day(monthsAhead: $0, day) }
            func exists(_ number: Int) -> Bool { JulianDay.date(number).day == day }
            if ahead != nil, !exists(days[0]) { return ([], true) }
            return (days.filter(exists), ahead != nil)
        case .monthEnd(let ahead): return ((0...1).map { day(monthsAhead: (ahead ?? 0) + $0, 31) }, ahead != nil)
        case .nextMonth: return ([day(monthsAhead: 1, 1)], true)
        case .date(let day, let month, let given):
            return yearly(given: given, around: year) { year in
                day <= JulianDay.length(ofMonth: month, year: year) ? JulianDay.number(year: year, month: month, day: day) : nil
            }
        case .endOfMonth(let month, let given):
            return yearly(given: given, around: year) { JulianDay.clamped(year: $0, month: month, day: 31) }
        case .lunarMonthDay(let day, let ahead):
            let months = LunarCalendar.months(from: today, count: 3 + (ahead ?? 0)).dropFirst(ahead ?? 0)
            return (months.map { $0.start + min(day, $0.length) - 1 }, ahead != nil)
        case .lunarDate(let day, let month, let isLeap, let given):
            return yearly(given: given, around: LunarCalendar.lunar(today).year) { year in
                // Few years have that leap month; in the others there is no such day.
                isLeap ? LunarCalendar.month(month, leap: true, year: year).map { $0.start + min(day, $0.length) - 1 }
                    : LunarCalendar.yearlyDay(day, month: month, year: year)
            }
        case .lunarNewYearsEve:
            return yearly(given: nil, around: LunarCalendar.lunar(today).year) { LunarCalendar.yearlyDay(30, month: 12, year: $0) }
        }
    }

    private func yearly(given: Int?, around year: Int, _ day: (Int) -> Int?) -> (days: [Int], isNamed: Bool) {
        // Eight years ahead: 29 February was not in 2100, for instance.
        let all = (year - 1...year + 8).lazy.compactMap(day)
        if let given {
            guard let first = day(given < 100 ? year + given : given) else { return ([], true) }
            return ([first] + all.filter { $0 >= today }.prefix(2), true)
        }
        return (Array(all.filter { $0 >= today - Self.recentDays }.prefix(3)), true)
    }

    // MARK: Repetition

    private func repeated(_ cycle: Cycle, _ phrase: Phrase, _ minutes: Int, _ range: NSRange) -> ReminderMatch? {
        if phrase.repeatsOnWeekdays {
            // "12h đêm thứ 2" is the start of Tuesday.
            let time = minutes %% 1440, late = (minutes - time) / 1440
            let series = Recurrence(weekdays: Set(phrase.weekdays.map { ($0 + late) %% 7 + 1 }))
            return series?.next(after: now, from: today, time: time * 60, clock: clock)
                .map { ReminderMatch(reminder: Reminder(due: $0, recurrence: series), range: range) }
        }
        let day = phrase.day
        /// Nothing in the phrase fixes the days, so the first time does.
        var first: Date?
        if let day, !day.canRepeat || cycle.countsDays {
            guard let match = onDay(day, phrase, minutes, nil, range) else { return nil }
            first = match.reminder.due
        }
        let start = first.map(clock.day) ?? soon(phrase, minutes, nil, range).map { clock.day(of: $0.reminder.due) } ?? today
        guard let recurrence = recurrence(cycle, day, start: start) else {
            // "the first Monday of every month" and the like: not something we can repeat.
            return day.flatMap { onDay($0, phrase, minutes, nil, range) }
        }
        var seed = start
        if case .weekday(let weekday, _)? = day { seed = today - JulianDay.weekday(today) + weekday - 7 }
        if case .weekend? = day { seed = today - JulianDay.weekday(today) - 2 }
        if day == nil { seed = start - 7 }
        // Every other Friday starts at the next Friday.
        var series = recurrence
        if case .weekly = recurrence { series = .weekly(interval: 1) }
        if case .everyDays = recurrence { series = .daily }
        let due = first.flatMap { $0 > now ? $0 : nil }
            ?? series.next(after: now, from: seed + minutes / 1440, time: minutes %% 1440 * 60, clock: clock)
        return due.map { ReminderMatch(reminder: Reminder(due: $0, recurrence: recurrence), range: range) }
    }

    private func recurrence(_ cycle: Cycle, _ day: DayName?, start: Int) -> Recurrence? {
        let (_, month, dayOfMonth) = JulianDay.date(start)
        switch (cycle, day) {
        case (.day, _), (.each, nil): return .daily
        case (.days(let days), _): return .everyDays(days)
        case (.weekdays, _): return .weekdays
        case (.week(let weeks), _): return .weekly(interval: weeks)
        case (.each(let weeks), .weekday), (.each(let weeks), .weekend): return .weekly(interval: weeks)
        case (.month, .weekday), (.month, .weekend): return nil
        case (.month, .monthDay(let day, _)), (.each, .monthDay(let day, _)): return .monthly(day: day)
        case (.month, .monthEnd), (.each, .monthEnd): return .monthly(day: 31)
        case (.month, .lunarMonthDay(let day, _)), (.each, .lunarMonthDay(let day, _)): return .lunarMonthly(day: day)
        case (.month, _): return .monthly(day: dayOfMonth)
        case (_, .date(let day, let month, _)): return .yearly(day: day, month: month)
        case (_, .lunarDate(let day, let month, _, _)): return .lunarYearly(day: day, month: month)
        case (_, .lunarNewYearsEve): return .lunarYearly(day: 30, month: 12)
        case (.year, _): return .yearly(day: dayOfMonth, month: month)
        case (.each, _): return nil
        }
    }
}
