import Foundation

/// `Tổng =` and `Total =` add the amounts that end the lines above (F-54). As with every calculation, a line that may mean something
/// else leaves the whole without a result: a sum that is wrong by one line looks right.
extension Calculation {
    private static let totals: Set = [
        "tổng", "tổng cộng", "tổng tiền", "tổng số", "tổng số tiền", "cộng", "tong", "tong cong", "tong tien", "tong so", "tong so tien",
        "total", "sum", "subtotal", "in total",
    ]

    static func isTotal(_ text: [Character]) -> Bool { totals.contains(label(String(text))) }

    /// In lowercase, without the colon or dash behind it.
    private static func label(_ text: String) -> String {
        var words = text.trimmingCharacters(in: .whitespaces).lowercased()
        while let last = words.last, "-–—:".contains(last) { words = words.dropLast().trimmingCharacters(in: .whitespaces) }
        return words
    }

    /// The lines right above, or above empty lines, up to the next empty line or the total before.
    static func total(above text: String, grouping: String, decimal: String) -> String? {
        var lines = text.components(separatedBy: "\n").dropLast()
        while let last = lines.last, last.allSatisfy(\.isWhitespace) { lines.removeLast() }
        var amounts: [Amount] = [], dates = 0, isHeader = false, hasPriceBeside = false
        reading: for line in lines.reversed() {
            if line.allSatisfy(\.isWhitespace) { break }
            guard line.utf16.count <= 200 || !line.contains(where: \.isNumber) else { return nil }
            let prefix = ListEditing.line(in: line, at: 0).prefixLength
            let content = (line as NSString).substring(from: prefix).trimmingCharacters(in: .whitespaces)
            // The names of the columns stand above the line of dashes.
            if content.hasPrefix("|"), content.contains("-"), content.allSatisfy({ "|-: ".contains($0) }) { isHeader = true; continue }
            // Also without that line: a row of names above the rows with numbers.
            if isHeader || content.hasPrefix("|") && !amounts.isEmpty && !content.contains(where: \.isNumber) {
                // "SL (kg)", "Amount ($)"
                let names = cells(of: content).map { label($0.replacingOccurrences(of: "\\([^)]*\\)", with: "", options: .regularExpression)) }
                let isWhole = names.last.map(wholeRows.contains) ?? false, hasQuantity = names.contains(where: quantities.contains)
                // The name of a group, or an empty row.
                if !isHeader, !isWhole, !hasQuantity { continue }
                isHeader = false
                // The last column is how many, or the price of one.
                if !isWhole, hasPriceBeside || hasQuantity { return nil }
                hasPriceBeside = false
                continue
            }
            switch amount(in: content, grouping: grouping, decimal: decimal) {
            case .words: continue
            case .date: dates += 1
            case .doubt: return nil
            case .total: break reading
            case .amount(let amount):
                amounts.append(amount)
                if content.hasPrefix("|"), cells(of: content).dropLast().contains(where: hasAmount) { hasPriceBeside = true }
            }
        }
        if hasPriceBeside { return nil }
        // 35k and 20.000, or 5 USD and 100.000đ, are no sum.
        guard let first = amounts.first, amounts.allSatisfy({ $0.unit.lowercased() == first.unit.lowercased() }) else { return nil }
        // What was earned and what was spent. With a minus, somebody has said which is which.
        if Set(amounts.filter { !$0.isNegative }.map(\.isEarned)).count > 1 { return nil }
        // Read together, so that one amount tells what "." means in another.
        let digits = Array(amounts.map(\.digits).joined(separator: " "))
        let numbers = LineNumbers(digits, grouping: grouping, decimal: decimal)
        var sum = Decimal(), start = 0, isGrouped = false, places = 0, hasShort = false, others: [Decimal] = []
        /// "15.00" beside "12,500.00". Two days, "28.12" and "29.12", are none.
        let hasCents = amounts.contains { matches($0.digits, "[.,][0-9]{3}[.,][0-9]{2}$") }
        for amount in amounts {
            guard let number = numbers.values[start], number.end == start + amount.digits.count, let value = number.value, !value.isNaN,
                  value.magnitude < Decimal(sign: .plus, exponent: 25, significand: 1) else { return nil }
            sum += amount.isNegative ? -value : value
            isGrouped = isGrouped || number.isGrouped
            // Also "28.12", a day.
            if amount.unit.isEmpty, value.magnitude < 1000 && !(hasCents && amount.hasCents) || amount.isPlain && isYear(amount.digits) { hasShort = true } else { others.append(value.magnitude) }
            start = number.end + 1
            let parts = amount.digits.components(separatedBy: numbers.decimal)
            if parts.count == 2 { places = max(places, parts[1].count) }
        }
        // "March 15" above 12 and 20 may be an amount like them. Above 12.50 or $15 it is not.
        if dates > 0, first.unit.isEmpty, amounts.contains(where: \.isPlain) { return nil }
        // "iPhone 15" or "Tết 2026" among 45.000 and 200000, but not 120 beside 1,200.
        if hasShort, let least = others.min(), least >= 10_000 { return nil }
        // "Trip 2026" is a heading more often than a price.
        if amounts.contains(where: { $0.isPlain && (2015...2039).contains(Int($0.digits) ?? 0) }) { return nil }
        // Nobody pays 15,5 đồng: there the region reads the sign in another way than the note does.
        if ["đ", "₫", "đồng", "vnđ", "vnd"].contains(first.unit.trimmingCharacters(in: .whitespaces).lowercased()), places > 0 { return nil }
        let result = numbers.write(sum, grouped: isGrouped, places: places)
        guard first.isUnitBefore else { return result + first.unit }
        return result.hasPrefix("-") ? "-" + first.unit + result.dropFirst() : first.unit + result
    }

    private struct Amount {
        var hasCents: Bool { matches(digits, "[.,][0-9]{2}$") }
        var isEarned: Bool
        var digits: String, unit: String, isUnitBefore: Bool, isNegative: Bool
        /// Nothing about it says that it is an amount.
        var isPlain: Bool { unit.isEmpty && digits.allSatisfy(Calculation.isDigit) }
    }
    private enum Reading { case words, date, doubt, total, amount(Amount) }

    private static let pattern = pattern(
        "^(.*?)([-−]?)([$€£¥]?)([0-9]+(?:[.,][0-9]+)*)( ?(?:đồng|đ|₫|vnđ|vnd|k|tr|triệu|nghìn|ngàn|usd|eur|\\$|€|£|¥))?$")
    // The patterns are constants of this file.
    private static func pattern(_ text: String) -> NSRegularExpression { try! NSRegularExpression(pattern: text, options: [.caseInsensitive]) }

    /// `Cà phê 35.000đ`, `Rau: 15k`, `Lunch $12.50`, `Giảm giá: -20.000`, `| Rau | 15.000 |`, `35.000 x 3 = 105.000`.
    private static func amount(in line: String, grouping: String, decimal: String) -> Reading {
        // "1. Cà phê": the number of the item.
        var text = line.replacingOccurrences(of: "^[0-9]+[.)] +(?=\\D)", with: "", options: .regularExpression)
        var names: [String]?
        if text.hasPrefix("|") {
            guard text.contains(where: \.isNumber) else { return .words }
            // The last column, and before it what it is for.
            let cells = cells(of: text)
            guard text.hasSuffix("|"), let last = cells.last, !last.isEmpty else { return .doubt }
            (names, text) = (cells.dropLast(), last)
        } else if let equals = text.lastIndex(of: "=") {
            // The result of a calculation, or `Rau = 15.000`. But not `1 USD = 25.400`, and not what has no result yet.
            let before = String(text[..<equals])
            if before.contains(where: \.isNumber), evaluate(Array(before), grouping: grouping, decimal: decimal) == nil { return .doubt }
            text = text[text.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            // Written by `=`, it is the end of a list. On a receipt, tax and shipping follow a subtotal.
            if totals.contains(label(before)), !subtotals.contains(label(before)) { return .total }
            if text.isEmpty { return .doubt }
            names = [before]
        }
        guard text.contains(where: \.isNumber) else { return .words }
        let whole = NSRange(text.startIndex..., in: text)
        guard let match = pattern.firstMatch(in: text, range: whole) else { return isDateOrTime(text) ? .words : .doubt }
        let parts = (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        let (words, minus, before, digits, after) = (parts[0], parts[1], parts[2], parts[3], parts[4])
        let isBare = before.isEmpty && after.isEmpty
        if isBare, isDateOrTime(text) { return .words }

        let labels = (names ?? [words]).map(label)
        for label in labels {
            // `Tổng: 20.000` and `Tổng rau 20.000` may be the sum of some lines above, and "Cộng tác viên" is somebody to pay.
            if totals.contains(label) || totals.contains(firstWord(label)) || has(sums, label) { return .doubt }
            if minus.isEmpty, has(less, label) { return .doubt }
        }
        if isBare, minus.isEmpty, names == nil, let reading = calendar(words, digits) ?? named(words, digits) { return reading }
        if isBare, matches(digits, "^[0-9]{4}"), labels.contains(where: { has(numbered, $0) }) { return .doubt }
        // Two amounts in a line. In a table, the names of the columns say what is what.
        if names == nil, hasAmount(words) || hasNumber(words, before: isBare ? digits : nil) { return .doubt }
        // "05" and a telephone number are no amounts.
        guard before.isEmpty || after.isEmpty, !matches(digits, "^0[0-9]"), !isBare || !matches(digits, "^[0-9]{9}"), mayStandBefore(words, isNegative: !minus.isEmpty) else { return .doubt }
        let name = labels.first { $0.contains(where: isWord) && !$0.allSatisfy(isDigit) } ?? ""
        return .amount(Amount(isEarned: earned.contains(firstWord(name)) || has(earnings, name), digits: digits, unit: before + after, isUnitBefore: !before.isEmpty, isNegative: !minus.isEmpty))
    }

    /// What stands between the lines of a row.
    private static func cells(of row: String) -> [String] {
        var cells = row.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }.dropFirst()
        if cells.last == "" { cells.removeLast() }
        return Array(cells)
    }

    /// Names of columns, in lowercase.
    private static let quantities: Set = ["sl", "s.l", "s.lượng", "số lượng", "so luong", "lượng", "số cái", "số phần", "số suất", "qty", "quantity", "count", "pcs", "units", "hours"]
    private static let wholeRows: Set = ["thành tiền", "thanh tien", "t.tiền", "số tiền", "so tien", "tổng", "tổng tiền", "tổng cộng", "tong", "tong tien", "total", "amount", "line total", "subtotal", "sum"]

    private static let money = pattern(
        "[0-9]{1,3}[.,][0-9]{3}|[0-9]{4}|[$€£¥] ?[0-9]|[0-9] ?([$€£¥₫]|(k(?<!(?<![0-9])(?-i:4K))|tr|triệu|nghìn|ngàn|đ|đồng|vnđ|vnd|usd|eur)(?![\\p{L}0-9]))"
            + "|[0-9][.,][0-9]{1,2}(?![0-9])(?! ?(kg|g|gr|gram|lít|lit|l|ml|ký|kí|cân|mét|m|m2|cm|mm|km|tấn|tạ|yến|lạng|oz|lb|lbs|gb|tb|inch|giờ|h|hours?|%)(?!\\p{L}))")
    /// Whether something in the text looks like an amount: 20.000, 4500, $5, 20k, 12.50. Not "1,5 lít", a day or a time.
    private static func hasAmount(_ text: String) -> Bool {
        guard text.contains(where: \.isNumber) else { return false }
        let rest = withoutDatesAndTimes(text)
        return money.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)) != nil
    }

    private static let listed = pattern("[0-9] ?([,;+&](?![0-9])|(và|and)(?!\\p{L}))")
    /// "Coffee 5, tea 3" and, for `digits` without a unit, "Coffee 5 tea 3". But not "2 coffee 12", "Day 1: 50" and "Thịt 2kg 300k".
    private static func hasNumber(_ words: String, before digits: String?) -> Bool {
        guard words.contains(where: \.isNumber) else { return false }
        let rest = withoutDatesAndTimes(words)
        if listed.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)) != nil { return true }
        guard let digits, digits.count < 4, !label(words).hasSuffix(":"), words.trimmingCharacters(in: .whitespaces).last != ":" else { return false }
        return rest.trimmingCharacters(in: .whitespaces).drop(while: isDigit).contains(where: isDigit)
    }

    private static func firstWord(_ label: String) -> String { label.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? "" }
    private static func has(_ phrases: [String], _ label: String) -> Bool { phrases.contains { (" " + label + " ").contains(" " + $0 + " ") } }

    private static let subtotals: Set = ["cộng", "cong", "subtotal"]
    private static let sums = ["tổng", "total", "subtotal", "tạm tính", "tam tinh", "tạm cộng"]
    /// As the first word: "cá thu" is a fish. And anywhere.
    private static let earned: Set = ["thu", "lương", "luong", "thưởng", "income", "earned", "earnings", "revenue", "salary", "wage", "wages", "paycheck", "bonus"]
    private static let earnings = ["doanh thu", "khoản thu", "tiền vào", "income", "revenue", "tiền lương", "tiền thưởng", "tiền thu", "tien luong", "nhận lương", "đã thu", "salary"]
    /// A number in such a line is a name.
    private static let numbered = ["mã", "stk", "số tài khoản", "otp", "mst", "cccd", "cmnd", "sđt", "order", "account", "pin"]
    /// What takes away, or is left: adding it would be wrong, and only a minus says what is meant.
    private static let less = [
        "giảm", "giảm giá", "khuyến mãi", "chiết khấu", "bớt", "voucher", "hoàn", "hoàn tiền", "hoàn lại", "trả lại", "thối", "còn", "còn lại", "dư", "thành tiền",
        "ưu đãi", "đã trả", "trả trước", "đã thanh toán", "đã cọc", "uu dai", "da tra", "da thanh toan",
        "giam", "giam gia", "khuyen mai", "con lai", "hoan tien", "tra lai", "thanh tien",
        "discount", "coupon", "refund", "off", "less", "change", "balance", "remaining", "left",
        "trừ", "khấu trừ", "ngân sách", "ngan sach", "hạn mức", "deduct", "deduction", "minus", "budget", "gift card",
        "paid", "prepaid", "credit", "cashback", "rebate",
    ]
    /// The words that a number behind them belongs to, with the largest one it can be. Not the same words without accents: "Thu 5" may be
    /// what somebody earned.
    private static let days = ["thứ": 7, "ngày": 31, "mùng": 10, "mồng": 10, "tuần": 53, "tháng": 12, "quý": 4, "day": 31, "week": 53, "month": 12]
    private static let months: Set = [
        "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december",
        "jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec",
    ]

    /// "Ăn ngày 30" may be what it costs a day, and "March 15" what was paid in March. The other words leave no doubt.
    private static let unsure: Set = ["ngày", "day"]
    /// "Tiền mạng mỗi tháng 12", "food per week 50".
    private static let rates: Set = ["mỗi", "một", "hàng", "per", "a", "each", "every"]

    /// `Chi tiêu tháng 12`, `Thứ 2`, `December 2026`. Nil when it has nothing to do with the calendar.
    private static func calendar(_ words: String, _ digits: String) -> Reading? {
        let all = words.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.last?.isWhitespace == true, let word = all.last, let number = Int(digits) else { return nil }
        let isYear = isYear(digits)
        if let most = days[word] {
            guard (1...most).contains(number), all.count < 2 || !rates.contains(all[all.count - 2]) else { return .doubt }
            return unsure.contains(word) ? .date : .words
        }
        if ["năm", "year"].contains(word) { return isYear ? .words : .doubt }
        if months.contains(word) { return isYear ? .words : (1...31).contains(number) ? .date : .doubt }
        return nil
    }

    /// `Bàn 5`, `Phòng 302`, `Hotline 19001234`: the number is a name. But a table can cost 500000.
    private static func named(_ words: String, _ digits: String) -> Reading? {
        guard digits.allSatisfy(isDigit), let word = label(words).split(whereSeparator: \.isWhitespace).last.map(String.init) else { return nil }
        if ["số", "mã", "gọi", "hotline", "sđt", "đt", "tel", "phone", "call", "no", "no.", "code"].contains(word) { return .doubt }
        let isPlace = ["bàn", "phòng", "lớp", "tầng", "table", "room", "floor", "class"].contains(word)
        return isPlace && digits.count < 5 && words.last != ":" ? .doubt : nil
    }
    private static func isYear(_ digits: String) -> Bool { digits.count == 4 && ["19", "20"].contains(digits.prefix(2)) }

    /// `Ăn sáng 8:30` and `Đi chợ 28/12` name no amount.
    private static func isDateOrTime(_ text: String) -> Bool { !withoutDatesAndTimes(text).contains(where: \.isNumber) }
    private static func withoutDatesAndTimes(_ text: String) -> String {
        text.replacingOccurrences(
            of: "(?<![0-9.,/:-])([0-9]{1,2}:[0-9]{2}|[0-9]{1,2}[hH]([0-9]{2})?|[0-9]{1,2}/[0-9]{1,2}(/[0-9]{4})?|[0-9]{1,2}\\.[0-9]{1,2}\\.[0-9]{4}|[0-9]{4}-[0-9]{2}-[0-9]{2})(?![0-9.,/:-])",
            with: "", options: .regularExpression)
    }

    /// The first part of `3 tr 5`, `2 x 5` and `5 USD 20`.
    private static let parted: Set = ["x", "tr", "k", "đ", "usd", "eur"]

    /// Words, and behind them a space, a colon or a dash. Another sign, or a number right before, may belong to the amount: `35 000`,
    /// `35.000 x 3`, `~ 20`.
    private static func mayStandBefore(_ words: String, isNegative: Bool) -> Bool {
        guard let edge = words.last else { return true }
        guard edge.isWhitespace || edge == ":" else { return false }
        var words = words.trimmingCharacters(in: .whitespaces)
        guard let last = words.last else { return true }
        // `Cà phê -35.000` is hardly a debt, `Giảm giá: -20.000` is.
        if isNegative { return last == ":" }
        if "-–—:".contains(last) { words = String(words.dropLast()).trimmingCharacters(in: .whitespaces) }
        guard let end = words.last, words.contains(where: isWord) else { return false }
        if isDigit(end), last != ":" { return false }
        let word = words.split(whereSeparator: \.isWhitespace).last.map { $0.lowercased() } ?? ""
        return (isWord(end) || isDigit(end) || ")\"”".contains(end)) && !parted.contains(word) && !calculating.contains(word)
    }
}
