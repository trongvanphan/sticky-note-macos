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
        guard content.count <= 200, let equals = content.lastIndex(where: { !$0.isWhitespace }), content[equals] == "=",
              let result = evaluate(Array(content[..<equals]), grouping: grouping, decimal: decimal) else { return nil }
        let string = (equals == content.count - 1 ? " " : "") + result
        return TextEdit([.init(selection, string)],
                        selection: NSRange(location: selection.location + string.utf16.count, length: 0))
    }

    /// The longest calculation that ends where the text ends.
    private static func evaluate(_ text: [Character], grouping: String, decimal: String) -> String? {
        let numbers = LineNumbers(text, grouping: grouping, decimal: decimal)
        for start in text.indices where isStart(start, in: text) {
            var parser = Parser(text: text, numbers: numbers.values, position: start)
            guard let value = parser.whole() else { continue }
            // Dividing by zero, or more digits than `Decimal` has.
            guard !value.isNaN, !isPart(start, of: text) else { return nil }
            return numbers.write(parser.isRounded ? rounded(value) : value, grouped: parser.isGrouped)
        }
        return nil
    }

    /// Words may stand before it, and end with a space or a colon.
    private static func isStart(_ index: Int, in text: [Character]) -> Bool {
        !text[index].isWhitespace && (index == 0 || text[index - 1].isWhitespace || text[index - 1] == ":")
    }

    /// Whether what stands before belongs to it but could not be read: `a + 3 x 4`, or the 35 of `35 000 x 3`.
    private static func isPart(_ start: Int, of text: [Character]) -> Bool {
        guard let before = text[..<start].lastIndex(where: { !$0.isWhitespace }) else { return false }
        switch text[before] {
        case "+", "−", "*", "×", "/", "÷", "(": return true
        case "x", "X": return before == 0 || text[before - 1].isWhitespace || isDigit(text[before - 1])
        case let character where isDigit(character): return text[start...].prefix(while: isDigit).count == 3
        default: return false
        }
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

    fileprivate static func isDigit(_ character: Character) -> Bool { ("0"..."9").contains(character) }
}

/// The numbers of a line, and what "." and "," mean on it.
private struct LineNumbers {
    struct Number {
        var end: Int
        /// `nil` when it is none, such as the date 1.2.2024.
        var value: Decimal?
        var isGrouped = false
    }
    /// By the place where they begin.
    private(set) var values: [Int: Number] = [:]
    private let grouping: String
    private let decimal: String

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
        for word in words {
            let separators = word.characters.filter(Self.isSeparator)
            var group: Character?, point: Character?
            if let first = separators.first, let last = separators.last {
                let other: Character = last == "." ? "," : "."
                if first != last {
                    (group, point) = (first, last)
                } else if separators.count > 1 || Self.endsInThousands(word.characters) || (Self.isGrouped(word.characters, by: last) && (
                    groups.contains(last) || decimals.contains(other) || (String(last) == grouping && !groups.contains(other)))) {
                    group = last
                } else {
                    point = last
                }
            }
            if let group { groups.append(group) }
            if let point { decimals.append(point) }
            values[word.start] = Number(end: word.characters.endIndex, value: Self.value(word.characters, group, point),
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

    func write(_ value: Decimal, grouped: Bool) -> String {
        let parts = "\(value.magnitude)".split(separator: ".")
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
        guard let value = sum(), next() == nil, operators > 0 else { return nil }
        return value
    }

    /// The next character that is no space.
    private mutating func next() -> Character? {
        while position < text.count, text[position].isWhitespace { position += 1 }
        return position < text.count ? text[position] : nil
    }

    private mutating func sum() -> Decimal? {
        guard var result = product()?.value else { return nil }
        while let sign = next(), "+-−".contains(sign) {
            position += 1
            operators += 1
            guard let (value, isPercent) = product() else { return nil }
            // As on a pocket calculator: 200 + 10% is 220.
            let part = isPercent ? checked(result * value) : value
            result = checked(sign == "+" ? result + part : result - part)
        }
        return result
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
                result = (value.isZero ? .nan : checked(result.value / value), false)
            }
        }
        return result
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
        var value: Decimal
        if first == "(" {
            position += 1
            guard let inner = sum(), next() == ")" else { return nil }
            position += 1
            value = inner
        } else {
            guard let number = numbers[position], let known = number.value else { return nil }
            position = number.end
            if number.isGrouped { isGrouped = true }
            value = known
        }
        guard next() == "%" else { return (value, false) }
        position += 1
        value = checked(value * Decimal(sign: .plus, exponent: -2, significand: 1))
        return (value, true)
    }

    /// Up to here ten decimals are right with the 38 digits of `Decimal`.
    private func checked(_ value: Decimal) -> Decimal {
        value.isNaN || value.magnitude >= Decimal(sign: .plus, exponent: 28, significand: 1) ? .nan : value
    }
}
