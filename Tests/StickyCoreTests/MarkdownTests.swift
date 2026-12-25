import Foundation
import Testing
@testable import StickyCore

// MARK: Helpers

private typealias Span = RichText.Span

private func span(_ location: Int, _ length: Int, _ style: InlineStyle = [], link: String? = nil, image: String? = nil) -> Span {
    Span(range: NSRange(location: location, length: length), style: style, link: link, image: image)
}

/// `String ==` treats composed and decomposed Vietnamese as equal; the notes must keep the exact code units.
private func same(_ a: String, _ b: String) -> Bool { Array(a.utf16) == Array(b.utf16) }
private func same(_ a: RichText, _ b: RichText) -> Bool { same(a.string, b.string) && a.spans == b.spans }

/// Expects `text` to be written as `markdown`, and `markdown` to read back as `text`.
private func expectBothWays(_ text: RichText, _ markdown: String, sourceLocation: SourceLocation = #_sourceLocation) {
    let written = Markdown.write(text)
    #expect(same(written, markdown), "wrote \(written.debugDescription)", sourceLocation: sourceLocation)
    let read = Markdown.read(markdown)
    #expect(same(read, text), "read \(read)", sourceLocation: sourceLocation)
}

private func expectRead(_ markdown: String, _ text: RichText, sourceLocation: SourceLocation = #_sourceLocation) {
    let read = Markdown.read(markdown)
    #expect(same(read, text), "read \(read)", sourceLocation: sourceLocation)
}

// MARK: The table of the format document

@Test func markdownPlainText() {
    expectBothWays(RichText(""), "")
    expectBothWays(RichText("Mua sữa\n\n  hai dòng\n"), "Mua sữa\n\n  hai dòng\n")
    expectBothWays(RichText("\tindented, no list"), "\tindented, no list")
    expectBothWays(RichText("# 1. > `code` snake_case_name a_b_"), "# 1. > `code` snake_case_name a_b_")
}

@Test func markdownListLines() {
    expectBothWays(RichText("• a\n\t• b\n\t\t☐ c\n☑ d"), "- a\n  - b\n    - [ ] c\n- [x] d")
    expectBothWays(RichText("• \n☐ \n☑ "), "- \n- [ ] \n- [x] ")
    // Without the space it is not a list, in the editor as in the file.
    expectBothWays(RichText("•a\n☐"), "•a\n☐")
}

@Test func markdownStyles() {
    expectBothWays(RichText("a b c", spans: [span(2, 1, .bold)]), "a **b** c")
    expectBothWays(RichText("a b c", spans: [span(2, 1, .italic)]), "a *b* c")
    expectBothWays(RichText("a b c", spans: [span(2, 1, .strikethrough)]), "a ~~b~~ c")
    expectBothWays(RichText("a b c", spans: [span(2, 1, .highlight)]), "a ==b== c")
    expectBothWays(RichText("a b c", spans: [span(2, 1, .underline)]), "a <u>b</u> c")
    expectBothWays(RichText("ab", spans: [span(0, 2, [.bold, .italic])]), "***ab***")
    expectBothWays(
        RichText("x", spans: [span(0, 1, [.bold, .italic, .strikethrough, .highlight, .underline])]),
        "***~~==<u>x</u>==~~***")
}

@Test func markdownStylesThatOverlapOrTouch() {
    expectBothWays(
        RichText("abcdef", spans: [span(0, 2, .bold), span(2, 2, [.bold, .italic]), span(4, 2, .italic)]),
        "**ab*cd**ef*")
    expectBothWays(RichText("ab", spans: [span(0, 1, .italic), span(1, 1, .bold)]), "*a***b**")
    expectBothWays(RichText("ab", spans: [span(0, 1, .bold), span(1, 1, .italic)]), "**a***b*")
}

@Test func markdownVietnameseAndEmoji() {
    // Decomposed on purpose: e + circumflex + dot below.
    expectBothWays(RichText("Vie\u{302}\u{323}t Nam", spans: [span(0, 6, .bold)]), "**Vie\u{302}\u{323}t** Nam")
    expectBothWays(RichText("👨‍👩‍👧 đi chợ", spans: [span(9, 2, .highlight)]), "👨‍👩‍👧 ==đi== chợ")
    // A mark that combines with an asterisk must not hide it.
    expectBothWays(RichText("*\u{301}a"), "\\*\u{301}a")
}

@Test func markdownLinks() {
    expectBothWays(RichText("see here", spans: [span(4, 4, link: "https://a.vn/?q=1")]), "see [here](https://a.vn/?q=1)")
    expectBothWays(
        RichText("wiki", spans: [span(0, 4, link: "https://vi.wikipedia.org/wiki/A_(b)")]),
        "[wiki](https://vi.wikipedia.org/wiki/A_(b))")
    expectBothWays(RichText("x", spans: [span(0, 1, link: "file:///a b.txt")]), "[x](<file:///a b.txt>)")
    expectBothWays(RichText("x", spans: [span(0, 1, link: "a)b")]), "[x](<a)b>)")
    expectBothWays(RichText("x", spans: [span(0, 1, link: "a\\<b>")]), "[x](<a\\\\\\<b\\>>)")
    expectBothWays(RichText("[x]", spans: [span(0, 3, link: "u")]), "[\\[x\\]](u)")
    expectBothWays(RichText("ab", spans: [span(0, 1, link: "u"), span(1, 1, link: "v")]), "[a](u)[b](v)")
}

@Test func markdownStylesAroundAndInsideLinks() {
    expectBothWays(RichText("ab", spans: [span(0, 2, .bold, link: "u")]), "**[ab](u)**")
    expectBothWays(RichText("ab", spans: [span(0, 1, .bold, link: "u"), span(1, 1, link: "u")]), "[**a**b](u)")
    expectBothWays(RichText("ab", spans: [span(0, 1, link: "u"), span(1, 1, .bold, link: "u")]), "[a**b**](u)")
}

@Test func markdownImages() {
    expectBothWays(RichText("a \u{FFFC} b", spans: [span(2, 1, image: "1f.png")]), "a ![](../attachments/1f.png) b")
    expectBothWays(
        RichText("\u{FFFC}", spans: [span(0, 1, .bold, link: "u", image: "a b.png")]),
        "**[![](<../attachments/a b.png>)](u)**")
    expectBothWays(RichText("\u{FFFC}"), "\u{FFFC}")
}

// MARK: Escaping

@Test func markdownLiteralMarkers() {
    expectBothWays(RichText("\\ * [ ]"), "\\\\ \\* \\[ \\]")
    expectBothWays(RichText("a==b ~~c~~ ==="), "a\\==b \\~~c\\~~ \\=\\==")
    expectBothWays(RichText("a = b ~ c < d > e ! (f)"), "a = b ~ c < d > e ! (f)")
    expectBothWays(RichText("<u>a</u> <ul>"), "\\<u>a\\</u> <ul>")
    expectBothWays(RichText("![a](b)"), "\\!\\[a\\](b)")
    // Plain text that would grow a marker together with the marker beside it.
    expectBothWays(RichText("=a=", spans: [span(0, 3, .highlight)]), "==\\=a\\===")
    expectBothWays(RichText("wow!x", spans: [span(4, 1, link: "u")]), "wow\\![x](u)")
}

@Test func markdownLiteralListMarkers() {
    expectBothWays(RichText("- a\n+ b\n* c\n  - d\n\t- e"), "\\- a\n\\+ b\n\\* c\n  \\- d\n\t\\- e")
    expectBothWays(RichText("-a -\n-\n---"), "-a -\n-\n---")
    expectBothWays(RichText("• - a\n• [ ] b"), "- \\- a\n- \\[ \\] b")
    expectBothWays(RichText("• x", spans: [span(2, 1, link: "u")]), "- [x](u)")
}

// MARK: What the file cannot say

@Test func markdownTrimsStylesToVisibleCharacters() {
    #expect(Markdown.write(RichText("a b c", spans: [span(1, 3, .bold)])) == "a **b** c")
    #expect(Markdown.write(RichText("a   c", spans: [span(1, 3, .bold)])) == "a   c")
    #expect(Markdown.write(RichText("a \n b", spans: [span(0, 5, .bold)])) == "**a** \n **b**")
    #expect(Markdown.write(RichText("• a", spans: [span(0, 3, .bold)])) == "- **a**")
    #expect(Markdown.write(RichText("☐ a", spans: [span(0, 3, link: "u")])) == "- [ ] [a](u)")
}

@Test func markdownWriterSurvivesOddSpans() {
    // A range that cuts an emoji in two must not destroy it.
    #expect(Markdown.write(RichText("🎉🎉", spans: [span(1, 2, .bold)])) == "🎉**🎉**")
    #expect(Markdown.write(RichText("ab", spans: [span(1, 9, .bold), span(NSNotFound, 1, .bold)])) == "a**b**")
    #expect(Markdown.write(RichText("ab", spans: [span(0, 2, image: "x.png")])) == "ab")
    #expect(Markdown.write(RichText("ab", spans: [span(0, 2, link: "")])) == "ab")
    #expect(Markdown.write(RichText("\u{FFFC}", spans: [span(0, 1, image: "../x.png")])) == "\u{FFFC}")
    #expect(Markdown.write(RichText("a", spans: [span(0, 1, link: "x\ny")])) == "[a](x%0Ay)")
}

@Test func markdownLineEndings() {
    expectRead("**a**\r\n- b\r\n\r\nc\rd", RichText("a\n• b\n\nc\nd", spans: [span(0, 1, .bold)]))
    #expect(same(Markdown.write(RichText("a\r\nb\rc", spans: [span(3, 1, .bold)])), "a\n**b**\nc"))
}

// MARK: Text from other editors

@Test func markdownForeignLists() {
    expectRead("* a\n+ b\n\t* c\n\t\t- [X] d", RichText("• a\n• b\n\t• c\n\t\t☑ d"))
    expectRead("- [ ]\n- [x]\n   - odd\n-\ttab", RichText("☐ \n☑ \n\t• odd\n• tab"))
    expectRead("- [ ]a\n- [y] b", RichText("• [ ]a\n• [y] b"))
}

@Test func markdownForeignTextWithoutMarkup() {
    for text in [
        "2 * 3 = 6", "a == b", "a ~~ b", "a ** b ** c", "**a", "a**", "==a", "a==b", "~~a", "<u>a", "a</u>",
        "a* b *c", "** a **", "****", "====", "~~~~", "~~~ a ~~~", "=====\n", "[a]", "[a] (b)", "[a](b", "[a](b c)",
        "[a](b \"title\")", "[](u)", "[a]()", "![a](https://a.vn/*b*.png)", "![](../attachments/../notes/x.md)",
        "C:\\dir", "a\\", "**~~**~~", "[**](u)a", "]", "[", "![", "](", "](u)",
    ] {
        expectRead(text, RichText(text))
        let again = Markdown.read(Markdown.write(RichText(text)))
        #expect(same(again, RichText(text)), "\(text.debugDescription) came back as \(again)")
    }
}

@Test func markdownForeignMarkup() {
    expectRead("2 * 3 and *b*", RichText("2 * 3 and b", spans: [span(10, 1, .italic)]))
    expectRead("a* b *c*", RichText("a* b c", spans: [span(5, 1, .italic)]))
    expectRead("**a**b**", RichText("ab**", spans: [span(0, 1, .bold)]))
    expectRead("*a\nb*", RichText("*a\nb*"))
    expectRead("\\_a\\_ \\# \\d", RichText("_a_ # \\d"))
    expectRead("[a [b] c](u)", RichText("a [b] c", spans: [span(0, 7, link: "u")]))
    expectRead("[a [b](u) c](v)", RichText("[a b c](v)", spans: [span(3, 1, link: "u")]))
    // The description of an image has no place in a note, so it follows the image as text.
    expectRead("![cat](../attachments/1.png)", RichText("\u{FFFC}cat", spans: [span(0, 1, image: "1.png")]))
}

// MARK: Generated input

private struct Random: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

private let pieces = [
    "\\", "*", "_", "~", "=", "<", ">", "[", "]", "!", "(", ")", "**", "~~", "==", "<u>", "</u>", "![", "](", "](u)",
    "[a](b)", "![](../attachments/z.png)", "- ", "+ ", "* ", "-", "[ ] ", "[x] ", "• ", "☐ ", "1. ", "# ", "`",
    " ", "  ", "\t", "\u{A0}", "\u{2028}", "a", "bc", "Việt", "Vie\u{302}\u{323}t", "\u{301}", "đường", "🎉", "👨‍👩‍👧", "🇻🇳", "\u{FFFC}",
]
private let lineStarts = ["", "", "", "• ", "\t• ", "\t\t• ", "☐ ", "\t☐ ", "☑ ", "\t\t\t☑ ", "\t", "- ", "  - ", "* ", "\t+ ", "- [ ] ", "  "]
private let addresses = [
    "https://a.vn", "https://a.vn/x_(y)", "a b", "a)", "(", "<x>", "a\\b", "\\", "../attachments/q.png", "mailto:á@b.vn", "a*b*==c==", "x](y",
]

private struct Attributes: Equatable {
    var style: InlineStyle = []
    var link: String?
    var image: String?
}

/// One value per UTF-16 unit; the plainest way to say what is styled how.
private func attributes(of text: RichText) -> [Attributes] {
    var result = Array(repeating: Attributes(), count: text.string.utf16.count)
    for span in text.spans {
        for i in span.range.location..<NSMaxRange(span.range) {
            result[i] = Attributes(style: span.style, link: span.link, image: span.image)
        }
    }
    return result
}

private func richText(_ units: [UInt16], _ attributes: [Attributes]) -> RichText {
    var spans: [Span] = []
    for (i, value) in attributes.enumerated() where value != Attributes() {
        if i > 0, attributes[i - 1] == value {
            spans[spans.count - 1].range.length += 1
        } else {
            spans.append(span(i, 1, value.style, link: value.link, image: value.image))
        }
    }
    return RichText(String(decoding: units, as: UTF16.self), spans: spans)
}

private func randomText(_ random: inout Random) -> RichText {
    var string = ""
    for line in 0..<Int.random(in: 1...4, using: &random) {
        if line > 0 { string += "\n" }
        string += lineStarts.randomElement(using: &random)!
        for _ in 0..<Int.random(in: 0...8, using: &random) { string += pieces.randomElement(using: &random)! }
    }
    let units = Array(string.utf16)
    var values = Array(repeating: Attributes(), count: units.count)
    guard !units.isEmpty else { return RichText(string) }

    func randomRange(_ random: inout Random) -> Range<Int> {
        var low = Int.random(in: 0..<units.count, using: &random)
        var high = min(units.count, low + Int.random(in: 1...10, using: &random))
        if UTF16.isTrailSurrogate(units[low]) { low -= 1 }
        if high < units.count, UTF16.isTrailSurrogate(units[high]) { high += 1 }
        return low..<high
    }
    for _ in 0..<Int.random(in: 0...6, using: &random) {
        let style = InlineStyle(rawValue: 1 << Int.random(in: 0...4, using: &random))
        for i in randomRange(&random) { values[i].style.formUnion(style) }
    }
    for _ in 0..<Int.random(in: 0...2, using: &random) {
        let link = addresses.randomElement(using: &random)!
        for i in randomRange(&random) { values[i].link = link }
    }
    for i in units.indices where units[i] == 0xFFFC && Bool.random(using: &random) {
        values[i].image = ["1.png", "a (b).png", "ảnh.jpg"].randomElement(using: &random)!
    }
    return richText(units, values)
}

/// What a file can say: nothing is styled but the visible part of each line, and a list marker is never styled.
/// Written from the format document, not from the writer.
private func canonical(_ text: RichText) -> RichText {
    let units = Array(text.string.utf16)
    var values = attributes(of: text)
    var start = 0
    for line in text.string.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false) {
        let lineText = String(line)
        let end = start + lineText.utf16.count
        let marker = (lineText as NSString).range(of: "^\t*[•☐☑] ", options: .regularExpression).length
        for i in start..<(start + marker) { values[i] = Attributes() }
        for bit in 0..<5 {
            let style = InlineStyle(rawValue: 1 << bit)
            // Peel invisible characters off both ends of every styled stretch until none is left.
            for order in [Array(start..<end), Array((start..<end).reversed())] {
                var previousIsStyled = false
                for i in order where values[i].style.contains(style) || previousIsStyled {
                    let blank = Unicode.Scalar(units[i])?.properties.isWhitespace ?? false
                    if values[i].style.contains(style), !previousIsStyled, blank { values[i].style.remove(style) }
                    previousIsStyled = values[i].style.contains(style)
                }
            }
        }
        if end < units.count { values[end] = Attributes() }
        start = end + 1
    }
    return richText(units, values)
}

@Test func canonicalFormOfTheTestItself() {
    let text = RichText("• a b \n c", spans: [span(0, 9, .bold)])
    #expect(canonical(text) == RichText("• a b \n c", spans: [span(2, 3, .bold), span(8, 1, .bold)]))
}

@Test func markdownRoundTripOfGeneratedNotes() {
    for seed in 0..<4_000 {
        var random = Random(state: UInt64(seed))
        let text = randomText(&random)
        let markdown = Markdown.write(text)
        let read = Markdown.read(markdown)
        guard same(read, canonical(text)) else {
            Issue.record("seed \(seed)\n text \(text)\n file \(markdown.debugDescription)\n read \(read)\n want \(canonical(text))")
            return
        }
        guard same(Markdown.write(read), markdown) else {
            Issue.record("seed \(seed): \(markdown.debugDescription) written again as \(Markdown.write(read).debugDescription)")
            return
        }
        guard same(Markdown.read(markdown.replacingOccurrences(of: "\n", with: "\r\n", options: .literal)), read) else {
            Issue.record("seed \(seed): differs with CRLF")
            return
        }
    }
}

/// By code unit, because a mark after the word may combine with its last letter.
private func occurrences(of word: String, in text: String) -> Int {
    let word = Array(word.utf16)
    let units = Array(text.utf16)
    return units.indices.count { units[$0...].starts(with: word) }
}

/// Any file at all: after one save, further saves change nothing, and no word is lost.
@Test func markdownForeignFilesAreStable() {
    for seed in 0..<4_000 {
        var random = Random(state: UInt64(seed) &+ 1_000_000)
        let file = randomText(&random).string
        let first = Markdown.read(file)
        let second = Markdown.read(Markdown.write(first))
        guard same(first.string, second.string), same(second, canonical(first)) else {
            Issue.record("seed \(seed)\n file \(file.debugDescription)\n first \(first)\n second \(second)")
            return
        }
        for word in ["Việt", "bc", "đường", "🎉"] {
            let kept = first.string + "\n" + first.spans.compactMap(\.link).joined(separator: "\n")
            // An address may be repeated by the spans of one link, so there can be more, never fewer.
            guard occurrences(of: word, in: kept) >= occurrences(of: word, in: file) else {
                Issue.record("seed \(seed): lost \(word) of \(file.debugDescription)")
                return
            }
        }
    }
}

@Test func markdownLongNoteIsFast() {
    let line = "\t☐ Việc cần làm **không** đậm, có [ngoặc] và 🎉\n"
    let text = RichText(String(repeating: line, count: 5_000), spans: (0..<5_000).map { span($0 * line.utf16.count + 3, 4, .bold) })
    let clock = ContinuousClock()
    var read = RichText()
    let time = clock.measure { read = Markdown.read(Markdown.write(text)) }
    #expect(read.spans.count == 5_000)
    #expect(time < .seconds(5), "took \(time)") // Debug build; quadratic work would take minutes.
}

@Test func markdownLongLineIsFast() {
    let clock = ContinuousClock()
    for piece in ["](", "[a](b", "[a](<b", "(((", "[", "**b** ", "a==b", "![", "<u>"] {
        let text = String(repeating: piece, count: 10_000)
        let time = clock.measure { _ = Markdown.write(Markdown.read(text)) }
        #expect(time < .seconds(3), "\(piece) took \(time)")
    }
}
