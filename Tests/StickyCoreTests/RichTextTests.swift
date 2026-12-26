import Foundation
import Testing
@testable import StickyCore

struct RichTextTests {
    @Test func appendedTextKeepsItsStyles() {
        let text = Markdown.read("**a**\n- [ ] b").appending(Markdown.read("*c* d"))
        #expect(Markdown.write(text) == "**a**\n- [ ] b\n*c* d")
        #expect(Markdown.write(Markdown.read("a\n").appending(Markdown.read("**b**"))) == "a\n**b**")
        #expect(RichText().appending(RichText("x")) == RichText("x"))
    }

    /// Offsets are UTF-16: 🧺 counts as two, and an image is one character.
    @Test func appendedImagesAndLinksStayOnTheirCharacters() {
        let image = RichText("\u{FFFC}", spans: [.init(range: NSRange(location: 0, length: 1), image: "a.png")])
        let link = RichText("Hợp đồng", spans: [.init(range: NSRange(location: 0, length: 8), link: "https://example.com")])
        let text = RichText("Đi chợ 🧺").appending(image).appending(link)
        #expect(text.string == "Đi chợ 🧺\n\u{FFFC}\nHợp đồng")
        #expect(text.spans == [
            .init(range: NSRange(location: 10, length: 1), image: "a.png"),
            .init(range: NSRange(location: 12, length: 8), link: "https://example.com"),
        ])
    }

    /// One line end is enough, and lines that somebody left empty stay.
    @Test func appendingAddsALineEndOnlyWhereNoneIs() {
        #expect(RichText("một\n").appending(RichText("hai")).string == "một\nhai")
        #expect(RichText("một\n\n").appending(RichText("hai")).string == "một\n\nhai")
        #expect(RichText("một").appending(RichText()).string == "một\n")
    }
}
