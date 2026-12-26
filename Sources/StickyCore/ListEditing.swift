import Foundation

/// A change to the text, as small replacements so that styles around them survive.
public struct TextEdit: Equatable, Sendable {
    public struct Replacement: Equatable, Sendable {
        public var range: NSRange
        public var string: String
        public init(_ range: NSRange, _ string: String) { self.range = range; self.string = string }
    }
    /// Sorted by position, in coordinates of the text before the edit. Apply them last to first.
    public var replacements: [Replacement]
    /// The selection afterwards, in coordinates of the new text.
    public var selection: NSRange
    public init(_ replacements: [Replacement], selection: NSRange) {
        self.replacements = replacements
        self.selection = selection
    }
}

public enum LineKind: Equatable, Sendable { case plain, bullet, todo, done }

public struct Line: Equatable, Sendable {
    /// Without the line break.
    public var range: NSRange
    public var kind: LineKind
    /// Number of leading tabs.
    public var level: Int
    /// Tabs, marker and the space after it. For a plain line: the tabs.
    public var prefixLength: Int
}

/// What list keys and commands do to the text. Pure; all offsets are UTF-16. `nil` means "do what a text view does".
public enum ListEditing {
    // MARK: Lines

    /// The line that holds `location`. The end of a line belongs to that line, not to the next one.
    public static func line(in text: String, at location: Int) -> Line {
        let text = text as NSString
        return line(startingAt: lineStart(in: text, at: location), in: text)
    }

    /// The lines that `range` touches. Like `NSString.lineRange(for:)`, a range that ends with a line break does not
    /// touch the line after it.
    public static func lines(in text: String, covering range: NSRange) -> [Line] {
        let text = text as NSString
        let range = clamp(range, to: text)
        var lines = [line(startingAt: lineStart(in: text, at: range.location), in: text)]
        while let next = nextLineStart(after: lines[lines.count - 1], in: text), next < NSMaxRange(range) {
            lines.append(line(startingAt: next, in: text))
        }
        return lines
    }

    /// Finds the list marker of a line. Also used by `Markdown`, so that both agree on what a list is.
    static func parseLine(from start: Int, to end: Int, unitAt: (Int) -> UInt16) -> Line {
        var i = start
        while i < end, unitAt(i) == Unit.tab { i += 1 }
        var line = Line(range: NSRange(location: start, length: end - start), kind: .plain, level: i - start, prefixLength: i - start)
        if i + 1 < end, unitAt(i + 1) == Unit.space {
            switch unitAt(i) {
            case Unit.bullet: line.kind = .bullet
            case Unit.todo: line.kind = .todo
            case Unit.done: line.kind = .done
            default: return line
            }
            line.prefixLength += 2
        }
        return line
    }

    // MARK: Keys

    /// Return: continue a list (a done item is followed by an open one), or end it on an empty item (first outdent).
    public static func newline(in text: String, selection: NSRange) -> TextEdit? {
        let string = text as NSString
        let selection = clamp(selection, to: string)
        let line = line(in: text, at: selection.location)
        // Before the marker, Return moves the whole item down, as in any text.
        guard line.kind != .plain, selection.location > line.range.location else { return nil }

        if selection.length == 0, line.contentStart == NSMaxRange(line.range) {
            return line.level > 0
                ? edit([.init(NSRange(location: line.range.location, length: 1), "")], moving: selection)
                : edit([.init(line.range, "")], moving: selection)
        }

        let tabs = String(repeating: "\t", count: line.level)
        let prefix = tabs + (line.kind == .bullet ? "• " : "☐ ")
        let start = max(selection.location, line.contentStart)
        let end = max(NSMaxRange(selection), start)
        if line.kind == .done, start == line.contentStart, end == start {
            // The ticked text moves down with its tick; the new item above it is open.
            return TextEdit(
                [.init(NSRange(location: line.range.location, length: 0), prefix + "\n")],
                selection: NSRange(location: start + prefix.utf16.count + 1, length: 0))
        }
        let last = self.line(in: text, at: end)
        if last.range.location > line.range.location, last.kind != .plain, end <= last.contentStart {
            // The selection ends before the text of another item, which keeps its own marker.
            return TextEdit(
                [.init(NSRange(location: start, length: last.range.location - start), "\n")],
                selection: NSRange(location: start + 1 + last.prefixLength, length: 0))
        }
        return TextEdit(
            [.init(NSRange(location: start, length: end - start), "\n" + prefix)],
            selection: NSRange(location: start + 1 + prefix.utf16.count, length: 0))
    }

    /// Tab (+1) and Shift-Tab (-1). `nil` on plain lines for Tab.
    public static func indent(in text: String, selection: NSRange, by delta: Int) -> TextEdit? {
        let selection = clamp(selection, to: text as NSString)
        let replacements = lines(in: text, covering: selection).compactMap { line -> TextEdit.Replacement? in
            if delta > 0 {
                guard line.kind != .plain else { return nil }
                return .init(NSRange(location: line.range.location, length: 0), String(repeating: "\t", count: delta))
            }
            let count = min(line.level, -delta)
            return count > 0 ? .init(NSRange(location: line.range.location, length: count), "") : nil
        }
        return replacements.isEmpty ? nil : edit(replacements, moving: selection)
    }

    /// Backspace with the cursor right after a marker removes the marker.
    public static func backspace(in text: String, selection: NSRange) -> TextEdit? {
        guard selection.length == 0 else { return nil }
        let selection = clamp(selection, to: text as NSString)
        let line = line(in: text, at: selection.location)
        guard line.kind != .plain, selection.location > line.markerStart, selection.location <= line.contentStart else { return nil }
        return edit([.init(NSRange(location: line.markerStart, length: 2), "")], moving: selection)
    }

    /// Called instead of inserting a space at `location`: `-`, `*` start bullets; `[]`, `[ ]` a todo; `[x]` a done item.
    public static func autoformat(in text: String, insertingSpaceAt location: Int) -> TextEdit? {
        let string = text as NSString
        let location = clamp(NSRange(location: location, length: 0), to: string).location
        let line = line(in: text, at: location)
        guard (1...3).contains(location - line.contentStart) else { return nil }
        let typed = string.substring(with: NSRange(location: line.contentStart, length: location - line.contentStart))
        let marker: String
        switch typed {
        case "-", "*":
            guard line.kind == .plain else { return nil }
            marker = "• "
        case "[]", "[ ]": marker = "☐ "
        case "[x]", "[X]": marker = "☑ "
        default: return nil
        }
        // `- [ ] ` typed in full: the bullet it began with becomes the checkbox.
        guard line.kind == .plain || line.kind == .bullet else { return nil }
        return TextEdit(
            [.init(NSRange(location: line.markerStart, length: location - line.markerStart), marker)],
            selection: NSRange(location: line.markerStart + 2, length: 0))
    }

    // MARK: Commands

    /// Make the selected lines a list of `kind` (.bullet or .todo), or plain if all of them already are.
    /// Ticked items count as a checklist and stay ticked. Empty lines among others stay empty.
    public static func toggleList(_ kind: LineKind, in text: String, selection: NSRange) -> TextEdit? {
        guard kind == .bullet || kind == .todo else { return nil }
        let selection = clamp(selection, to: text as NSString)
        var lines = lines(in: text, covering: selection)
        if lines.contains(where: { $0.range.length > 0 }) { lines.removeAll { $0.range.length == 0 } }

        func isDone(_ line: Line) -> Bool { line.kind == kind || (kind == .todo && line.kind == .done) }
        let marker = kind == .bullet ? "•" : "☐"
        let replacements: [TextEdit.Replacement] = if lines.allSatisfy(isDone) {
            lines.map { .init(NSRange(location: $0.markerStart, length: 2), "") }
        } else {
            lines.filter { !isDone($0) }.map {
                $0.kind == .plain
                    ? .init(NSRange(location: $0.markerStart, length: 0), marker + " ")
                    : .init(NSRange(location: $0.markerStart, length: 1), marker)
            }
        }
        return edit(replacements, moving: selection)
    }

    /// Tick or untick the line at `location`. `nil` if it is not a checklist item.
    public static func toggleCheckbox(in text: String, at location: Int, selection: NSRange) -> TextEdit? {
        let line = line(in: text, at: location)
        guard line.kind == .todo || line.kind == .done else { return nil }
        return TextEdit(
            [.init(NSRange(location: line.markerStart, length: 1), line.kind == .todo ? "☑" : "☐")],
            selection: selection)
    }

    /// The text with the `number`th checklist item, from 1, ticked or not. `nil` if there is no such item.
    public static func setItem(_ number: Int, done: Bool, in text: String) -> String? {
        let string = text as NSString
        let items = lines(in: text, covering: NSRange(location: 0, length: string.length)).filter { $0.kind == .todo || $0.kind == .done }
        guard items.indices.contains(number - 1) else { return nil }
        // Both marks are one unit, so everything after it stays where it is.
        return string.replacingCharacters(in: NSRange(location: items[number - 1].markerStart, length: 1), with: done ? "☑" : "☐")
    }

    // MARK: Summaries

    /// Ticked and total items, or `nil` without a checklist.
    public static func progress(in text: String) -> (done: Int, total: Int)? {
        var done = 0
        var total = 0
        for line in lines(in: text, covering: NSRange(location: 0, length: (text as NSString).length)) {
            if line.kind == .done { done += 1 }
            if line.kind == .done || line.kind == .todo { total += 1 }
        }
        return total > 0 ? (done, total) : nil
    }

    /// First line with words in it, without marker, at most 80 characters. Empty if there is none.
    public static func title(of text: String) -> String {
        let string = text as NSString
        let blank = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{FFFC}"))
        var start: Int? = 0
        while let location = start {
            let line = line(startingAt: location, in: string)
            let content = NSRange(location: line.contentStart, length: NSMaxRange(line.range) - line.contentStart)
            let words = string.substring(with: content).trimmingCharacters(in: blank)
            if !words.isEmpty { return String(words.prefix(80)) }
            start = nextLineStart(after: line, in: string)
        }
        return ""
    }

    // MARK: Helpers

    private static func clamp(_ range: NSRange, to text: NSString) -> NSRange {
        let start = min(max(range.location, 0), text.length)
        return NSRange(location: start, length: min(max(range.length, 0), text.length - start))
    }

    private static func isLineBreak(_ unit: UInt16) -> Bool { unit == Unit.newline || unit == Unit.carriageReturn }

    private static func lineStart(in text: NSString, at location: Int) -> Int {
        var i = min(max(location, 0), text.length)
        // Between the halves of a CRLF is still the line before it.
        if i > 0, i < text.length, text.character(at: i) == Unit.newline, text.character(at: i - 1) == Unit.carriageReturn { i -= 1 }
        while i > 0, !isLineBreak(text.character(at: i - 1)) { i -= 1 }
        return i
    }

    private static func line(startingAt start: Int, in text: NSString) -> Line {
        var end = start
        while end < text.length, !isLineBreak(text.character(at: end)) { end += 1 }
        return parseLine(from: start, to: end) { text.character(at: $0) }
    }

    /// `nil` after the last line.
    private static func nextLineStart(after line: Line, in text: NSString) -> Int? {
        let end = NSMaxRange(line.range)
        guard end < text.length else { return nil }
        let isPair = text.character(at: end) == Unit.carriageReturn && end + 1 < text.length
            && text.character(at: end + 1) == Unit.newline
        return end + (isPair ? 2 : 1)
    }

    /// The same characters stay selected. Text inserted right at the cursor ends up before it.
    private static func edit(_ replacements: [TextEdit.Replacement], moving selection: NSRange) -> TextEdit {
        func moved(_ position: Int) -> Int {
            var shift = 0
            for replacement in replacements {
                let new = replacement.string.utf16.count
                if NSMaxRange(replacement.range) <= position {
                    shift += new - replacement.range.length
                } else if replacement.range.location < position {
                    return replacement.range.location + shift + min(position - replacement.range.location, new)
                }
            }
            return position + shift
        }
        let start = moved(selection.location)
        return TextEdit(replacements, selection: NSRange(location: start, length: moved(NSMaxRange(selection)) - start))
    }
}

private extension Line {
    var contentStart: Int { range.location + prefixLength }
    /// After the tabs. On a plain line this is where a marker would go.
    var markerStart: Int { range.location + level }
}
