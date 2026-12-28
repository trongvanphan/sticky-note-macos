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
        var amounts: [Amount] = [], dates = 0, isHeader = false
        reading: for line in lines.reversed() {
            if line.allSatisfy(\.isWhitespace) { break }
            guard line.utf16.count <= 200 else { return nil }
            let prefix = ListEditing.line(in: line, at: 0).prefixLength
            let content = (line as NSString).substring(from: prefix).trimmingCharacters(in: .whitespaces)
            // The names of the columns stand above the line of dashes.
            if isHeader { isHeader = false; continue }
            if content.hasPrefix("|"), content.contains("-"), content.allSatisfy({ "|-: ".contains($0) }) { isHeader = true; continue }
            switch amount(in: content, grouping: grouping, decimal: decimal) {
            case .words: continue
            case .date: dates += 1
            case .doubt: return nil
            case .total: break reading
            case .amount(let amount): amounts.append(amount)
            }
        }
        // 35k and 20.000, or 5 USD and 100.000đ, are no sum.
        guard let first = amounts.first, amounts.allSatisfy({ $0.unit.lowercased() == first.unit.lowercased() }) else { return nil }
        // What was earned and what was spent.
        if amounts.contains(where: { $0.words.hasPrefix("thu") }), amounts.contains(where: { $0.words.hasPrefix("chi") }) { return nil }
        // Read together, so that one amount tells what "." means in another.
        let digits = Array(amounts.map(\.digits).joined(separator: " "))
        let numbers = LineNumbers(digits, grouping: grouping, decimal: decimal)
        var sum = Decimal(), start = 0, isGrouped = false, places = 0
        for amount in amounts {
            guard let number = numbers.values[start], number.end == start + amount.digits.count, let value = number.value, !value.isNaN,
                  value.magnitude < Decimal(sign: .plus, exponent: 25, significand: 1) else { return nil }
            sum += amount.isNegative ? -value : value
            isGrouped = isGrouped || number.isGrouped
            start = number.end + 1
            let parts = amount.digits.components(separatedBy: numbers.decimal)
            if parts.count == 2 { places = max(places, parts[1].count) }
        }
        // "Week 3" above 12 and 15 may be an amount like them. Above 12.50 or $15 it is not.
        if dates > 0, first.unit.isEmpty, amounts.contains(where: \.isPlain) { return nil }
        // "iPhone 15" or "Bàn 5" among 45.000 and 200.000, but not 15000.
        if isGrouped, amounts.contains(where: { $0.isPlain && ($0.digits.count < 4 || isYear($0.digits)) }) { return nil }
        // Nobody pays 15,5 đồng: there the region reads the sign in another way than the note does.
        if ["đ", "₫", "đồng", "vnđ", "vnd"].contains(first.unit.trimmingCharacters(in: .whitespaces).lowercased()), places > 0 { return nil }
        let result = numbers.write(sum, grouped: isGrouped, places: places)
        guard first.isUnitBefore else { return result + first.unit }
        return result.hasPrefix("-") ? "-" + first.unit + result.dropFirst() : first.unit + result
    }

    private struct Amount {
        /// What stands before it, in lowercase.
        var words: String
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
        guard text.contains(where: \.isNumber) else { return .words }
        var name: String?
        if text.hasPrefix("|") {
            // The last column, and in the first what it is for.
            let cells = text.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard cells.count > 2, cells.last == "", !cells[cells.count - 2].isEmpty else { return .doubt }
            (name, text) = (cells[1], cells[cells.count - 2])
        } else if let equals = text.lastIndex(of: "=") {
            // The result of a calculation, or `Rau = 15.000`. But not `1 USD = 25.400`, and not what has no result yet.
            let before = String(text[..<equals])
            if before.contains(where: \.isNumber), evaluate(Array(before), grouping: grouping, decimal: decimal) == nil { return .doubt }
            (name, text) = (before, text[text.index(after: equals)...].trimmingCharacters(in: .whitespaces))
        }
        let whole = NSRange(text.startIndex..., in: text)
        guard let match = pattern.firstMatch(in: text, range: whole) else { return isDateOrTime(text) ? .words : .doubt }
        let parts = (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        let (words, minus, before, digits, after) = (parts[0], parts[1], parts[2], parts[3], parts[4])
        let isBare = before.isEmpty && after.isEmpty
        if isBare, isDateOrTime(text) { return .words }

        let label = label(name ?? words), first = label.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
        if totals.contains(label) { return .total }
        // `Tổng rau 20.000` may be the sum of some lines above, and "Cộng tác viên" is somebody to pay.
        if totals.contains(first) { return .doubt }
        if minus.isEmpty, less.contains(where: { (" " + label + " ").contains(" " + $0 + " ") }) { return .doubt }
        if isBare, minus.isEmpty, name == nil, let reading = calendar(words, digits) { return reading }
        // "05" and a telephone number are no amounts.
        guard before.isEmpty || after.isEmpty, !matches(digits, "^0[0-9]"), mayStandBefore(words, isNegative: !minus.isEmpty) else { return .doubt }
        return .amount(Amount(words: label, digits: digits, unit: before + after, isUnitBefore: !before.isEmpty, isNegative: !minus.isEmpty))
    }

    /// What takes away, or is left: adding it would be wrong, and only a minus says what is meant.
    private static let less = [
        "giảm", "giảm giá", "khuyến mãi", "chiết khấu", "bớt", "voucher", "hoàn", "hoàn tiền", "hoàn lại", "trả lại", "thối", "còn", "còn lại", "dư", "thành tiền",
        "giam", "giam gia", "khuyen mai", "con lai", "hoan tien", "tra lai", "thanh tien",
        "discount", "coupon", "refund", "off", "less", "change", "balance", "remaining", "left",
    ]
    /// The words that a number behind them belongs to, with the largest one it can be. Not the same words without accents: "Thu 5" may be
    /// what somebody earned.
    private static let days = ["thứ": 7, "ngày": 31, "mùng": 10, "mồng": 10, "tuần": 53, "tháng": 12, "quý": 4, "day": 31, "week": 53, "month": 12]
    private static let months: Set = [
        "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december",
        "jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec",
    ]

    /// `Chi tiêu tháng 12`, `Thứ 2`, `December 2026`. Nil when it has nothing to do with the calendar.
    private static func calendar(_ words: String, _ digits: String) -> Reading? {
        guard words.last?.isWhitespace == true, let word = words.split(whereSeparator: \.isWhitespace).last?.lowercased(), let number = Int(digits) else { return nil }
        if let most = days[word] { return (1...most).contains(number) ? .date : .doubt }
        if ["năm", "year"].contains(word) { return isYear(digits) ? .date : .doubt }
        if months.contains(word) { return (1...31).contains(number) || isYear(digits) ? .date : .doubt }
        return nil
    }
    private static func isYear(_ digits: String) -> Bool { digits.count == 4 && ["19", "20"].contains(digits.prefix(2)) }

    /// `Ăn sáng 8:30` and `Đi chợ 28/12` name no amount.
    private static func isDateOrTime(_ text: String) -> Bool {
        let rest = text.replacingOccurrences(
            of: "(?<![0-9.,/:-])([0-9]{1,2}:[0-9]{2}|[0-9]{1,2}[hH]([0-9]{2})?|[0-9]{1,2}/[0-9]{1,2}(/[0-9]{4})?|[0-9]{4}-[0-9]{2}-[0-9]{2})(?![0-9.,/:-])",
            with: "", options: .regularExpression)
        return !rest.contains(where: \.isNumber)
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
