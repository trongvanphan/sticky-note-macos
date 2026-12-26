import Foundation
import StickyCore
import Testing

@Suite struct TableEditingTests {
    private let table = "| Món | Giá |\n| --- | --- |\n| Bún chả | 45k |"

    /// `^` is the cursor, before and after; `[…]` in the result is a selection.
    private func press(_ marked: String, _ key: (String, NSRange) -> TextEdit?) -> String? {
        let place = (marked as NSString).range(of: "^").location
        let text = marked.replacingOccurrences(of: "^", with: "")
        guard let edit = key(text, NSRange(location: place, length: 0)) else { return nil }
        let result = NSMutableString(string: text)
        for part in edit.replacements.reversed() { result.replaceCharacters(in: part.range, with: part.string) }
        if edit.selection.length > 0 {
            result.insert("]", at: NSMaxRange(edit.selection))
            result.insert("[", at: edit.selection.location)
        } else { result.insert("^", at: edit.selection.location) }
        return result as String
    }
    private func tab(_ text: String) -> String? { press(text) { TableEditing.move(in: $0, selection: $1, by: 1) } }
    private func back(_ text: String) -> String? { press(text) { TableEditing.move(in: $0, selection: $1, by: -1) } }
    private func enter(_ text: String) -> String? { press(text) { TableEditing.newline(in: $0, selection: $1) } }

    @Test func rowsNeedALineOfDashes() {
        #expect(TableEditing.tables(in: table).map(\.count) == [3])
        #expect(TableEditing.tables(in: "a | b\n" + table + "\n\n" + table).map(\.count) == [3, 3])
        #expect(TableEditing.tables(in: "| một | hai |\n| ba | bốn |").isEmpty)
        #expect(TableEditing.tables(in: "|\n||\n| - | nửa").isEmpty)
        #expect(TableEditing.tables(in: "").isEmpty)
    }

    @Test func tabGoesFromCellToCellAndMakesARow() {
        #expect(tab("| M^ón | Giá |\n| --- | --- |\n| Bún | 45k |") == "| Món | [Giá] |\n| --- | --- |\n| Bún | 45k |")
        #expect(tab("| Món | G^iá |\n| --- | --- |\n| Bún | 45k |") == "| Món | Giá |\n| --- | --- |\n| [Bún] | 45k |")
        #expect(tab("| Món | Giá |\n| --- | --- |\n| Bún | 45k |^") == "| Món | Giá |\n| --- | --- |\n| Bún | 45k |\n| ^ |  |")
        #expect(tab("| a | b |\n| -^-- | --- |\n| c | d |") == "| a | b |\n| --- | --- |\n| [c] | d |")
        #expect(tab("không ^có bảng") == nil)
    }

    @Test func shiftTabGoesBackAndStopsAtTheFirstCell() {
        #expect(back("| Món | Giá |\n| --- | --- |\n| Bú^n | 45k |") == "| Món | [Giá] |\n| --- | --- |\n| Bún | 45k |")
        #expect(back("| M^ón | Giá |\n| --- | --- |") == "| M^ón | Giá |\n| --- | --- |")
        #expect(back("| a | b |\n| -^-- | --- |") == "| a | [b] |\n| --- | --- |")
    }

    @Test func returnMakesARowAndEndsTheTableInAnEmptyOne() {
        #expect(enter("| a^ | b |\n| --- | --- |\n| c | d |") == "| a | b |\n| --- | --- |\n| ^ |  |\n| c | d |")
        #expect(enter("| a | b |\n| --- | --- |\n| c | d^ |") == "| a | b |\n| --- | --- |\n| c | d |\n| ^ |  |")
        #expect(enter("| a | b |\n| --- | --- |\n| ^ |  |") == "| a | b |\n| --- | --- |\n^")
        #expect(enter("^| a | b |\n| --- | --- |") == nil, "room above the table")
    }

    @Test func aTableIsMadeFromRowsOfAnyLength() {
        #expect(TableEditing.table([["Món", "Giá"], ["Bún | chả"], ["Phở\n bò", "50k"]])
            == "| Món | Giá |\n| --- | --- |\n| Bún ¦ chả |  |\n| Phở bò | 50k |")
        #expect(TableEditing.table([]) == "")
    }

    /// Versions before 1.3 know nothing of tables, and must bring them back as they were.
    @Test func theFileHasTheSameLines() {
        #expect(Markdown.write(RichText(table)) == table)
        #expect(Markdown.read(table).string == table)
    }
}
