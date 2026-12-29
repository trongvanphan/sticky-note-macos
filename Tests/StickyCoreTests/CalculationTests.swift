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

    /// What stands before a dash, a colon or a space may be an amount, a formula or a unit.
    @Test(arguments: [
        "35.000đ - 5.000 x 2 =", "500k - 120 x 2 =", "$100 - 20 - 30 =", "$ 100 - 20 =", "100 USD - 20 x 2 =", "20k : 4 x 2 =", "20k: 4 x 2 =",
        "35.000đ: 5 x 2 =", "Tổng 35.000: 5 x 2 =", "Tổng 20k: 4 x 2 =", "12: 4 x 2 =", "10 – 3 x 2 =", "10 — 3 x 2 =", "2 ^ 3 + 1 =", "x² - 3 x 4 =",
        "1 1/2 + 1 =", "2 ½ - 3 x 4 =", "100 USD 20 x 2 =", "a - 3 x 4 =", "a − 3 x 4 =", "f(y) - 3 x 4 =", "√ 9 + 1 =", "sin 3 + 4 =", "~ 3 + 4 =",
        "- 3 + 4 =", "* 3 + 4 =", "Cà phê ➕ 3 x 4 =", "Cà phê, 3 x 4 =", "a x b 3 + 4 =", "Cà phê -35.000 x 3 =", "Bàn 5 : 3 x 4 =", "Bàn 5:3 x 4 =",
        "Bàn 5 - 35.000 x 2 =", "Bàn 2 x 5: 3 x 4 =", "1. 35.000 x 3 =", "căn 9 + 1 =", "trừ 3 + 4 =", "ba nghìn - 3 x 4 =", "0x10 + 1 =",
    ]) func whatStandsBeforeIsInDoubt(text: String) {
        #expect(vietnam(text) == nil)
        #expect(america(text) == nil)
    }

    @Test(arguments: [
        ("Cà phê – 35.000 x 3 =", "105.000"), ("Cà phê : 35.000 x 3 =", "105.000"), ("1. Cà phê: 35.000 x 3 =", "105.000"),
        ("Ngày 1/5: 35.000 x 3 =", "105.000"), ("Cà phê (đá): 35.000 x 3 =", "105.000"), ("Nhiệt độ: -3 + 5 =", "2"),
        ("Kết quả: 12 : 4 =", "3"), ("Còn 100 - 20 - 30 =", "50"), ("T-shirt 2 x 150.000 =", "300.000"), ("🥚 2 x 15 =", "30"),
    ]) func wordsAndLabelsMayStandBefore(text: String, expected: String) {
        #expect(vietnam(text) == text + " " + expected)
    }

    @Test(arguments: [
        "17:30 - 8:15 =", "8:30 + 1 =", "9:30 + 2 =", "Họp: 17:30 - 8:15 =", "1 + 8:30 =", "12:40 =", "1:2:3 =", "31/12 - 25/12 =", "1/5 + 2/5 =", "12/31 - 12/25 =",
        "25/12 + 7 =", "(31/12 - 25/12) x 2 =", "1/5/2024 =", "25-12-2024 =", "2024-12-25 =", "05/12 =", "090-1234567 =",
    ]) func timesAndDatesAreNotDivided(text: String) {
        #expect(vietnam(text) == nil)
        #expect(america(text) == nil)
    }

    @Test(arguments: ["10% + 5% =", "50% - 20% =", "10% + 200 =", "200 x (10% + 5%) ="]) func aSumThatBeginsWithAPercentageIsInDoubt(text: String) {
        #expect(vietnam(text) == nil)
    }

    @Test func aPercentageMayStandInBrackets() {
        #expect(vietnam("200 + (10%) =") == "200 + (10%) = 220")
        #expect(vietnam("200 x (1 + 10%) =") == "200 x (1 + 10%) = 220")
    }

    @Test(arguments: ["1.250 + 0.750 =", "1.500 + 2.25 =", "1.000 + 0.250 =", "1.5 x 35.001 =", "1,250 + 0,750 =", "1,000 + 0,250 =", "1.5 x 35.000 x 1.250 =",
                      "1234.567 + 1.250 =", "1234.567 + 35.000 =", "1,234.5 x 35.000 =", "1.000 + 1.5555 ="])
    func oneSignWithTwoMeaningsGivesNothing(text: String) {
        #expect(vietnam(text) == nil)
        #expect(america(text) == nil)
    }

    @Test func theRegionAndTheLineMustNotDisagree() {
        #expect(vietnam("35,000 x 1.250 =") == nil)
        #expect(america("35,000 x 1.250 =") == "35,000 x 1.250 = 43,750")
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
        ("46.000 + 15.000,5 =", "61.000,5", "61.000,5"), ("1.234.567 + 35.000 =", "1.269.567", "1.269.567"), ("1,234,567 + 0.125 =", "1,234,567.125", "1,234,567.125"),
        // The other number shows which one is the decimal separator.
        ("3,5 x 35.000 =", "122.500", "122.500"), ("3.5 x 35,000 =", "122,500", "122,500"),
        // Both ways of writing on one line: three zeros are thousands all the same.
        ("1.5 x 35.000 =", "52.500", "52.500"), ("1.5 x 1.000.000 =", "1.500.000", "1.500.000"),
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
        ("1 / 3 + 1 / 3 + 1 / 3 - 1 =", "0"), ("1 / 30000000000 =", "0.00000000003333333333"),
        ("0.123456789012 x 2 =", "0.246913578024"), ("1.10 + 1.10 =", "2.2"),
        // `Decimal` alone gets only twenty digits of this right.
        ("7037320 x 3602460.93 / (6417440.03 / (6648269 x 4787120)) =", "125726740858671964225.0238726423"),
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

    // MARK: Total of the lines above (F-54)

    @Test(arguments: [
        ("Rau 15.000\nCà 5.000\nTổng =", "20.000"),
        ("Đi chợ 28/12\n\t☐ rau: 15.000đ\n☑ thịt - 120.000đ\nTổng cộng: =", "135.000đ"),
        ("1. Cà phê 35k\n2. Bánh mì 20k\ntong =", "55k"),
        ("Lunch $12.50\nTaxi: $8\nTotal =", "$20.50"),
        ("Thu: 500.000\nGiảm giá: -20.000\nTổng =", "480.000"),
        ("Hoàn: -$5\nTổng =", "-$5"),
        ("Cà phê: 35.000 x 3 = 105.000\nBánh 20.000\ncộng =", "125.000"),
        ("2 cà phê 70.000\nBàn 5: 35.000\n🥚 30.000\nTổng =", "135.000"),
        ("| Món | Tiền |\n| --- | --- |\n| Rau | 15.000 |\n| Cà 2 | 5.000 |\n\nTổng =", "20.000"),
        // An empty line and the total before end what is added.
        ("Thuê 900.000\n\nRau 15.000\nCà 5.000\nTổng =", "20.000"),
        ("Rau 15.000\nTổng = 15.000\nCà 5.000\nMắm 7.000\nTổng =", "12.000"),
        ("Ăn sáng 8:30\n7h30 cà phê\nXôi 20.000\nTổng =", "20.000"),
        ("Rau 1,5 tr\nThịt 2 tr\nTổng =", "3,5 tr"),
        // A day or a month in a heading is no amount.
        ("Chi tiêu tháng 12\nTiền nhà 5.000.000\nĐiện 512.000\nTổng =", "5.512.000"),
        ("Thứ 2\nRau 15.000\nThịt 120.000\nTổng =", "135.000"),
        ("December 2026\nRent $900\nPower $120\nTotal =", "$1020"),
        ("Week 3\nCoffee 12.50\nLunch 15.25\nTotal =", "27.75"),
        ("| Món | Tháng 12 |\n| --- | --- |\n| Điện | 500.000 |\nTổng =", "500.000"),
        ("Week 3\nCoffee 12\nLunch 15\nTotal =", "27"), ("December 2026\nRent 900\nPower 120\nTotal =", "1020"),
        ("Thứ 2\nRau 15000\nThịt 120000\nTổng =", "135000"), ("Tháng 12\nĐiện 500\nNước 100\nTổng =", "600"),
        // The total before ends the list, also when it got no result.
        ("Rau 15.000\nTổng =\nCà 5.000\nTổng =", "5.000"),
        ("| 1 | Rau | 15.000 |\n| 2 | Cà | 5.000 |\nTổng =", "20.000"),
        ("Bàn 500000\nGhế 200000\nTổng =", "700000"), ("Thuốc 50.000\nChi phí khác 20.000\nTổng =", "70.000"),
        ("Thuê xe 200.000\nChim cút 30.000\nTổng =", "230.000"), ("Income $500\nTotal =", "$500"),
        (String(repeating: "chữ ", count: 80) + "\nRau 15.000\nTổng =", "15.000"),
        ("Rau 15000\nThịt 120.000\nTổng =", "135.000"), ("Lunch 12.50\nTaxi 8\nTotal =", "20.50"), ("Rent 900\nPower 120\nTotal =", "1020"),
        // Other numbers in a line are no amounts: how many, how much of it, when.
        ("2 coffee 12\n3 tea 9\nTotal =", "21"), ("Nước 1,5 lít 10.000\nBún 0,5kg 15.000\nTổng =", "25.000"),
        ("8:30 phở 50.000\n28/12/2026 rau 15.000\nTổng =", "65.000"), ("5 đĩa bánh cuốn 100.000\nCá thu 120.000\nTổng =", "220.000"),
        ("Thịt 2kg 300k\nCoca 2 lon 20k\nTổng =", "320k"), ("Vé máy bay 2 người 3tr\nGas 2 bình 1tr\nTổng =", "4tr"),
        ("Coffee 2 cups $12\nHotel 2 nights $300\nTotal =", "$312"), ("Tháng 1: 500k\nTháng 2: 600k\nTổng =", "1100k"), ("Day 1: $50\nDay 2: $60\nTotal =", "$110"),
        ("Pin 200.000\nVàng mã 50.000\nTổng =", "250.000"), ("Lunch order 25\nTaxi 8\nTotal =", "33"),
        ("Thịt 0,5 ký 80.000\nGạo 2,5 cân 50.000\nVải 2,5 mét 200.000\nTổng =", "330.000"), ("TV 4K 5.000.000\nLoa 1.000.000\nTổng =", "6.000.000"),
        ("Day 1: 50\nDay 2: 60\nTotal =", "110"),
        // Quantity and price stand in the row, and its last column is what they make.
        ("| Món | SL | Đơn giá | Thành tiền |\n| --- | --- | --- | --- |\n| Phở | 3 | 15.000 | 45.000 |\n| Trà | 2 | 5.000 | 10.000 |\nTổng =", "55.000"),
        ("| Món | SL | Đơn giá | Thành tiền (đ) |\n| --- | --- | --- | --- |\n| Phở | 3 | 15.000 | 45.000 |\nTổng =", "45.000"),
        ("| Món | SL | Đơn giá | Số tiền |\n| --- | --- | --- | --- |\n| Phở | 3 | 15.000 | 45.000 |\nTổng =", "45.000"),
        ("| Item | Qty | Price | Amount ($) |\n| --- | --- | --- | --- |\n| Tea | 3 | 2.50 | 7.50 |\nTotal =", "7.50"),
        ("| Item | Qty | Price | Subtotal |\n| --- | --- | --- | --- |\n| Tea | 3 | 2.50 | 7.50 |\nTotal =", "7.50"),
        ("| Ngày | Khoản | Số tiền |\n| --- | --- | --- |\n| 28.12.2026 | Rau | 15.000 |\n| 28/12 | Cá | 20.000 |\nTổng =", "35.000"),
        // A row between the others names a group, or nothing.
        ("| Món | SL | Đơn giá | Thành tiền |\n| --- | --- | --- | --- |\n| Phở | 3 | 15.000 | 45.000 |\n| Đồ uống | | | |\n| Trà | 2 | 5.000 | 10.000 |\nTổng =", "55.000"),
        ("Doanh thu 10.000.000\nTổng =", "10.000.000"),
        ("Lương 15.000.000\nThưởng 2.000.000\nTổng =", "17.000.000"), ("Lương 15.000.000\nTiền nhà: -5.000.000\nTổng =", "10.000.000"),
        ("Rau = 15.000\nTổng =", "15.000"), ("Áo 250.000\nGiảm giá: -50.000\nTổng =", "200.000"),
    ]) func aTotalAddsTheAmountsAbove(text: String, expected: String) {
        #expect(vietnam(text) == text + " " + expected)
    }

    @Test(arguments: [
        "Tổng =", "Đi chợ\nTổng =", "Rau 15.000\nCà 5k\nTổng =", "Rau 15.000đ\nCà 5.000\nTổng =", "Rau 35 000\nTổng =", "Rau 35.000 x 3\nTổng =",
        "Rau 35.000 x 3 =\nTổng =", "35.000 cà phê\nCà 5.000\nTổng =", "Rau ~20.000\nTổng =", "Cà phê -35.000\nTổng =", "Thuế 10%\nTổng =",
        "Gọi 0901234567\nTổng =", "Rau 1tr5\nTổng =", "trừ 20.000\nTổng =", "Rau 1.250\nCà 0.750\nTổng =", "Rau 15.000 |\nTổng =",
        "| Rau 2 | |\nTổng =", "Rau 15.000\nTổng chi phí =", "20 : 4\nTổng =", "1/2 + 3\nTổng =",
        // A number behind words that is hardly an amount, among amounts.
        "Bàn 5\nPhở 45.000\nTổng =", "Phòng 302\nRau 15.000\nTổng =", "Mua iPhone 15\nỐp 200.000\nTổng =", "Gọi 113\nRau 15.000\nTổng =",
        "March 3\nCoffee 12\nLunch 15\nTotal =", "Ăn ngày 30\nXe 20\nTổng =", "Mạng mỗi tháng 12\nĐiện 500\nTổng =", "Phòng 500\nĂn 1.200\nTổng =", "Thang 12\nRau 15.000\nTổng =",
        "Rau 15.000\nTổng rau = 20.000\nTổng =", "| Rau | 20.000 |\n| Tổng | 20.000 |\nTổng =", "Cộng tác viên 500.000\nRau 15.000\nTổng =",
        "Áo 250.000\nGiảm giá 50.000\nTổng =", "Áo 250.000\nGiảm giá - 50.000\nTổng =", "Shirt $25\nDiscount $5\nTotal =",
        "Thu 500.000\nChi 200.000\nTổng =", "Rau 15.000\nCòn lại 85.000\nTổng =", "Tiền nhà 3 tr 5\nĐiện 500.000\nTổng =", "Nhà 3 tr 5\nXe 2 tr 5\nTổng =",
        "1 USD = 25.400\nKhách sạn 1.200.000\nTổng =",
        "Rau 35.000 x 3 =\nCà 5.000\nTổng =", "Rau =\nCà 5.000\nTổng =",
        // After a total that somebody wrote may come what belongs to it: tax, shipping.
        "Rau 15.000\nCà 5.000\nTổng: 20.000\nMắm 7.000\nTổng =", "Lunch $12\nDrinks $8\nSubtotal $20\nTax $2\nTotal =", "Lunch $12\nSubtotal = $12\nTax $2\nTotal =",
        "Rau 20.000\nCộng: 20.000\nPhí ship 5.000\nTổng cộng =", "Rau 20.000\nTạm tính 20.000\nPhí ship 5.000\nTổng =", "Lunch $12\nGrand total $12\nTip $2\nTotal =",
        "| 1 | Rau | 15.000 |\n| 2 | Cà | 5.000 |\n| | Tổng | 20.000 |\nTổng =", "| 1 | Áo | 250.000 |\n| 2 | Giảm giá | 50.000 |\nTổng =",
        "Bàn 5\nPhở 45000\nTrà đá 5000\nTổng =", "Phòng 302\nTiền phòng 500000\nTổng =", "Table 5\nCoffee 12.50\nLunch 15.25\nTotal =",
        "Mua iPhone 15\nỐp 200000\nTổng =", "Hotline 19001234\nRau 15.000\nTổng =", "Hotline: 19001234\nRau 15.000\nTổng =", "Tết 2026\nVé 900\nTổng =",
        "Áo 250.000\nƯu đãi 50.000\nTổng =", "Đã trả 100.000\nÁo 250.000\nTổng =", "Shirt $25\nPaid $5\nTotal =", "Income $500\nRent $200\nTotal =",
        "Thu nhập 500.000\nChi phí 200.000\nTổng =",
        // Two amounts in a line: adding only the last one would look right.
        "Rau 100.000, cà 20.000\nTổng =", "Rau 100.000; cà 20.000\nTổng =", "Rau 100.000 - cà 20.000\nTổng =", "Rau 100.000 và cà 20.000\nTổng =",
        "Rau 100.000 cà 20.000\nTổng =", "Rau 100k, cà 20k\nTổng =", "Rau 100000 cà 20000\nTổng =", "Coffee $5, tea $3\nTotal =", "Coffee 12.50, tea 3.20\nTotal =",
        "Coffee 5, tea 3\nTotal =", "Coffee 5 tea 3\nTotal =", "Cà phê 35.000: 2\nTổng =", "Rau 2 tr cà 1 tr\nTổng =",
        // How many, or the price of one.
        "| Món | Giá | SL |\n| --- | --- | --- |\n| Phở | 15.000 | 3 |\n| Trà | 5.000 | 2 |\nTổng =", "| Phở | 15.000 | 3 |\nTổng =",
        "| Món | SL | Đơn giá |\n| --- | --- | --- |\n| Phở | 3 | 15.000 |\nTổng =", "| Item | Price | Qty |\n| --- | --- | --- |\n| Tea | 3 | 2 |\nTotal =",
        "Lương 15.000.000\nTiền nhà 5.000.000\nTổng =", "Thu nhập 5000000\nTiền nhà 900000\nTổng =", "Salary 5000\nRent 900\nTotal =",
        "Tiền lương 15.000.000\nTiền nhà 5.000.000\nTổng =",
        "Doanh thu 10.000.000\nChi phí 3.000.000\nTổng =", "Khoản thu 500.000\nKhoản chi 200.000\nTổng =", "Tiền vào 500.000\nTiền ra 200.000\nTổng =",
        "Monthly income 5000\nRent 900\nTotal =", "Net income $5000\nRent $900\nTotal =",
        "| Món | SL (kg) | Đơn giá |\n| --- | --- | --- |\n| Phở | 3 | 15.000 |\nTổng =", "| Món | Số lượng (kg) | Đơn giá |\n| --- | --- | --- |\n| Phở | 3 | 15.000 |\nTổng =",
        "| Món | Lượng | Giá |\n| --- | --- | --- |\n| Phở | 3 | 15.000 |\nTổng =", "| Món | Số cái | Giá |\n| --- | --- | --- |\n| Phở | 3 | 15.000 |\nTổng =",
        "| Item | Hours | Rate |\n| --- | --- | --- |\n| Work | 3 | $15 |\nTotal =", "| Item | Units | Unit price |\n| --- | --- | --- |\n| Tea | 3 | $15 |\nTotal =",
        "| Item | Price | Units |\n| --- | --- | --- |\n| Tea | 3 | 2 |\nTotal =", "| Món | SL | Đơn giá |\n| Rau | 3 | 15.000 |\nTổng =",
        "28.12\nRau 15.000\n29.12\nCà 20.000\nTổng =", "Ngày 28.12\nRau 15.000\nNgày 29.12\nCà 20.000\nTổng =",
        "Trứng 24k, sữa 30k\nBánh 15k\nTổng =", "Rau 34k, cà 20k\nTổng =", "Rau 4k, cà 20k\nTổng =",
        "| Món | Số phần | Giá |\n| --- | --- | --- |\n| Phở | 3 | 45.000 |\nTổng =",
        "28.12\nRau 15.000\nTổng =", "Ngày 28.12\nRau 15.000\nTổng =",
        "Rau 15.000\nTrừ tiền cọc 5.000\nTổng =", "Budget 500\nFood 50\nTotal =", "Ngân sách 500.000\nRau 50.000\nTổng =", "Deduct 50\nHotel 100\nTotal =",
        "STK 19001234567\nRau 15.000\nTổng =", "An 84901234567\nRau 15.000\nTổng =", "Mã đơn 123456\nRau 15.000\nTổng =", "OTP 123456\nRau 15.000\nTổng =",
    ]) func aLineInDoubtLeavesTheTotalOut(text: String) {
        #expect(vietnam(text) == nil)
    }

    @Test func aSmallAmountBesideAGroupedOneCounts() {
        #expect(america("Rent 1,200\nPower 120\nInternet 60\nTotal =") == "Rent 1,200\nPower 120\nInternet 60\nTotal = 1,380")
    }

    @Test func centsBesideALargeAmountCount() {
        #expect(america("Laptop 12,500.00\nCable 15.00\nTotal =") == "Laptop 12,500.00\nCable 15.00\nTotal = 12,515")
        #expect(america("12.28\nLaptop 12,500\nTotal =") == nil)
    }

    @Test func dongHaveNoDecimals() {
        #expect(america("Rau 15.500đ\nCà 20.500đ\nTổng =") == nil)
        #expect(vietnam("Rau 15.500đ\nCà 20.500đ\nTổng =") == "Rau 15.500đ\nCà 20.500đ\nTổng = 36.000đ")
    }

    /// Return must not be felt, whatever is above it.
    @Test func aLongListIsAddedFastEnough() {
        let start = Date()
        #expect(vietnam(String(repeating: "Rau 15.000\n", count: 3000) + "Tổng =")?.hasSuffix("= 45.000.000") == true)
        #expect(vietnam(String(repeating: "1", count: 20_000) + "\nTổng =") == nil)
        #expect(Date().timeIntervalSince(start) < 2)
    }
}
