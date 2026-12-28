import Foundation

/// The result of a line that ends in `=` (F-43). Pure; offsets are UTF-16. Where a reading is in doubt there is no result: a
/// wrong number in a note is worse than none.
public enum Calculation {
    /// Return at the end of a line such as `Coffee: 35.000 x 3 =`: writes the result behind it, without the line break.
    /// `grouping` and `decimal` are the separators of the region, for a line that does not show its own.
    public static func result(in text: String, selection: NSRange, grouping: String, decimal: String) -> TextEdit? {
        guard selection.length == 0 else { return nil }
        let line = ListEditing.line(in: text, at: selection.location)
        guard selection.location == NSMaxRange(line.range), line.range.length > line.prefixLength else { return nil }
        let content = Array((text as NSString).substring(with: NSRange(
            location: line.range.location + line.prefixLength, length: line.range.length - line.prefixLength)))
        guard content.count <= 200, let equals = content.lastIndex(where: { !$0.isWhitespace }), content[equals] == "=" else { return nil }
        let before = Array(content[..<equals])
        guard let result = isTotal(before)
                ? total(above: (text as NSString).substring(to: line.range.location), grouping: grouping, decimal: decimal)
                : evaluate(before, grouping: grouping, decimal: decimal) else { return nil }
        let string = (equals == content.count - 1 ? " " : "") + result
        return TextEdit([.init(selection, string)],
                        selection: NSRange(location: selection.location + string.utf16.count, length: 0))
    }

    /// The longest calculation that ends where the text ends.
    static func evaluate(_ text: [Character], grouping: String, decimal: String) -> String? {
        let numbers = LineNumbers(text, grouping: grouping, decimal: decimal)
        for start in text.indices where isStart(start, in: text) {
            var parser = Parser(text: text, numbers: numbers.values, position: start)
            guard let value = parser.whole() else { continue }
            // Dividing by zero, or more digits than `Decimal` has.
            guard !value.isNaN, !isInDoubt(text, from: start, value) else { return nil }
            return numbers.write(parser.isRounded ? rounded(value) : value, grouped: parser.isGrouped)
        }
        return nil
    }

    /// Words may stand before it, and end with a space or a colon.
    private static func isStart(_ index: Int, in text: [Character]) -> Bool {
        !text[index].isWhitespace && (index == 0 || text[index - 1].isWhitespace || text[index - 1] == ":")
    }

    /// Whether it may mean something else: a date, a time, or the end of what could not be read (`35.000đ - 5.000 x 2`).
    private static func isInDoubt(_ text: [Character], from start: Int, _ value: Decimal) -> Bool {
        let calculation = String(text[start...])
        guard !matches(calculation, datesAndTimes) else { return true }
        // What ends in an equals sign is done with.
        let before = String(text[..<start].split(separator: "=", omittingEmptySubsequences: false).last ?? []).trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "^([-*•] )?\\[[ xX]?\\]\\s*|^[0-9]+[.)] +(?=\\p{L})", with: "", options: .regularExpression)
        if before.isEmpty { return false }
        guard mayStandBefore(before) else { return true }
        if before.hasSuffix(":") { return false }
        // `Table 5 : 3 x 4` and `Table 5 - 35.000 x 2` count something for table 5, and `Coffee -35.000 x 3` is no debt.
        return matches(calculation, "^[-−]|^[0-9.,]+\\s*:") || (value < 0 && matches(calculation, "^[0-9.,]+\\s*[-−]"))
    }

    /// 8:30, 1:2:3, 1/5/2024, 25-12-2024, 2024-12-25, 05 as in 05/12 or a telephone number, and 0x10.
    static let datesAndTimes = "(?<![0-9.,])[0-9]{1,2}:[0-9]{2}(?![0-9])|[0-9]:[0-9]+:[0-9]|[0-9]/[0-9]+/[0-9]"
        + "|(?<![0-9])([0-9]{1,2}-[0-9]{1,2}-(19|20)[0-9]{2}|(19|20)[0-9]{2}-[0-9]{1,2}-[0-9]{1,2})(?![0-9])|(?<![0-9.,])0([0-9]|[xX][0-9])"

    static func matches(_ text: String, _ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }

    /// Words that would change the number behind them, or are the end of one.
    static let calculating: Set = [
        "sin", "cos", "tan", "log", "ln", "sqrt", "minus", "plus", "times", "over", "half", "hundred", "thousand", "million", "billion",
        "căn", "âm", "trừ", "cộng", "nhân", "chia", "gấp", "nửa", "mươi", "trăm", "nghìn", "ngàn", "triệu", "tỷ", "tỉ",
    ]

    /// Words, with a space, a dash or a colon behind them. Only a label with its colon (`Table 5:`) may hold a number.
    private static func mayStandBefore(_ before: String) -> Bool {
        var words = before
        let sign = "-–—:".contains(before.last!) ? words.removeLast() : nil
        let isLabel = sign == ":" && words.last?.isWhitespace == false
        words = words.trimmingCharacters(in: .whitespaces)
        guard let first = words.first, isWord(first), let last = words.last else { return false }
        let parts = words.split(whereSeparator: \.isWhitespace)
        if parts.count > 1 || sign != ":", parts.contains(where: { $0 == "x" || $0 == "X" }) { return false }

        if isLabel {
            guard isWord(last) || isDigit(last) || last == ")", !words.contains(where: { "+*×÷^√%<>−➕➖✖➗".contains($0) }),
                  words.filter({ $0 == "(" }).count == words.filter({ $0 == ")" }).count else { return false }
            // 5, 1/5 and B12, but no amount: 35.000, 35000 or 20k.
            return parts.allSatisfy { part in
                !part.contains(where: \.isNumber) || part.first.map(isWord) == true || matches(String(part), "^([0-9]{1,3}|[0-9]+/[0-9/]+)$")
            }
        }
        // `a - 3 x 4` is algebra.
        if let sign, sign != ":", words.count == 1, first.isLetter { return false }
        return isWord(last) && !calculating.contains(parts.last?.lowercased() ?? "")
            && words.allSatisfy { isWord($0) || $0.isWhitespace || "-'’".contains($0) } && !parts.contains("-")
    }

    /// A letter or an emoji, but none that calculates.
    static func isWord(_ character: Character) -> Bool {
        if character.isNumber || "➕➖✖➗".unicodeScalars.contains(character.unicodeScalars.first!) { return false }
        return character.isLetter || character.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F }
    }

    /// At most ten decimals, counted from the first one that is not zero.
    private static func rounded(_ value: Decimal) -> Decimal {
        func round(_ value: Decimal, _ places: Int) -> Decimal {
            var value = value, result = Decimal()
            NSDecimalRound(&result, &value, places, .plain)
            return result
        }
        // First without what a third leaves in the last digits, or 1/3 + 1/3 + 1/3 - 1 would not be zero.
        let value = round(value, 28)
        var places = 10, unit = Decimal(sign: .plus, exponent: -1, significand: 1)
        while !value.isZero, value.magnitude < unit {
            places += 1
            unit /= 10
        }
        return round(value, places)
    }

    static func isDigit(_ character: Character) -> Bool { ("0"..."9").contains(character) }
}

/// The numbers of a line, and what "." and "," mean on it.
struct LineNumbers {
    struct Number {
        var end: Int
        /// `nil` when it is none, such as the date 1.2.2024.
        var value: Decimal?
        var isGrouped = false
    }
    /// By the place where they begin. "Not a number" where it can be read in two ways.
    private(set) var values: [Int: Number] = [:]
    private let grouping: String
    let decimal: String

    init(_ text: [Character], grouping: String, decimal: String) {
        var words: [(start: Int, characters: ArraySlice<Character>)] = []
        var i = 0
        while i < text.count {
            guard Calculation.isDigit(text[i]) else { i += 1; continue }
            let start = i
            while i < text.count, Calculation.isDigit(text[i])
                || (Self.isSeparator(text[i]) && i + 1 < text.count && Calculation.isDigit(text[i + 1])) { i += 1 }
            words.append((start, text[start..<i]))
        }

        // What the numbers prove that can be read in one way only.
        var groups: [Character] = [], decimals: [Character] = []
        for word in words {
            let separators = word.characters.filter(Self.isSeparator)
            guard let last = separators.last, let first = separators.first else { continue }
            if first != last {
                groups.append(first)
                decimals.append(last)
            } else if separators.count > 1 || Self.endsInThousands(word.characters) {
                groups.append(last)
            } else if !Self.isGrouped(word.characters, by: last) {
                decimals.append(last)
            }
        }
        /// 0.750, 1234.567 or 1.5555, which show that 1.000 on the same line may be one.
        func hasManyDecimals(_ separator: Character) -> Bool {
            words.contains { word in
                let parts = word.characters.split(separator: separator, omittingEmptySubsequences: false)
                return parts.count == 2 && parts[1].count >= 3 && parts[1].allSatisfy(Calculation.isDigit)
                    && !Self.isGrouped(word.characters, by: separator)
            }
        }
        let (provenGroups, provenDecimals) = (groups, decimals)
        // Once for each sign, or a long list would be gone through for every number in it.
        let signsWithManyDecimals = [Character](".,").filter(hasManyDecimals)
        for word in words {
            let separators = word.characters.filter(Self.isSeparator)
            var group: Character?, point: Character?, isInDoubt = false
            if let first = separators.first, let last = separators.last {
                let other: Character = last == "." ? "," : "."
                if first != last {
                    (group, point) = (first, last)
                } else if separators.count > 1 {
                    group = last
                } else if !Self.isGrouped(word.characters, by: last) {
                    point = last
                } else if Self.endsInThousands(word.characters) {
                    group = last
                    isInDoubt = signsWithManyDecimals.contains(last) || (provenDecimals.contains(last) && provenGroups.contains(other))
                } else {
                    // The line says one thing and another number, or the region, the opposite.
                    isInDoubt = provenDecimals.contains(last) || (String(last) == grouping && provenGroups.contains(other))
                    if provenGroups.contains(last) || provenDecimals.contains(other) || String(last) == grouping { group = last } else { point = last }
                }
            }
            if let group { groups.append(group) }
            if let point { decimals.append(point) }
            values[word.start] = Number(end: word.characters.endIndex, value: isInDoubt ? .nan : Self.value(word.characters, group, point),
                                        isGrouped: group != nil)
        }

        let group = groups.first.map(String.init)
        self.grouping = group ?? grouping
        // Both ways of writing on one line, as in 1.5 x 35.000: the thousands keep theirs.
        self.decimal = decimals.first { String($0) != group }.map(String.init) ?? group.map { $0 == "." ? "," : "." } ?? decimal
    }

    /// 35.000 is thousands in every region: nobody writes a round number with three decimals.
    private static func endsInThousands(_ word: ArraySlice<Character>) -> Bool {
        word.suffix(3).elementsEqual("000") && word.dropLast(3).last.map(isSeparator) == true && word.first != "0"
    }

    private static func isSeparator(_ character: Character) -> Bool { character == "." || character == "," }

    /// One to three digits, not beginning with zero, then threes.
    private static func isGrouped(_ digits: ArraySlice<Character>, by separator: Character) -> Bool {
        let parts = digits.split(separator: separator, omittingEmptySubsequences: false)
        return parts[0].count <= 3 && parts[0].first != "0" && parts.dropFirst().allSatisfy { $0.count == 3 }
    }

    private static func value(_ word: ArraySlice<Character>, _ group: Character?, _ point: Character?) -> Decimal? {
        let parts = point.map { word.split(separator: $0) } ?? [word]
        guard parts.count <= 2, group.map({ isGrouped(parts[0], by: $0) }) ?? true else { return nil }
        // A group inside the decimals.
        guard parts.dropFirst().allSatisfy({ $0.allSatisfy(Calculation.isDigit) }) else { return nil }
        let digits = parts.map { String($0.filter(Calculation.isDigit)) }.joined(separator: ".")
        // `Decimal` holds 38 digits and would drop the others in silence.
        return digits.count <= 38 ? Decimal(string: digits, locale: Locale(identifier: "en_US_POSIX")) : .nan
    }

    /// With at least `places` decimals, unless it has none: 20.50, as in 12.50 + 8.
    func write(_ value: Decimal, grouped: Bool, places: Int = 0) -> String {
        var parts = "\(value.magnitude)".split(separator: ".").map(String.init)
        if parts.count > 1 { parts[1] += String(repeating: "0", count: max(0, places - parts[1].count)) }
        var whole = String(parts[0])
        if grouped {
            var place = whole.count - 3
            while place > 0 {
                whole.insert(contentsOf: grouping, at: whole.index(whole.startIndex, offsetBy: place))
                place -= 3
            }
        }
        return (value < 0 ? "-" : "") + whole + (parts.count > 1 ? decimal + parts[1] : "")
    }
}

/// Reads a calculation from `position` to the end of the text. Every function gives `nil` where there is none, and "not a
/// number" where there is one without a result.
private struct Parser {
    let text: [Character]
    let numbers: [Int: LineNumbers.Number]
    var position: Int
    private(set) var isGrouped = false
    /// After a division, whose result may have no end.
    private(set) var isRounded = false
    private var operators = 0
    private var depth = 0

    init(text: [Character], numbers: [Int: LineNumbers.Number], position: Int) {
        self.text = text
        self.numbers = numbers
        self.position = position
    }

    mutating func whole() -> Decimal? {
        guard let value = sum()?.value, next() == nil, operators > 0 else { return nil }
        return value
    }

    /// The next character that is no space.
    private mutating func next() -> Character? {
        while position < text.count, text[position].isWhitespace { position += 1 }
        return position < text.count ? text[position] : nil
    }

    private mutating func sum() -> (value: Decimal, isPercent: Bool)? {
        var start = position
        guard var (result, isPercent) = product() else { return nil }
        // A sum that begins with a percentage could be one of percentages or of numbers.
        let beginsWithPercent = isPercent
        var days = [day(from: start)]
        while let sign = next(), "+-−".contains(sign) {
            position += 1
            operators += 1
            start = position
            guard let term = product() else { return nil }
            days.append(day(from: start))
            // As on a pocket calculator: 200 + 10% is 220.
            let part = term.isPercent ? checked(result * term.value) : term.value
            result = beginsWithPercent ? .nan : checked(sign == "+" ? result + part : result - part)
            isPercent = false
        }
        let found = days.compactMap { $0 }
        // 31/12 - 25/12 and 25/12 + 7 are about days, 10/2 + 3 is not.
        if days.count > 1, found.count > 1 || found.contains(true) { result = .nan }
        return (result, isPercent)
    }

    /// `nil` when what was just read cannot be a day and a month; `true` when it is hardly a division, such as 25/12.
    private func day(from start: Int) -> Bool? {
        let parts = String(text[start..<position]).trimmingCharacters(in: .whitespaces).split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, let a = Int(parts[0]), let b = Int(parts[1]), a > 0, b > 0, min(a, b) <= 12, max(a, b) <= 31 else { return nil }
        return b > 12 || (a > b && a % b != 0)
    }

    private mutating func product() -> (value: Decimal, isPercent: Bool)? {
        guard var result = factor() else { return nil }
        while let sign = next(), "xX×*/÷".contains(sign) || (sign == ":" && !isPunctuation) {
            position += 1
            operators += 1
            guard let value = factor()?.value else { return nil }
            if "xX×*".contains(sign) {
                result = (checked(result.value * value), false)
            } else {
                isRounded = true
                result = (value.isZero ? .nan : checked(quotient(result.value, value)), false)
            }
        }
        return result
    }

    /// `Decimal` sometimes gets only twenty digits of a quotient right. What is left over, divided again, gives the others.
    private func quotient(_ a: Decimal, _ b: Decimal) -> Decimal {
        let first = a / b
        return first + (a - first * b) / b
    }

    /// The colon of `Table 5: 3 x 4`, which ends words.
    private var isPunctuation: Bool {
        !text[position - 1].isWhitespace && position + 1 < text.count && text[position + 1].isWhitespace
    }

    private mutating func factor() -> (value: Decimal, isPercent: Bool)? {
        // Nobody nests this deep, and 200 brackets are more than the stack of a background thread holds.
        depth += 1
        defer { depth -= 1 }
        guard depth <= 20, let first = next() else { return nil }
        if first == "-" || first == "−" {
            position += 1
            // With a space behind it, it is a dash: `Coffee - 35.000 x 3`.
            guard position < text.count, !text[position].isWhitespace, let (value, isPercent) = factor() else { return nil }
            return (value.isNaN ? value : -value, isPercent)
        }
        var value: Decimal, isPercent = false
        if first == "(" {
            position += 1
            guard let inner = sum(), next() == ")" else { return nil }
            position += 1
            (value, isPercent) = inner
        } else {
            guard let number = numbers[position], let known = number.value else { return nil }
            position = number.end
            if number.isGrouped { isGrouped = true }
            value = known
        }
        guard next() == "%" else { return (value, isPercent) }
        position += 1
        value = checked(value * Decimal(sign: .plus, exponent: -2, significand: 1))
        return (value, true)
    }

    /// Up to here ten decimals are right with the 38 digits of `Decimal`.
    private func checked(_ value: Decimal) -> Decimal {
        value.isNaN || value.magnitude >= Decimal(sign: .plus, exponent: 28, significand: 1) ? .nan : value
    }
}
