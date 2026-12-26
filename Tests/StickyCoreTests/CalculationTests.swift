import Foundation
import StickyCore
import Testing

/// F-43.
@Suite struct CalculationTests {
    /// What is on the line after Return, up to the line break; `nil` for an ordinary Return. The cursor is at the end.
    private func vietnam(_ text: String) -> String? { result(text, grouping: ".", decimal: ",") }
    private func america(_ text: String) -> String? { result(text, grouping: ",", decimal: ".") }
    private func result(_ text: String, grouping: String, decimal: String) -> String? {
        let end = (text as NSString).length
        guard let edit = Calculation.result(in: text, selection: NSRange(location: end, length: 0), grouping: grouping, decimal: decimal)
        else { return nil }
        let result = NSMutableString(string: text)
        for part in edit.replacements.reversed() { result.replaceCharacters(in: part.range, with: part.string) }
        #expect(edit.selection == NSRange(location: result.length, length: 0))
        return result as String
    }

    @Test(arguments: [
        ("35.000 x 3 =", "35.000 x 3 = 105.000"),
        ("Cà phê: 35.000 x 3 =", "Cà phê: 35.000 x 3 = 105.000"),
        ("Cà phê 🥚 35.000 X 3=", "Cà phê 🥚 35.000 X 3= 105.000"),
        ("một\n\t☐ gạo:2 × 15 = ", "một\n\t☐ gạo:2 × 15 = 30"),
        ("- [ ] 3 + 4 =", "- [ ] 3 + 4 = 7"),
        ("2 + 3 = 5 x 4 =", "2 + 3 = 5 x 4 = 20"),
        ("1/5 =", "1/5 = 0,2"),
    ]) func aLineThatEndsInAnEqualsSignGetsItsResult(text: String, expected: String) {
        #expect(vietnam(text) == expected)
    }

    @Test(arguments: [
        ("2 + 3 x 4 =", "14"), ("(2 + 3) x 4 =", "20"), ("20 : 4 : 5 =", "1"), ("20 ÷ 4 * 5 =", "25"), ("12:4 =", "3"),
        ("10 − 3 - 2 =", "5"), ("-3 + 5 =", "2"), ("3 x -4 =", "-12"), ("-(2 + 3) * 2 =", "-10"), ("5 - 5 =", "0"),
        ("200 + 10% =", "220"), ("200 - 10% =", "180"), ("200 x 10% =", "20"), ("200 + 10% x 5 =", "200,5"),
        ("(200 + 50) - 10 % =", "225"), ("100 + 10% + 10% =", "121"), ("10% x 5 =", "0,5"),
    ]) func operatorsHaveTheirUsualOrder(text: String, expected: String) {
        #expect(vietnam(text) == text + " " + expected)
    }

    @Test(arguments: ["", "=", "a ==", "x =", "tổng =", "35.000 =", "-3 =", "10% =", "(3) =", "3 + =", "+ 3 =", "x 3 =", "3 + 4", "3 + 4 ==",
                      "3 4 =", "3 + 4) =", "35.000đ x 3 =", "a3+4 =", "3 (4) =", "5 / 0 =", "7 : (2 - 2) =", "1.2.2024 + 1 =", "12.34.567 + 1 =",
                      "5 % 3 ="])
    func whatIsNoCalculationIsAnOrdinaryReturn(text: String) {
        #expect(vietnam(text) == nil)
    }

    /// A wrong number is worse than none: what stands before must not belong to the calculation.
    @Test(arguments: ["35 000 x 3 =", "a + 3 x 4 =", "(2 + 3 x 4 =", "5 táo + 3 x 2 =", "giá x 3 + 4 =", "1 / 0 + 2 x 3 ="])
    func aPartOfACalculationIsNotCalculated(text: String) {
        #expect(vietnam(text) == nil)
    }

    @Test func aDashOrColonBehindWordsIsNoOperator() {
        #expect(vietnam("Cà phê - 35.000 x 3 =") == "Cà phê - 35.000 x 3 = 105.000")
        #expect(vietnam("Bàn 5: 3 x 4 =") == "Bàn 5: 3 x 4 = 12")
        #expect(vietnam("12: 4 =") == nil)
    }

    @Test(arguments: [
        ("35.000 x 3 =", "105.000", "105.000"), ("35,000 x 3 =", "105,000", "105,000"),
        // Without the three zeros it is the region that decides.
        ("35.500 x 2 =", "71.000", "71"),
        ("1.234.567 + 1 =", "1.234.568", "1.234.568"), ("1,234,567 + 1 =", "1,234,568", "1,234,568"),
        ("1.234,5 x 2 =", "2.469", "2.469"), ("1,234.5 + 1 =", "1,235.5", "1,235.5"),
        ("1.234.567 + 35.000 =", "1.269.567", "1.269.567"), ("1,234,567 + 0.125 =", "1,234,567.125", "1,234,567.125"),
        // The other number shows which one is the decimal separator.
        ("3,5 x 35.000 =", "122.500", "122.500"), ("3.5 x 35,000 =", "122,500", "122,500"),
        // Both ways of writing on one line: the region decides about the thousands.
        ("1.5 x 35.000 =", "52.500", "52.500"), ("1.5 x 35.001 =", "52.501,5", "52.5015"),
        ("0.125 x 2 =", "0.25", "0.25"), ("1234.567 x 2 =", "2469.134", "2469.134"),
        ("7 / 2 =", "3,5", "3.5"), ("2.5 x 3 =", "7.5", "7.5"), ("2,5 x 3 =", "7,5", "7,5"),
        // Grouped only when a number of the calculation is.
        ("1000 x 1000 =", "1000000", "1000000"), ("500 x 35.000 =", "17.500.000", "17.500.000"), ("5.000 - 10.000 =", "-5.000", "-5.000"),
    ]) func theSeparatorsOfTheLineAreUsed(text: String, inVietnam: String, inAmerica: String) {
        #expect(vietnam(text) == text + " " + inVietnam)
        #expect(america(text) == text + " " + inAmerica)
    }

    @Test(arguments: [
        ("0.1 + 0.2 =", "0.3"), ("10 / 3 =", "3.3333333333"), ("2 / 3 =", "0.6666666667"), ("10 / 4 =", "2.5"), ("1 / 3 x 3 =", "1"),
        ("1/3 + 1/3 + 1/3 - 1 =", "0"), ("1 / 30000000000 =", "0.00000000003333333333"),
        ("0.123456789012 x 2 =", "0.246913578024"), ("1.10 + 1.10 =", "2.2"),
    ]) func decimalsAreExact(text: String, expected: String) {
        #expect(america(text) == text + " " + expected)
    }

    @Test func tooLargeOrTooLongGivesNothing() {
        #expect(america(String(repeating: "9", count: 60) + " + 1 =") == nil)
        #expect(america(Array(repeating: "9999999999", count: 14).joined(separator: "*") + " =") == nil)
        let sum = Array(repeating: "1", count: 99).joined(separator: "+")
        #expect(america(sum + " =") == sum + " = 99")
        #expect(america("a" + sum + " + 1 =") == nil)
        #expect(america(String(repeating: "(", count: 198) + "1=") == nil)
        #expect(america("cũ\n" + sum + " =") == "cũ\n" + sum + " = 99", "only the line counts")
        #expect(america(String(repeating: "a ", count: 100) + "1 + 1 =") == nil)
    }

    @Test func theCursorHasToBeAtTheEndOfTheLine() {
        func edit(_ text: String, _ location: Int, _ length: Int = 0) -> TextEdit? {
            Calculation.result(in: text, selection: NSRange(location: location, length: length), grouping: ".", decimal: ",")
        }
        #expect(edit("3 + 4 =\nxong", 7) == TextEdit([.init(NSRange(location: 7, length: 0), " 7")], selection: NSRange(location: 9, length: 0)))
        #expect(edit("3 + 4 = ", 7) == nil)
        #expect(edit("3 + 4 =", 3) == nil)
        #expect(edit("3 + 4 =", 6, 1) == nil)
        #expect(edit("3 + 4 =\nxong", 12) == nil)
    }
}
