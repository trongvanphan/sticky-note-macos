import Foundation

/// `Tổng =` and `Total =` add the amounts that end the lines above (F-54). As with every calculation, a line that may mean something
/// else leaves the whole without a result: a sum that is wrong by one line looks right.
extension Calculation {
    private static let totals: Set = [
        "tổng", "tổng cộng", "tổng tiền", "tổng số", "tổng số tiền", "cộng", "tong", "tong cong", "tong tien", "tong so", "tong so tien",
        "total", "sum", "subtotal", "in total",
    ]

    static func isTotal(_ text: [Character]) -> Bool {
        var words = String(text).trimmingCharacters(in: .whitespaces).lowercased()
        if words.hasSuffix(":") { words = words.dropLast().trimmingCharacters(in: .whitespaces) }
        return totals.contains(words)
    }

    /// The lines right above, or above one empty line, up to the next empty line or the total before.
    static func total(above text: String, grouping: String, decimal: String) -> String? {
        var lines = text.components(separatedBy: "\n").dropLast()
        while let last = lines.last, last.allSatisfy(\.isWhitespace) { lines.removeLast() }
        var amounts: [Amount] = []
        for line in lines.reversed() {
            if line.allSatisfy(\.isWhitespace) { break }
            let prefix = ListEditing.line(in: line, at: 0).prefixLength
            var content = (line as NSString).substring(from: prefix).trimmingCharacters(in: .whitespaces)
            if let equals = content.lastIndex(of: "=") {
                if isTotal(Array(content[..<equals])) { break }
                // The result of a calculation. Without one, it is not known yet.
                content = content[content.index(after: equals)...].trimmingCharacters(in: .whitespaces)
                guard !content.isEmpty else { return nil }
            } else if content.hasPrefix("|") {
                // The last column of a table.
                let cells = content.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
                content = cells.count > 2 ? cells[cells.count - 2] : ""
                if content.isEmpty, line.contains(where: \.isNumber) { return nil }
            }
            switch amount(in: content) {
            case .words: continue
            case .doubt: return nil
            case .amount(let amount): amounts.append(amount)
            }
        }
        // 35k and 20.000, or 5 USD and 100.000đ, are no sum.
        guard let first = amounts.first, amounts.allSatisfy({ $0.unit.lowercased() == first.unit.lowercased() }) else { return nil }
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
        let result = numbers.write(sum, grouped: isGrouped, places: places)
        guard let sign = first.unit.first, "$€£¥".contains(sign), first.isUnitBefore else { return result + first.unit }
        return result.hasPrefix("-") ? "-" + first.unit + result.dropFirst() : first.unit + result
    }

    private struct Amount {
        var digits: String, unit: String, isUnitBefore: Bool, isNegative: Bool
    }
    private enum Reading { case words, doubt, amount(Amount) }

    /// `Cà phê 35.000đ`, `Rau: 15k`, `Lunch $12.50`, `Giảm giá: -20.000`.
    private static func amount(in line: String) -> Reading {
        // "1. Cà phê": the number of the item.
        let text = line.replacingOccurrences(of: "^[0-9]+[.)] +(?=\\D)", with: "", options: .regularExpression)
        guard text.contains(where: \.isNumber) else { return .words }
        let pattern = "^(.*?)([-−]?)([$€£¥]?)([0-9]+(?:[.,][0-9]+)*)( ?(?:đồng|đ|₫|vnđ|vnd|k|tr|triệu|nghìn|ngàn|usd|eur|\\$|€|£|¥))?$"
        guard let match = text.wholeParts(of: pattern) else { return isDateOrTime(text) ? .words : .doubt }
        let (words, minus, before, digits, after) = (match[0], match[1], match[2], match[3], match[4])
        guard before.isEmpty || after.isEmpty else { return .doubt }
        if after.isEmpty, before.isEmpty, isDateOrTime(text) { return .words }
        // "05" and a telephone number are no amounts.
        guard !matches(digits, "^0[0-9]"), mayStandBefore(words, isNegative: !minus.isEmpty) else { return .doubt }
        return .amount(Amount(digits: digits, unit: before + after, isUnitBefore: !before.isEmpty, isNegative: !minus.isEmpty))
    }

    /// `Ăn sáng 8:30` and `Đi chợ 28/12` name no amount.
    private static func isDateOrTime(_ text: String) -> Bool {
        let rest = text.replacingOccurrences(
            of: "(?<![0-9.,/:-])([0-9]{1,2}:[0-9]{2}|[0-9]{1,2}[hH]([0-9]{2})?|[0-9]{1,2}/[0-9]{1,2}(/[0-9]{4})?|[0-9]{4}-[0-9]{2}-[0-9]{2})(?![0-9.,/:-])",
            with: "", options: .regularExpression)
        return !rest.contains(where: \.isNumber)
    }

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
        return (isWord(end) || isDigit(end) || ")\"”".contains(end)) && word != "x" && !calculating.contains(word)
    }
}

private extension String {
    /// What the groups of a pattern found; empty for a group without a match. Ignores case.
    func wholeParts(of pattern: String) -> [String]? {
        // The pattern is a constant of this file.
        let expression = try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        guard let match = expression.firstMatch(in: self, range: NSRange(startIndex..., in: self)) else { return nil }
        return (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: self).map { String(self[$0]) } ?? "" }
    }
}
