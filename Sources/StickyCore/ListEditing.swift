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
    public static func line(in text: String, at location: Int) -> Line { fatalError("stub") }
    public static func lines(in text: String, covering range: NSRange) -> [Line] { fatalError("stub") }
    /// Return: continue a list (a done item is followed by an open one), or end it on an empty item (first outdent).
    public static func newline(in text: String, selection: NSRange) -> TextEdit? { fatalError("stub") }
    /// Tab (+1) and Shift-Tab (-1). `nil` on plain lines for Tab.
    public static func indent(in text: String, selection: NSRange, by delta: Int) -> TextEdit? { fatalError("stub") }
    /// Backspace with the cursor right after a marker removes the marker.
    public static func backspace(in text: String, selection: NSRange) -> TextEdit? { fatalError("stub") }
    /// Make the selected lines a list of `kind` (.bullet or .todo), or plain if all of them already are.
    public static func toggleList(_ kind: LineKind, in text: String, selection: NSRange) -> TextEdit? { fatalError("stub") }
    /// Tick or untick the line at `location`. `nil` if it is not a checklist item.
    public static func toggleCheckbox(in text: String, at location: Int, selection: NSRange) -> TextEdit? { fatalError("stub") }
    /// Called instead of inserting a space at `location`: `-`, `*` start bullets; `[]`, `[ ]` a todo; `[x]` a done item.
    public static func autoformat(in text: String, insertingSpaceAt location: Int) -> TextEdit? { fatalError("stub") }
    /// Ticked and total items, or `nil` without a checklist.
    public static func progress(in text: String) -> (done: Int, total: Int)? { fatalError("stub") }
    /// First line with words in it, without marker, at most 80 characters. Empty if there is none.
    public static func title(of text: String) -> String { fatalError("stub") }
}
