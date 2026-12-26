import AppKit
import StickyCore
import Testing
@testable import StickyApp

@MainActor @Suite struct NoteTextViewTests {
    let desk: TestDesk
    init() throws { desk = try TestDesk() }

    // MARK: Lists

    @Test func returnContinuesAChecklistAndUndoTakesOneStep() throws {
        let window = try desk.note()
        let text = window.textView
        text.type("[] trứng 🥚\nsữa")
        #expect(text.string == "☐ trứng 🥚\n☐ sữa")
        text.type("\n\n")
        #expect(text.string == "☐ trứng 🥚\n☐ sữa\n")
        text.undo()
        #expect(text.string == "☐ trứng 🥚\n☐ sữa\n☐ ")
    }

    @Test func undoAndRedoOfAListOverManyLines() throws {
        let window = try desk.note("một\nhai\nba")
        let text = window.textView
        text.selectAll(nil)
        window.toggleChecklist(nil)
        #expect(text.string == "☐ một\n☐ hai\n☐ ba")
        text.undo()
        #expect(text.string == "một\nhai\nba")
        text.undoManager?.redo()
        #expect(text.string == "☐ một\n☐ hai\n☐ ba")
        #expect(desk.store.body(of: window.id).string == "☐ một\n☐ hai\n☐ ba")
    }

    @Test func tabAndShiftTabChangeTheLevel() throws {
        let text = try desk.note("• a\n• b").textView
        text.type("\t")
        #expect(text.string == "• a\n\t• b")
        text.insertBacktab(nil)
        #expect(text.string == "• a\n• b")
        text.insertBacktab(nil)
        #expect(text.string == "• a\n• b")
    }

    @Test func nothingIsTransformedWhileAnInputMethodComposes() throws {
        let window = try desk.note()
        let text = window.textView
        let none = NSRange(location: NSNotFound, length: 0)
        text.setMarkedText("-", selectedRange: NSRange(location: 1, length: 0), replacementRange: none)
        #expect(text.hasMarkedText())
        text.insertText(" ", replacementRange: none)
        #expect(text.string == " ", "the input method replaced its own text")

        text.selectAll(nil)
        text.type("☐ ")
        text.setMarkedText("tie", selectedRange: NSRange(location: 3, length: 0), replacementRange: none)
        text.setMarkedText("tiế", selectedRange: NSRange(location: 3, length: 0), replacementRange: none)
        #expect(desk.store.body(of: window.id).string == "☐ tiế", "composed text is saved too")
        text.insertText("tiếng", replacementRange: none)
        #expect(!text.hasMarkedText())
        #expect(text.string == "☐ tiếng")
        #expect(text.attribute(.listMarker, on: "☐") as? Int == ListMarker.todo.rawValue)
        #expect(desk.store.body(of: window.id).string == "☐ tiếng")
    }

    @Test func aCommandDuringCompositionKeepsTheComposedWord() throws {
        let window = try desk.note()
        window.textView.setMarkedText("gạo", selectedRange: NSRange(location: 3, length: 0),
                                      replacementRange: NSRange(location: NSNotFound, length: 0))
        window.toggleChecklist(nil)
        #expect(window.textView.string == "☐ gạo")
    }

    // MARK: Checkboxes

    @Test func aClickOnTheCheckboxTicksIt() throws {
        let window = try desk.note("Mua đồ\n☐ gạo\n\t☐ vịt")
        window.noteView.layoutSubtreeIfNeeded()
        let text = window.textView
        // Second line, first column; then third line, second column.
        let line = text.look.lineHeight
        let inset = Metrics.textInset.width
        #expect(text.checkbox(at: NSPoint(x: inset + 6, y: 2 + line * 1.5)) == 7)
        #expect(text.checkbox(at: NSPoint(x: inset + 26, y: 2 + line * 2.5)) == 14)
        #expect(text.checkbox(at: NSPoint(x: inset + 60, y: 2 + line * 1.5)) == nil)
        #expect(text.checkbox(at: NSPoint(x: inset + 6, y: 2 + line * 0.5)) == nil)
        #expect(text.checkbox(at: NSPoint(x: inset + 6, y: 2 + line * 2.5)) == nil)

        let place = text.convert(NSPoint(x: inset + 6, y: 2 + line * 1.5), to: nil)
        let event = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: place, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        text.mouseDown(with: event)
        #expect(desk.store.body(of: window.id).string == "Mua đồ\n☑ gạo\n\t☐ vịt")
        #expect(window.noteView.header.text == "1/2")
    }

    // MARK: Look

    @Test func doneItemsAreDimmedAndStruckThroughAndHang() throws {
        let window = try desk.note("☑ xong\n\t• con")
        let text = window.textView
        let tone = Paper.yellow.tone(dark: text.look.isDark)
        #expect(text.attribute(.strikethroughStyle, on: "xong") as? Int == 1)
        #expect(text.attribute(.foregroundColor, on: "xong") as? NSColor == NSColor(tone.secondaryInk))
        #expect(text.attribute(.strikethroughStyle, on: "con") == nil)
        #expect((text.attribute(.paragraphStyle, on: "con") as? NSParagraphStyle)?.headIndent == 40)
        #expect(desk.store.body(of: window.id).spans.isEmpty, "the look is never stored")
    }

    @Test func textOfAnItemStartsWhereItsNextLinesHang() throws {
        for size in [11.0, 14, 28] {
            let window = try desk.note("☐ gạo")
            desk.store.update(window.id) { $0.fontSize = size }
            let layout = try #require(window.textView.layoutManager)
            let x = layout.location(forGlyphAt: layout.glyphIndexForCharacter(at: 2)).x
            #expect(abs(x - window.textView.look.listIndent) < 0.5, "size \(size): \(x)")
        }
    }

    @Test func everyLineIsEquallyHigh() throws {
        let text = try desk.note("a\nỄ ộ 🥚 你好\n☐ b\n• c").textView
        let layout = try #require(text.layoutManager)
        layout.ensureLayout(for: try #require(text.textContainer))
        var heights: Set<CGFloat> = []
        layout.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: layout.numberOfGlyphs)) { rect, _, _, _, _ in
            heights.insert(rect.height)
        }
        #expect(heights == [19])
    }

    @Test func typingStylesOnlyTheParagraphItIsIn() throws {
        let text = try desk.note("một\nhai\nba").textView
        let untouched = NSAttributedString.Key("untouched")
        // Behind the text view's back, or it would see these lines as changed.
        text.textStorage?.delegate = nil
        text.textStorage?.addAttribute(untouched, value: true, range: NSRange(location: 0, length: 7))
        text.textStorage?.delegate = text
        text.type("!")
        #expect(text.string == "một\nhai\nba!")
        #expect(text.attribute(untouched, on: "một") != nil)
        #expect(text.attribute(untouched, on: "hai") != nil)
    }

    @Test func aNewLookChangesNeitherTextNorUndo() throws {
        let window = try desk.note()
        let text = window.textView
        window.toggleItalic(nil)
        text.type("nghiêng")
        let body = desk.store.body(of: window.id)
        let modified = window.note?.modified
        // Rounded has no italic: the style must not be read back from the font.
        desk.preferences.textDesign = .rounded
        desk.store.update(window.id) { $0.paper = .sky; $0.fontSize = 20 }
        window.appearance = NSAppearance(named: .darkAqua)
        #expect(text.look.isDark)
        #expect(text.attribute(.foregroundColor, on: "nghiêng") as? NSColor == NSColor(Paper.sky.tone(dark: true).ink))
        #expect((text.attribute(.font, on: "nghiêng") as? NSFont)?.pointSize == 20)
        #expect(text.attribute(.obliqueness, on: "nghiêng") != nil)
        #expect(text.content == body)
        #expect(window.note?.modified == modified)
        text.undo()
        #expect(text.string.isEmpty)
        text.undoManager?.redo()
        #expect(text.content == body)
        #expect(text.attribute(.foregroundColor, on: "nghiêng") as? NSColor == NSColor(Paper.sky.tone(dark: true).ink))
    }

    @Test func webAddressesAreFoundWhileTyping() throws {
        let window = try desk.note()
        let text = window.textView
        text.type("xem https://example.com/a và readme.md")
        #expect(text.attribute(.link, on: "https") as? String == "https://example.com/a")
        #expect(text.attribute(.link, on: "và") == nil)
        #expect(text.attribute(.link, on: "readme") == nil)
        #expect(desk.store.body(of: window.id).spans.isEmpty)
    }

    // MARK: Styles

    @Test func boldSkipsMarkersAndCanBeUndone() throws {
        let window = try desk.note("☐ gạo\n☐ trứng")
        let text = window.textView
        text.selectAll(nil)
        window.toggleBold(nil)
        #expect(desk.store.body(of: window.id).spans == [
            .init(range: NSRange(location: 2, length: 3), style: .bold), .init(range: NSRange(location: 8, length: 5), style: .bold),
        ])
        #expect(text.currentStyle == .bold)
        text.undo()
        #expect(desk.store.body(of: window.id).spans.isEmpty)
        #expect((text.attribute(.font, on: "gạo") as? NSFont)?.fontDescriptor.symbolicTraits.contains(.bold) == false)
    }

    @Test func aStyleSwitchedOnIsUsedForTyping() throws {
        let window = try desk.note()
        window.toggleBold(nil)
        window.textView.type("đậm")
        window.toggleBold(nil)
        window.textView.type(" thường")
        #expect(desk.store.body(of: window.id) == RichText("đậm thường", spans: [.init(range: NSRange(location: 0, length: 3), style: .bold)]))
    }

    // MARK: Calculations

    @Test func returnWritesTheResultAndContinuesTheList() throws {
        let window = try desk.note()
        let text = window.textView
        text.locale = Locale(identifier: "vi_VN")
        text.type("[] Cà phê: 35.000 x 3 =\ntrà")
        #expect(text.string == "☐ Cà phê: 35.000 x 3 = 105.000\n☐ trà")
        text.type("\n\n7 / 2 =\n")
        #expect(text.string == "☐ Cà phê: 35.000 x 3 = 105.000\n☐ trà\n7 / 2 = 3,5\n")
        #expect(desk.store.body(of: window.id).string == text.string)
        text.undo()
        #expect(text.string == "☐ Cà phê: 35.000 x 3 = 105.000\n☐ trà\n7 / 2 =", "result and line break are one step")
        text.undoManager?.redo()
        #expect(text.string.hasSuffix("7 / 2 = 3,5\n"))
    }

    @Test func undoingTheNextLineLeavesTheResult() throws {
        let text = try desk.note("3 + 4 =").textView
        text.type("\nxong")
        text.undo()
        #expect(text.string == "3 + 4 = 7\n")
        text.undo()
        #expect(text.string == "3 + 4 =")
    }

    @Test func theResultKeepsTheStyleAndTheOneAtTheCursor() throws {
        let window = try desk.note()
        window.toggleBold(nil)
        window.textView.type("3 + 4 =")
        window.toggleBold(nil)
        window.textView.type("\nxong")
        #expect(desk.store.body(of: window.id) == RichText("3 + 4 = 7\nxong", spans: [.init(range: NSRange(location: 0, length: 9), style: .bold)]))
    }

    @Test func nothingIsCalculatedWhileAnInputMethodComposes() throws {
        let text = try desk.note("3 + 4 ").textView
        text.setMarkedText("=", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        text.insertNewline(nil)
        #expect(!text.string.contains("7"))
    }

    @Test func aLockedNoteIsNotCalculated() throws {
        let window = try desk.note("3 + 4 =")
        desk.store.update(window.id) { $0.isLocked = true }
        window.textView.insertNewline(nil)
        #expect(window.textView.string == "3 + 4 =")
    }

    // MARK: Mouse, menu, size

    private func event(_ type: NSEvent.EventType, _ text: NoteTextView, at point: NSPoint) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(with: type, location: text.convert(point, to: nil), modifierFlags: [], timestamp: 0,
                                        windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }

    @Test func tickingWithAClickDoesNotScroll() throws {
        let window = try desk.note("☐ gạo\n" + (1...60).map { "dòng \($0)" }.joined(separator: "\n"))
        window.noteView.layoutSubtreeIfNeeded()
        let text = window.textView
        text.layoutManager?.ensureLayout(for: try #require(text.textContainer))
        text.sizeToFit()
        text.scroll(.zero)
        text.mouseDown(with: try event(.leftMouseDown, text, at: NSPoint(x: 22, y: 12)))
        #expect(text.string.hasPrefix("☑ gạo"))
        #expect(text.visibleRect.minY == 0, "the cursor is at the end of the note, the user is not")
    }

    @Test func theContextMenuHasNothingThatANoteCannotKeep() throws {
        let window = try desk.note("xin chao")
        window.noteView.layoutSubtreeIfNeeded()
        let menu = try #require(window.textView.menu(for: event(.rightMouseDown, window.textView, at: NSPoint(x: 40, y: 12))))
        func actions(_ menu: NSMenu) -> [String] {
            menu.items.flatMap { [$0.action.map(NSStringFromSelector) ?? ""] + ($0.submenu.map(actions) ?? []) }
        }
        let all = actions(menu)
        for action in ["changeLayoutOrientation:", "orderFrontSubstitutionsPanel:", "toggleAutomaticQuoteSubstitution:",
                       "toggleAutomaticSpellingCorrection:", "orderFrontFontPanel:", "addFontTrait:", "showGuessPanel:"] {
            #expect(!all.contains(action), "\(action)")
        }
        for action in ["cut:", "copy:", "paste:", "checkSpelling:", "toggleContinuousSpellChecking:"] {
            #expect(all.contains(action), "\(action)")
        }
    }

    @Test func deepItemsKeepRoomForTheirTextInANarrowNote() throws {
        let window = try desk.note("\t\t\t\t\t\t☐ rất sâu trong danh sách", at: CGRect(x: 300, y: 300, width: 160, height: 240))
        window.noteView.layoutSubtreeIfNeeded()
        func indent() -> CGFloat? { (window.textView.attribute(.paragraphStyle, on: "sâu") as? NSParagraphStyle)?.headIndent }
        #expect(indent() == 66, "half of the 132 points that the text has")
        window.setFrame(CGRect(x: 300, y: 300, width: 400, height: 240), display: false)
        window.noteView.layoutSubtreeIfNeeded()
        #expect(indent() == 140, "with room, wrapped lines start under the text")
    }

    @Test func anImageIsDecodedAgainForASharperDisplay() throws {
        let file = desk.home.appendingPathComponent("a.png")
        try samplePNG(width: 800, height: 400).write(to: file)
        let cell = ImageCell(url: file)
        let size = NSSize(width: 200, height: 100)
        #expect(cell.image(for: size, scale: 1)?.width == 200)
        #expect(cell.image(for: size, scale: 2)?.width == 400)
        #expect(cell.image(for: size, scale: 1)?.width == 400, "going back costs nothing")
    }

    // MARK: Pasteboard

    private func pasteboard(_ fill: (NSPasteboard) -> Void) -> NSPasteboard {
        let board = NSPasteboard.withUniqueName()
        board.clearContents()
        fill(board)
        return board
    }
    private func paste(_ board: NSPasteboard, into text: NoteTextView) {
        // What `paste(_:)` and a drop call. The general pasteboard is the user's.
        #expect(text.readSelection(from: board))
        board.releaseGlobally()
    }

    @Test func aWebAddressPastedOverWordsMakesALink() throws {
        let window = try desk.note("xem trang này nhé")
        let text = window.textView
        text.select("trang này")
        paste(pasteboard { $0.setString("https://example.com/x\n", forType: .string) }, into: text)
        #expect(desk.store.body(of: window.id) == RichText(
            "xem trang này nhé", spans: [.init(range: NSRange(location: 4, length: 9), link: "https://example.com/x")]))
        text.setSelectedRange(NSRange(location: 13, length: 0))
        text.type("!")
        #expect(desk.store.body(of: window.id).spans.first?.range == NSRange(location: 4, length: 9), "typing after a link is not in it")
        text.undo()
        text.undo()
        #expect(desk.store.body(of: window.id) == RichText("xem trang này nhé"))
    }

    @Test func richTextOfAnotherAppKeepsOnlyOurStyles() throws {
        let foreign = NSMutableAttributedString(string: "To đậm và nền trắng, link", attributes: [
            .font: NSFont(name: "Times New Roman", size: 31)!, .foregroundColor: NSColor.red, .backgroundColor: NSColor.white,
        ])
        foreign.addAttribute(.font, value: NSFont(name: "Times New Roman Bold", size: 31)!, range: NSRange(location: 3, length: 3))
        foreign.addAttribute(.backgroundColor, value: NSColor.yellow, range: NSRange(location: 10, length: 3))
        foreign.addAttribute(.link, value: URL(string: "https://example.com/")!, range: NSRange(location: 21, length: 4))
        let window = try desk.note()
        let data = foreign.rtf(from: NSRange(location: 0, length: foreign.length))
        paste(pasteboard { $0.setData(data, forType: .rtf) }, into: window.textView)
        #expect(desk.store.body(of: window.id) == RichText("To đậm và nền trắng, link", spans: [
            .init(range: NSRange(location: 3, length: 3), style: .bold),
            .init(range: NSRange(location: 10, length: 3), style: .highlight),
            .init(range: NSRange(location: 21, length: 4), link: "https://example.com/"),
        ]))
        #expect((window.textView.attribute(.font, on: "To") as? NSFont)?.pointSize == 14)
    }

    @Test func htmlOfABrowserIsReadWithoutWebKit() throws {
        let html = """
            <meta charset='utf-8'><style>p { color: red }</style><p>Chào <b>bạn</b> &amp; <mark>tất cả</mark>
            <a href="https://example.com/t">trang</a></p><ul><li>một<ul><li><p>hai</p></li></ul></li>
            <li><input type="checkbox" checked> ba</li></ul><ol><li>x</li><li>y</li></ol>
            <img src="https://example.com/tracker.png"><span style="background-color: rgb(255, 255, 255)">cuối</span>
            """
        let window = try desk.note()
        paste(pasteboard { $0.setString(html, forType: .html) }, into: window.textView)
        let body = desk.store.body(of: window.id)
        #expect(body.string == "Chào bạn & tất cả trang\n• một\n\t• hai\n☑ ba\n1. x\n2. y\ncuối")
        #expect(body.spans == [
            .init(range: NSRange(location: 5, length: 3), style: .bold),
            .init(range: NSRange(location: 11, length: 6), style: .highlight),
            .init(range: NSRange(location: 18, length: 5), link: "https://example.com/t"),
        ])
    }

    @Test func aSpanThatRunsPastTheEndIsCutAndNotDropped() throws {
        let window = try desk.note()
        window.textView.load(RichText("đậm", spans: [
            .init(range: NSRange(location: 0, length: 9), style: .bold), .init(range: NSRange(location: 9, length: 2), style: .italic),
        ]))
        #expect(window.textView.content == RichText("đậm", spans: [.init(range: NSRange(location: 0, length: 3), style: .bold)]))
    }

    /// "Giá" used to become "Gi" when the other app did not name the encoding.
    @Test(arguments: ["%@", "<html><body>%@</body></html>", "<meta charset='utf-8'>%@",
                      "<!DOCTYPE html><html><head><meta charset=\"utf-8\"><title>x</title></head><body>%@</body></html>"])
    func everyVietnameseLetterOfAWebPageArrives(_ page: String) throws {
        let words = "àáâãèéêìíòóôõùúýăđĩũơư ÀÁÂÃÈÉÊÌÍÒÓÔÕÙÚÝĂĐĨŨƠƯ ạảấầẩẫậ ỳỷỹỵ"
        #expect(HTMLReader.read(page.replacingOccurrences(of: "%@", with: "<p>\(words)</p>")) { _ in nil }?.string == words)
    }

    @Test func zeroCharactersAreNotPasted() throws {
        let window = try desk.note()
        paste(pasteboard { $0.setString("m\0ột\0", forType: .string) }, into: window.textView)
        #expect(window.textView.string == "một")
        window.textView.selectAll(nil)
        paste(pasteboard { $0.setString("<p>h\0ai&#0; <b>ba</b></p>", forType: .html) }, into: window.textView)
        #expect(window.textView.string == "hai ba")
    }

    /// A Genmoji is an image that a note file cannot hold; the system then offers it as an ordinary one or not at all.
    @Test func genmojiAreNotTaken() throws {
        guard #available(macOS 15, *) else { return }
        let window = try desk.note()
        #expect(!window.textView.supportsAdaptiveImageGlyph)
    }

    @Test func aLongPageIsPastedInTimeThatGrowsWithItsLength() throws {
        let line = "<p>Dòng <b>số</b> một của <a href=\"https://example.com/a\">một trang</a> dài, <i>khá dài</i> đấy</p><ul><li>việc</li></ul>"
        let html = String(repeating: line, count: 600_000 / line.utf8.count)
        let window = try desk.note()
        let clock = ContinuousClock()
        let time = clock.measure { paste(pasteboard { $0.setString(html, forType: .html) }, into: window.textView) }
        #expect(window.textView.string.hasSuffix("đấy\n• việc"))
        // Quadratic, it took 27 seconds in a debug build.
        #expect(time < .seconds(10))
    }

    @Test func listsOfOtherAppsBecomeOurs() throws {
        let window = try desk.note()
        paste(pasteboard { $0.setString("• một\r\n\t◦\thai\r\n- [ ] ba\r\n- [x] bốn\r\n- năm", forType: .string) }, into: window.textView)
        #expect(window.textView.string == "• một\n\t• hai\n☐ ba\n☑ bốn\n- năm")
    }

    @Test func aListPastedIntoAnItemGetsNoSecondMarker() throws {
        let empty = try desk.note("☐ ")
        paste(pasteboard { $0.setString("• một\n• hai", forType: .string) }, into: empty.textView)
        #expect(empty.textView.string == "• một\n• hai")
        let full = try desk.note("☐ gạo ")
        paste(pasteboard { $0.setString("• một\n• hai", forType: .string) }, into: full.textView)
        #expect(full.textView.string == "☐ gạo một\n• hai")
    }

    @Test func pastingPlainTakesTheCharactersAndTheStyleAtTheCursor() throws {
        let window = try desk.note("☐ gạo")
        let text = window.textView
        window.toggleBold(nil)
        let board = pasteboard {
            $0.setString("<b>x</b>", forType: .html)
            $0.setString(" nếp\r\n- [ ] trứng 🥚\u{2028}https://example.com/a", forType: .string)
        }
        text.pastePlainText(from: board)
        board.releaseGlobally()
        let all = "☐ gạo nếp\n- [ ] trứng 🥚\nhttps://example.com/a"
        #expect(desk.store.body(of: window.id) == RichText(all, spans: [
            .init(range: NSRange(location: 5, length: (all as NSString).length - 5), style: .bold),
        ]))
        #expect(text.selectedRange() == NSRange(location: (all as NSString).length, length: 0))
        text.undo()
        #expect(desk.store.body(of: window.id) == RichText("☐ gạo"))
    }

    @Test func pastingPlainReplacesTheSelection() throws {
        let window = try desk.note("mua gạo tẻ")
        window.textView.select("gạo")
        // Not a link, which is what an ordinary paste makes of it.
        let board = pasteboard { $0.setString("https://example.com", forType: .string) }
        window.textView.pastePlainText(from: board)
        board.releaseGlobally()
        #expect(desk.store.body(of: window.id) == RichText("mua https://example.com tẻ"))
    }

    /// F-45. What Command-V does.
    private func commandV(_ text: NoteTextView, _ fill: (NSPasteboard) -> Void) {
        let board = pasteboard(fill)
        if !text.pasteWithoutLook(from: board) { #expect(text.readSelection(from: board)) }
        board.releaseGlobally()
    }

    @Test func withTheSettingCommandVPastesTextWithoutItsLook() throws {
        func fill(_ board: NSPasteboard) {
            let bold = NSAttributedString(string: "đậm 🥚", attributes: [.font: NSFont.boldSystemFont(ofSize: 20)])
            let all = NSRange(location: 0, length: bold.length)
            // Safari offers RTFD also for a text without any picture.
            board.setData(bold.rtfd(from: all)!, forType: .rtfd)
            board.setData(bold.rtf(from: all)!, forType: .rtf)
            board.setString("<b>đậm 🥚</b>", forType: .html)
            board.setString("đậm 🥚", forType: .string)
        }
        let window = try desk.note()
        commandV(window.textView, fill)
        #expect(desk.store.body(of: window.id).spans.map(\.style) == [.bold])
        desk.preferences.pastesPlain = true
        let plain = try desk.note()
        commandV(plain.textView, fill)
        #expect(desk.store.body(of: plain.id) == RichText("đậm 🥚"))
    }

    @Test func withTheSettingEverythingButTextIsPastedAsBefore() throws {
        desk.preferences.pastesPlain = true
        func pasted(_ fill: (NSPasteboard) -> Void) throws -> RichText {
            let window = try desk.note()
            commandV(window.textView, fill)
            return desk.store.body(of: window.id)
        }
        let png = samplePNG(width: 20, height: 10)
        let table = try pasted {
            $0.setString("<table><tr><th>Món</th><th>Giá</th></tr><tr><td>Phở</td><td>50k</td></tr></table>", forType: .html)
            $0.setString("Món\tGiá\nPhở\t50k", forType: .string)
        }
        #expect(table.string.hasPrefix("| Món | Giá |\n| --- | --- |\n| Phở | 50k |"))
        #expect(try pasted { $0.setData(png, forType: .png); $0.setString("ảnh.png", forType: .string) }.spans.first?.image != nil,
                "an image with its name")
        #expect(try pasted { $0.setData(png, forType: .png) }.spans.first?.image != nil)
        #expect(try pasted {
            $0.setString("<p>a <img src=\"data:image/png;base64,\(png.base64EncodedString())\"></p>", forType: .html)
            $0.setString("a", forType: .string)
        }.spans.contains { $0.image != nil })

        let picture = NSTextAttachment()
        picture.fileWrapper = FileWrapper(regularFileWithContents: png)
        picture.fileWrapper?.preferredFilename = "a.png"
        let mixed = NSMutableAttributedString(string: "xem ")
        mixed.append(NSAttributedString(attachment: picture))
        let data = try #require(mixed.rtfd(from: NSRange(location: 0, length: mixed.length)))
        #expect(try pasted { $0.setData(data, forType: .rtfd); $0.setString("xem ", forType: .string) }.spans.contains { $0.image != nil })

        let file = desk.home.appendingPathComponent("a.txt")
        try Data("trong tệp".utf8).write(to: file)
        #expect(try pasted { $0.writeObjects([file as NSURL]); $0.setString("a.txt", forType: .string) }.string == "trong tệp")

        // Text without a plain form of it still arrives.
        #expect(try pasted { $0.setString("<b>ba</b>", forType: .html) }.string == "ba")
    }

    @Test func withTheSettingAFileCutFromANoteStaysAFile() throws {
        desk.preferences.pastesPlain = true
        let source = desk.home.appendingPathComponent("giá.pdf")
        try Data("%PDF-1.4".utf8).write(to: source)
        let name = try #require(try desk.store.addFile(source))
        let from = try desk.note(), to = try desk.note()
        from.textView.insert(.file(name, title: "giá.pdf"))
        from.textView.selectAll(nil)
        commandV(to.textView) { #expect(from.textView.writeSelection(to: $0, types: from.textView.writablePasteboardTypes)) }
        #expect(desk.store.body(of: to.id) == desk.store.body(of: from.id))
    }

    @Test func withTheSettingAWebAddressOverWordsStillMakesALink() throws {
        desk.preferences.pastesPlain = true
        let window = try desk.note("xem trang này")
        window.textView.select("trang này")
        commandV(window.textView) { $0.setString("https://example.com/x", forType: .string) }
        #expect(desk.store.body(of: window.id) == RichText(
            "xem trang này", spans: [.init(range: NSRange(location: 4, length: 9), link: "https://example.com/x")]))
    }

    @Test func aLargeImageIsStoredSmallerAndNeverWiderThanTheNote() throws {
        let window = try desk.note("ảnh")
        window.noteView.layoutSubtreeIfNeeded()
        paste(pasteboard { $0.setData(samplePNG(width: 3200, height: 1000), forType: .png) }, into: window.textView)
        let body = desk.store.body(of: window.id)
        #expect(body.string == "ảnh\n\u{FFFC}\n")
        let name = try #require(body.spans.first?.image)
        let stored = try #require(NSBitmapImageRep(data: Data(contentsOf: desk.store.imageURL(name))))
        #expect(stored.pixelsWide == 1600)
        #expect(stored.pixelsHigh == 500)
        let layout = try #require(window.textView.layoutManager)
        layout.ensureLayout(for: try #require(window.textView.textContainer))
        #expect(layout.attachmentSize(forGlyphAt: layout.glyphIndexForCharacter(at: 4)).width == 232)
        window.textView.undo()
        #expect(desk.store.body(of: window.id) == RichText("ảnh"))
    }

    @Test func droppedFilesGiveTheirTextAndImages() throws {
        let folder = desk.home.appendingPathComponent("drop")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let text = folder.appendingPathComponent("a.txt"), markdown = folder.appendingPathComponent("b.md")
        let image = folder.appendingPathComponent("c.png"), other = folder.appendingPathComponent("d.zip")
        try Data("dòng một".utf8).write(to: text)
        try Data("- [ ] **việc**".utf8).write(to: markdown)
        try samplePNG(width: 20, height: 10).write(to: image)
        try Data([1, 2]).write(to: other)
        let window = try desk.note()
        paste(pasteboard { $0.writeObjects([text, markdown, other, image] as [NSURL]) }, into: window.textView)
        let body = desk.store.body(of: window.id)
        #expect(body.string == "dòng một\n☐ việc\n\u{FFFC}")
        #expect(body.spans.map(\.style) == [.bold, []])
        #expect(body.spans.last?.image != nil)
    }

    /// What Apple Stickies puts on the pasteboard: macOS names the list in the paragraph style only.
    @Test func aListPastedFromStickiesStaysAList() throws {
        let window = try desk.note()
        let style = NSMutableParagraphStyle()
        style.textLists = [NSTextList(markerFormat: .disc, options: 0)]
        let list = NSAttributedString(string: "gạo\nmuối", attributes: [.paragraphStyle: style])
        let data = list.rtf(from: NSRange(location: 0, length: list.length))
        paste(pasteboard { $0.setData(data, forType: .rtf) }, into: window.textView)
        #expect(window.textView.string == "• gạo\n• muối")
    }

    @Test func aCopyHasPlainTextAndRTFWithoutOurInk() throws {
        let window = try desk.note()
        let text = window.textView
        text.insert(RichText("☐ gạo nếp", spans: [.init(range: NSRange(location: 2, length: 3), style: [.bold, .highlight])]))
        text.selectAll(nil)
        let board = pasteboard { _ in }
        #expect(text.writeSelection(to: board, types: text.writablePasteboardTypes))
        #expect(board.string(forType: .string) == "☐ gạo nếp")
        let data = try #require(board.data(forType: .rtf))
        let rtf = try #require(NSAttributedString(rtf: data, documentAttributes: nil))
        #expect(rtf.string == "☐ gạo nếp")
        #expect(rtf.attribute(.foregroundColor, at: 3, effectiveRange: nil) == nil)
        // And back into another note, nothing is lost.
        let other = try desk.note()
        paste(board, into: other.textView)
        #expect(desk.store.body(of: other.id) == desk.store.body(of: window.id))
    }

    // MARK: Size

    @Test func typingInALongNoteStaysFast() throws {
        let lines = (0..<2000).map { $0 % 3 == 0 ? "☐ việc số \($0) cần làm trong tuần" : "Một dòng ghi chú bình thường số \($0), khá dài" }
        let window = try desk.note(lines.joined(separator: "\n"))
        let text = window.textView
        text.setSelectedRange(NSRange(location: 40_000, length: 0))
        // The best of many: the others measure what else this Mac is doing.
        let clock = ContinuousClock()
        let time = (0..<50).map { _ in
            clock.measure { text.insertText("a", replacementRange: NSRange(location: NSNotFound, length: 0)) }
        }.min()!
        // A frame at 60 Hz, in a debug build.
        #expect(time < .milliseconds(16))
    }
}
