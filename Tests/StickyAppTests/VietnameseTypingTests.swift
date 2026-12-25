import AppKit
import StickyCore
import Testing
@testable import StickyApp

/// What the text view gets from input methods that send Backspace and type again (OpenKey, EVKey), for F-20.
@MainActor @Suite struct VietnameseTypingTests {
    let desk: TestDesk
    init() throws { desk = try TestDesk() }

    /// Telex keys. A digit is that many Backspaces, and the letters up to the next space arrive as one event.
    private static let words: [(keys: [String], result: String)] = [
        (["t", "i", "e", "1ê", "n", "g", "3ếng", " ", "v", "i", "e", "1ê", "t", "2ệt"], "tiếng việt"),
        (["d", "1đ", "u", "1ư", "o", "1ơ", "n", "g", "3ờng"], "đường"),
        (["a", "1ă", "n", " ", "u", "o", "1ô", "n", "g", "3ống"], "ăn uống"),
    ]

    private func send(_ keys: [String], to text: NoteTextView) {
        for key in keys {
            let count = key.first?.wholeNumberValue ?? 0
            for _ in 0..<count { text.nextEvent(); text.deleteBackward(nil) }
            text.nextEvent()
            text.insertText(count > 0 ? String(key.dropFirst()) : key, replacementRange: NSRange(location: NSNotFound, length: 0))
        }
    }

    @Test(arguments: ["", "Chào ", "• ", "☐ ", "☑ ", "\t☐ ", "☐ gạo\n☐ ", "gạo\n"])
    func replacedLettersGiveTheRightText(before: String) throws {
        for (keys, result) in Self.words {
            let window = try desk.note(before)
            send(keys, to: window.textView)
            #expect(window.textView.string == before + result)
            #expect(desk.store.body(of: window.id) == RichText(before + result))
            #expect(window.textView.selectedRange() == NSRange(location: ((before + result) as NSString).length, length: 0))
        }
    }

    @Test(arguments: ["Mua gạo", "☐ gạo", "• gạo"]) func wordsAtTheStartOfANoteOrItem(after: String) throws {
        for (keys, result) in Self.words {
            let window = try desk.note(after)
            let start = after.hasPrefix("Mua") ? 0 : 2
            window.textView.setSelectedRange(NSRange(location: start, length: 0))
            send(keys, to: window.textView)
            #expect(window.textView.string == String(after.prefix(start)) + result + String(after.dropFirst(start)))
        }
    }

    @Test func aListBegunWithADashTakesTheFirstWord() throws {
        for (marker, keys) in [("• ", ["-", " "]), ("☐ ", ["[", "]", " "])] {
            for (word, result) in Self.words {
                let text = try desk.note().textView
                send(keys + word, to: text)
                #expect(text.string == marker + result)
            }
        }
    }

    @Test(arguments: ["", "Chào ", "☐ "]) func aStyleSwitchedOnSurvivesTheReplacement(before: String) throws {
        for (keys, result) in Self.words {
            let window = try desk.note(before)
            window.toggleBold(nil)
            send(keys, to: window.textView)
            let start = (before as NSString).length
            #expect(desk.store.body(of: window.id) == RichText(before + result, spans: [
                .init(range: NSRange(location: start, length: (result as NSString).length), style: .bold),
            ]))
        }
    }

    /// Presses Backspace at these times, in seconds. `nil` is a key that is held down and repeats, or no key at all.
    private func backspaces(_ times: [TimeInterval?], in text: NoteTextView) {
        for time in times {
            text.keyTime = { time }
            text.deleteBackward(nil)
        }
    }

    @Test func aBackspaceTooManyInABurstLeavesTheMarker() throws {
        let text = try desk.note("☐ a").textView
        backspaces([10, 10.002, 10.004], in: text)
        #expect(text.string == "☐ ")
        text.insertText("â", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(text.string == "☐ â")
    }

    @Test func aPersonsBackspaceRemovesTheMarker() throws {
        // The fastest double press, a held key, a program that sends no times, and one that starts at the marker.
        for times in [[10, 10.05], [nil, nil], [0, 0]] as [[TimeInterval?]] {
            let text = try desk.note("☐ a").textView
            backspaces(times, in: text)
            #expect(text.string.isEmpty, "\(times)")
        }
        let text = try desk.note("☐ ").textView
        backspaces([10], in: text)
        #expect(text.string.isEmpty)
    }

    @Test func nothingRewritesWhatIsTyped() throws {
        let text = try desk.note().textView
        text.type("\"xin\" -- 'chào' ... (c) teh")
        #expect(text.string == "\"xin\" -- 'chào' ... (c) teh")
        #expect(!text.isAutomaticQuoteSubstitutionEnabled && !text.isAutomaticDashSubstitutionEnabled)
        #expect(!text.isAutomaticTextReplacementEnabled && !text.isAutomaticSpellingCorrectionEnabled)
    }
}
