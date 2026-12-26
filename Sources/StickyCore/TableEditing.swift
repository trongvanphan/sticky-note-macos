import Foundation

/// Tables written with pipes, as in Markdown: rows that begin with `|`, the second one of dashes. They stay ordinary lines
/// of text; this finds their cells and says what Tab and Return do in them. Pure; all offsets are UTF-16.
public enum TableEditing {
    public struct Row: Equatable, Sendable {
        /// Without the line break.
        public var range: NSRange
        /// What stands between the pipes, spaces included.
        public var cells: [NSRange]
        public var isDelimiter: Bool
    }

    // MARK: Finding

    /// Every table in a text.
    public static func tables(in text: String) -> [[Row]] {
        guard text.utf8.contains(UInt8(ascii: "|")) else { return [] }
        let text = text as NSString
        var tables: [[Row]] = [], rows: [Row] = [], start = 0
        func finish() {
            if rows.count > 1, rows[1].isDelimiter { tables.append(rows) }
            rows = []
        }
        while start <= text.length {
            let line = lineRange(in: text, at: start)
            if let row = row(line, in: text) { rows.append(row) } else { finish() }
            start = NSMaxRange(line) + 1
        }
        finish()
        return tables
    }

    /// The table that `location` is in, and the index of its row.
    private static func table(in text: NSString, at location: Int) -> (rows: [Row], index: Int)? {
        guard location <= text.length, let current = row(lineRange(in: text, at: location), in: text) else { return nil }
        var rows = [current]
        while rows[0].range.location > 0, let before = row(lineRange(in: text, at: rows[0].range.location - 1), in: text) {
            rows.insert(before, at: 0)
        }
        let index = rows.count - 1
        while NSMaxRange(rows[rows.count - 1].range) < text.length,
              let after = row(lineRange(in: text, at: NSMaxRange(rows[rows.count - 1].range) + 1), in: text) {
            rows.append(after)
        }
        return rows.count > 1 && rows[1].isDelimiter ? (rows, index) : nil
    }

    private static func lineRange(in text: NSString, at location: Int) -> NSRange {
        var start = location, end = location
        while start > 0, text.character(at: start - 1) != Unit.newline { start -= 1 }
        while end < text.length, text.character(at: end) != Unit.newline { end += 1 }
        return NSRange(location: start, length: end - start)
    }

    private static let pipe: UInt16 = 0x7C

    private static func row(_ line: NSRange, in text: NSString) -> Row? {
        guard line.length > 1, text.character(at: line.location) == pipe else { return nil }
        var cells: [NSRange] = [], start = line.location + 1
        for i in start..<NSMaxRange(line) where text.character(at: i) == pipe {
            cells.append(NSRange(location: start, length: i - start))
            start = i + 1
        }
        // While a row is typed, its last pipe is still missing.
        let rest = NSRange(location: start, length: NSMaxRange(line) - start)
        if !trimmed(rest, in: text).isEmpty { cells.append(rest) }
        guard !cells.isEmpty else { return nil }
        let isDelimiter = cells.allSatisfy { cell in
            let words = trimmed(cell, in: text)
            return words.contains("-") && words.allSatisfy { $0 == "-" || $0 == ":" }
        }
        return Row(range: line, cells: cells, isDelimiter: isDelimiter)
    }

    private static func trimmed(_ range: NSRange, in text: NSString) -> String {
        text.substring(with: range).trimmingCharacters(in: .whitespaces)
    }

    // MARK: Keys

    /// Return: a new row below, also when Tab has selected the words of a cell. In an empty last row it ends the table.
    public static func newline(in string: String, selection: NSRange) -> TextEdit? {
        let text = string as NSString
        guard let (rows, index) = table(in: text, at: selection.location) else { return nil }
        let row = rows[index]
        guard NSMaxRange(selection) <= NSMaxRange(row.range) else { return nil }
        // In front of the table: that makes room above it.
        guard selection.location > row.range.location else { return nil }
        if index > 1, index == rows.count - 1, row.cells.allSatisfy({ trimmed($0, in: text).isEmpty }) {
            return TextEdit([.init(row.range, "")], selection: NSRange(location: row.range.location, length: 0))
        }
        return newRow(below: rows[max(index, 1)], columns: rows[0].cells.count)
    }

    private static func newRow(below row: Row, columns: Int) -> TextEdit {
        let end = NSMaxRange(row.range)
        return TextEdit([.init(NSRange(location: end, length: 0), "\n" + line(Array(repeating: "", count: columns)))],
                        selection: NSRange(location: end + 3, length: 0))
    }

    /// Tab and Shift-Tab: to the next or the previous cell, with its words selected. After the last cell comes a new row.
    public static func move(in string: String, selection: NSRange, by step: Int) -> TextEdit? {
        let text = string as NSString
        guard let (rows, index) = table(in: text, at: selection.location) else { return nil }
        let cells = rows.flatMap { $0.isDelimiter ? [] : $0.cells }
        let here: Int
        if rows[index].isDelimiter {
            here = rows[0].cells.count - (step > 0 ? 1 : 0)
        } else {
            // The place right behind the last pipe belongs to the last cell.
            here = cells.lastIndex { $0.location <= max(selection.location, rows[index].range.location + 1) } ?? 0
        }
        let target = here + step
        if target >= cells.count { return newRow(below: rows[rows.count - 1], columns: rows[0].cells.count) }
        guard target >= 0 else { return TextEdit([], selection: selection) }
        return TextEdit([], selection: words(of: cells[target], in: text))
    }

    /// The words of a cell, or the place where they would begin.
    private static func words(of cell: NSRange, in text: NSString) -> NSRange {
        var start = cell.location, end = NSMaxRange(cell)
        while start < end, text.character(at: start) == Unit.space { start += 1 }
        guard start < end else { return NSRange(location: cell.location + min(1, cell.length), length: 0) }
        while text.character(at: end - 1) == Unit.space { end -= 1 }
        return NSRange(location: start, length: end - start)
    }

    // MARK: Making

    /// A table of these rows; the first one is its head. Short rows are filled up.
    public static func table(_ rows: [[String]]) -> String {
        let columns = rows.map(\.count).max() ?? 0
        guard columns > 0 else { return "" }
        var lines = rows.map { line($0 + Array(repeating: "", count: columns - $0.count)) }
        lines.insert(line(Array(repeating: "---", count: columns)), at: 1)
        return lines.joined(separator: "\n")
    }

    private static func line(_ cells: [String]) -> String {
        // A pipe or a line break in a cell would end it.
        "|" + cells.map { cell in
            let words = cell.replacingOccurrences(of: "|", with: "¦").split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return " \(words) |"
        }.joined()
    }
}
