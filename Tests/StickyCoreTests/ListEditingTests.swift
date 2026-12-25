import Foundation
import Testing
@testable import StickyCore

// In these tests `|` is the caret and `‹ ›` the selection, before and after the edit.

private func parse(_ marked: String) -> (text: String, selection: NSRange) {
    var units: [UInt16] = []
    var start: Int?
    var end: Int?
    for unit in marked.utf16 {
        switch unit {
        case 0x7C: start = units.count; end = units.count
        case 0x2039: start = units.count
        case 0x203A: end = units.count
        default: units.append(unit)
        }
    }
    return (String(decoding: units, as: UTF16.self), NSRange(location: start!, length: end! - start!))
}

private func show(_ text: String, _ selection: NSRange) -> String {
    var units = Array(text.utf16)
    guard NSMaxRange(selection) <= units.count else { return "selection \(selection) is outside \(text.debugDescription)" }
    if selection.length == 0 {
        units.insert(0x7C, at: selection.location)
    } else {
        units.insert(0x203A, at: NSMaxRange(selection))
        units.insert(0x2039, at: selection.location)
    }
    return String(decoding: units, as: UTF16.self)
}

private func apply(_ edit: TextEdit, to text: String) -> String {
    let result = NSMutableString(string: text)
    for replacement in edit.replacements.reversed() {
        result.replaceCharacters(in: replacement.range, with: replacement.string)
    }
    return result as String
}

/// The text after the edit with its selection marked, or `nil` if the text view should act.
private func after(_ marked: String, _ edit: (String, NSRange) -> TextEdit?) -> String? {
    let (text, selection) = parse(marked)
    return edit(text, selection).map { show(apply($0, to: text), $0.selection) }
}

private func newline(_ marked: String) -> String? { after(marked) { ListEditing.newline(in: $0, selection: $1) } }
private func tab(_ marked: String) -> String? { after(marked) { ListEditing.indent(in: $0, selection: $1, by: 1) } }
private func shiftTab(_ marked: String) -> String? { after(marked) { ListEditing.indent(in: $0, selection: $1, by: -1) } }
private func backspace(_ marked: String) -> String? { after(marked) { ListEditing.backspace(in: $0, selection: $1) } }
private func space(_ marked: String) -> String? { after(marked) { ListEditing.autoformat(in: $0, insertingSpaceAt: $1.location) } }
private func toggle(_ kind: LineKind, _ marked: String) -> String? { after(marked) { ListEditing.toggleList(kind, in: $0, selection: $1) } }

// MARK: Lines

@Test func lineKinds() {
    let text = "một\n\t• hai 🎉\n☐ ba\n\t\t☑ \n\tnăm\n•sáu"
    #expect(ListEditing.lines(in: text, covering: NSRange(location: 0, length: text.utf16.count)) == [
        Line(range: NSRange(location: 0, length: 3), kind: .plain, level: 0, prefixLength: 0),
        Line(range: NSRange(location: 4, length: 9), kind: .bullet, level: 1, prefixLength: 3),
        Line(range: NSRange(location: 14, length: 4), kind: .todo, level: 0, prefixLength: 2),
        Line(range: NSRange(location: 19, length: 4), kind: .done, level: 2, prefixLength: 4),
        Line(range: NSRange(location: 24, length: 4), kind: .plain, level: 1, prefixLength: 1),
        Line(range: NSRange(location: 29, length: 4), kind: .plain, level: 0, prefixLength: 0),
    ])
}

@Test func lineAtItsEdges() {
    #expect(ListEditing.line(in: "", at: 0).range == NSRange(location: 0, length: 0))
    #expect(ListEditing.line(in: "a\nb", at: 1).range == NSRange(location: 0, length: 1))
    #expect(ListEditing.line(in: "a\nb", at: 2).range == NSRange(location: 2, length: 1))
    #expect(ListEditing.line(in: "a\n", at: 2).range == NSRange(location: 2, length: 0))
    #expect(ListEditing.line(in: "a\r\nb", at: 2).range == NSRange(location: 0, length: 1))
    #expect(ListEditing.line(in: "a\r\nb", at: 3).range == NSRange(location: 3, length: 1))
    #expect(ListEditing.line(in: "a", at: 99).range == NSRange(location: 0, length: 1))
}

@Test func linesOfASelection() {
    func ranges(_ marked: String) -> [NSRange] {
        let (text, selection) = parse(marked)
        return ListEditing.lines(in: text, covering: selection).map(\.range)
    }
    #expect(ranges("a|b\ncd") == [NSRange(location: 0, length: 2)])
    #expect(ranges("a‹b\nc›d\ne") == [NSRange(location: 0, length: 2), NSRange(location: 3, length: 2)])
    // A selection that ends with the line break has nothing of the next line.
    #expect(ranges("‹ab\n›cd") == [NSRange(location: 0, length: 2)])
    #expect(ranges("ab\n|") == [NSRange(location: 3, length: 0)])
}

// MARK: Return

@Test func newlineContinuesAList() {
    #expect(newline("• một|") == "• một\n• |")
    #expect(newline("\t☐ một|\nhai") == "\t☐ một\n\t☐ |\nhai")
    #expect(newline("☑ xong 🎉|") == "☑ xong 🎉\n☐ |")
    #expect(newline("☐ một| hai") == "☐ một\n☐ | hai")
    #expect(newline("☐ m‹ột› hai") == "☐ m\n☐ | hai")
}

@Test func newlineEndsAListOnAnEmptyItem() {
    #expect(newline("• a\n\t\t• |") == "• a\n\t• |")
    #expect(newline("• a\n• |\nb") == "• a\n|\nb")
    #expect(newline("☐ |") == "|")
}

@Test func newlineOnPlainLinesIsLeftToTheTextView() {
    #expect(newline("một|") == nil)
    #expect(newline("\tmột|") == nil)
    #expect(newline("|") == nil)
    #expect(newline("|• một") == nil)
}

@Test func newlineNextToAMarkerKeepsItWhole() {
    #expect(newline("• |một") == "• \n• |một")
    #expect(newline("•| một") == "• \n• |một")
    // The ticked text keeps its tick.
    #expect(newline("\t☑ |một") == "\t☐ \n\t☑ |một")
    // The item where the selection ends keeps its own marker.
    #expect(newline("• m‹ột\n›☑ hai") == "• m\n☑ |hai")
    #expect(newline("• m‹ột\n☑ ›hai") == "• m\n☑ |hai")
    #expect(newline("• m‹ột\n☑ h›ai") == "• m\n• |ai")
}

@Test func newlineIsASmallReplacement() {
    let edit = ListEditing.newline(in: "• một hai", selection: NSRange(location: 5, length: 0))
    #expect(edit == TextEdit([.init(NSRange(location: 5, length: 0), "\n• ")], selection: NSRange(location: 8, length: 0)))
}

// MARK: Tab

@Test func indentAndOutdent() {
    #expect(tab("• một|") == "\t• một|")
    #expect(tab("|• một") == "\t|• một")
    #expect(tab("• m‹ột\n☐ h›ai\n• ba") == "\t• m‹ột\n\t☐ h›ai\n• ba")
    #expect(tab("• m‹ột\nchữ\n☐ h›ai") == "\t• m‹ột\nchữ\n\t☐ h›ai")
    #expect(shiftTab("\t\t• một|") == "\t• một|")
    #expect(shiftTab("|\t• một") == "|• một")
    #expect(shiftTab("\t• m‹ột\n• hai\n\t\t☑ b›a") == "• m‹ột\n• hai\n\t☑ b›a")
    #expect(shiftTab("\tchữ|") == "chữ|")
}

@Test func indentLeavesPlainTextToTheTextView() {
    #expect(tab("một|") == nil)
    #expect(tab("‹một\nhai›") == nil)
    #expect(shiftTab("một|") == nil)
    #expect(shiftTab("• một|") == nil)
}

// MARK: Backspace

@Test func backspaceRemovesAMarker() {
    #expect(backspace("• |một") == "|một")
    #expect(backspace("a\n\t☑ |một") == "a\n\t|một")
    #expect(backspace("☐ |") == "|")
    #expect(backspace("☐| a") == "|a")
    #expect(backspace("• m|ột") == nil)
    #expect(backspace("|• một") == nil)
    #expect(backspace("\t|• một") == nil)
    #expect(backspace("• ‹một›") == nil)
    #expect(backspace("|một") == nil)
}

// MARK: Turning lines into lists

@Test func toggleListOnAndOff() {
    #expect(toggle(.bullet, "mộ|t") == "• mộ|t")
    #expect(toggle(.bullet, "• mộ|t") == "mộ|t")
    #expect(toggle(.todo, "|") == "☐ |")
    #expect(toggle(.todo, "a\n☐ |") == "a\n|")
    #expect(toggle(.bullet, "‹một\nhai 🎉\n\tba›\nbốn") == "• ‹một\n• hai 🎉\n\t• ba›\nbốn")
    #expect(toggle(.bullet, "• ‹một\n• hai›") == "‹một\nhai›")
}

@Test func toggleListReplacesTheOtherMarker() {
    #expect(toggle(.todo, "\t• mộ|t") == "\t☐ mộ|t")
    #expect(toggle(.bullet, "☑ mộ|t") == "• mộ|t")
    #expect(toggle(.todo, "‹• một\nhai\n☑ ba›") == "‹☐ một\n☐ hai\n☑ ba›")
    let edit = ListEditing.toggleList(.todo, in: "• một", selection: NSRange(location: 3, length: 0))
    #expect(edit?.replacements == [.init(NSRange(location: 0, length: 1), "☐")])
}

@Test func toggleListTreatsATickedItemAsAChecklistItem() {
    #expect(toggle(.todo, "‹☐ một\n☑ hai›") == "‹một\nhai›")
}

@Test func toggleListKeepsEveryCharacter() {
    #expect(toggle(.bullet, "‹  - một \n1. *hai*›") == "• ‹  - một \n• 1. *hai*›")
    // Empty lines between paragraphs stay empty.
    #expect(toggle(.bullet, "‹một\n\nhai\n›ba") == "• ‹một\n\n• hai\n›ba")
    #expect(toggle(.bullet, "‹• một\n\n• hai›") == "‹một\n\nhai›")
}

@Test func toggleListOnlyMakesBulletsAndChecklists() {
    #expect(toggle(.plain, "• a|") == nil)
    #expect(toggle(.done, "a|") == nil)
}

// MARK: Checkboxes

@Test func toggleCheckbox() {
    let text = "☐ một\n\t☑ hai\n• ba"
    let caret = NSRange(location: 3, length: 1)
    #expect(ListEditing.toggleCheckbox(in: text, at: 0, selection: caret)
        == TextEdit([.init(NSRange(location: 0, length: 1), "☑")], selection: caret))
    #expect(ListEditing.toggleCheckbox(in: text, at: 7, selection: caret)
        == TextEdit([.init(NSRange(location: 7, length: 1), "☐")], selection: caret))
    #expect(ListEditing.toggleCheckbox(in: text, at: 14, selection: caret) == nil)
}

// MARK: Typing a marker

@Test func autoformatStartsLists() {
    #expect(space("-|") == "• |")
    #expect(space("*|") == "• |")
    #expect(space("a\n\t-|một\nb") == "a\n\t• |một\nb")
    #expect(space("[]|") == "☐ |")
    #expect(space("[ ]|một") == "☐ |một")
    #expect(space("[x]|") == "☑ |")
    #expect(space("[X]|") == "☑ |")
    #expect(space("\t• []|một") == "\t☐ |một")
}

@Test func autoformatLeavesOtherTextAlone() {
    for marked in ["|", "a|", "a -|", " -|", "--|", "[|", "[ |]", "• -|", "☐ []|", "-a|", "🎉-|", "-\n|"] {
        #expect(space(marked) == nil, "\(marked.debugDescription)")
    }
}

// MARK: Progress and title

@Test func progressCountsAChecklist() {
    let progress = ListEditing.progress(in: "Mua\n☐ sữa\n\t☑ trứng\n☑ gạo\n• ☐ chữ")
    #expect(progress?.done == 2)
    #expect(progress?.total == 3)
    #expect(ListEditing.progress(in: "• a\nb ☐ c") == nil)
    #expect(ListEditing.progress(in: "") == nil)
}

@Test func titleIsTheFirstLineWithWords() {
    #expect(ListEditing.title(of: "Đi chợ\nsữa") == "Đi chợ")
    #expect(ListEditing.title(of: "\n  \n\u{FFFC}\n• \n\t☑ Đi chợ 🎉 \nsữa") == "Đi chợ 🎉")
    #expect(ListEditing.title(of: "\u{FFFC} Ảnh") == "Ảnh")
    #expect(ListEditing.title(of: "\r\nHai") == "Hai")
    #expect(ListEditing.title(of: "• \n\n") == "")
    #expect(ListEditing.title(of: "") == "")
    #expect(ListEditing.title(of: String(repeating: "👨‍👩‍👧", count: 100)) == String(repeating: "👨‍👩‍👧", count: 80))
}

// MARK: Size

@Test func listEditingOfALongNoteIsFast() {
    let text = String(repeating: "• Việc cần làm 🎉 hôm nay\n", count: 5_000)
    let all = NSRange(location: 0, length: text.utf16.count)
    let clock = ContinuousClock()
    let time = clock.measure {
        #expect(ListEditing.toggleList(.todo, in: text, selection: all)?.replacements.count == 5_000)
        #expect(ListEditing.indent(in: text, selection: all, by: 1)?.replacements.count == 5_000)
        for i in 0..<5_000 { _ = ListEditing.line(in: text, at: i * 26) }
    }
    #expect(time < .seconds(5), "took \(time)") // Debug build; quadratic work would take minutes.
}
