import AppKit
import StickyCore
import Testing
@testable import StickyApp

@MainActor @Suite struct NoteWithAnAppTests {
    private static let safari = "com.apple.Safari", mail = "com.apple.mail"
    private func tied(_ desk: TestDesk) throws -> NoteWindow {
        let window = try desk.note("a", layer: .floating)
        desk.store.update(window.id) { $0.app = Self.safari }
        return window
    }

    @Test func isThereWhileItsAppIsInFront() throws {
        let desk = try TestDesk(), window = try tied(desk), other = try desk.note("b")
        #expect(!desk.isVisible(window))
        desk.switchTo(Self.safari)
        #expect(desk.isVisible(window))
        // The Library is no other app.
        desk.switchTo(nil)
        #expect(desk.isVisible(window))
        desk.switchTo(Self.mail)
        #expect(!desk.isVisible(window) && desk.isVisible(other))
        desk.store.update(window.id) { $0.app = nil }
        #expect(desk.isVisible(window))
    }

    @Test func staysWhileSomebodyWritesInIt() throws {
        let desk = try TestDesk(), window = try tied(desk)
        desk.switchTo(Self.safari)
        desk.click(window)
        desk.store.update(window.id) { $0.app = Self.mail }
        #expect(desk.isVisible(window) && window.isFocused)
        desk.clickElsewhere()
        #expect(!desk.isVisible(window))
    }

    @Test func isShownByACommandUntilItIsLeft() throws {
        let desk = try TestDesk(), window = try tied(desk)
        desk.notes.show(window.id)
        #expect(desk.isVisible(window) && window.isFocused)
        desk.clickElsewhere()
        #expect(!desk.isVisible(window))
        // By a program, without the keyboard: until another app comes to the front.
        desk.notes.present(window.id)
        #expect(desk.isVisible(window))
        desk.switchTo(Self.mail)
        #expect(!desk.isVisible(window))
    }

    @Test func peekAndRemindersShowIt() throws {
        let desk = try TestDesk(), window = try tied(desk)
        _ = try desk.note("b")
        desk.notes.togglePeek()
        #expect(desk.isVisible(window))
        desk.notes.togglePeek()
        #expect(!desk.isVisible(window))
        desk.notes.summon(window.id)
        #expect(desk.isVisible(window))
        desk.notes.dismiss(window.id)
        #expect(!desk.isVisible(window))
        desk.notes.hideAll()
        desk.switchTo(Self.safari)
        #expect(!desk.isVisible(window))
        desk.notes.showAll()
        #expect(desk.isVisible(window))
    }

    @Test func severalOpenedAtOnceAllShow() throws {
        let desk = try TestDesk(), first = try tied(desk), second = try tied(desk)
        desk.notes.show([first.id, second.id])
        #expect(desk.isVisible(first) && desk.isVisible(second) && second.isFocused)
        // Back to the app that was in front before, from a window of ours.
        desk.switchTo("com.example.editor")
        #expect(!desk.isVisible(first) && !desk.isVisible(second))
    }

    /// Undo is asked for in the app the user went to, and the note must be seen there (F-50).
    @Test func isBackAfterADeletionThoughItsAppIsNotInFront() throws {
        let desk = try TestDesk(), window = try tied(desk), id = window.id
        desk.store.update(id) { $0.layer = .desktop }
        desk.switchTo(Self.safari)
        window.deleteNote(nil)
        desk.switchTo(Self.mail)
        desk.notes.undoDelete()
        let back = try desk.window(id)
        #expect(desk.isVisible(back) && back.level == .floating && !back.isFocused)
        desk.switchTo(Self.mail)
        #expect(!desk.isVisible(back))
    }

    @Test func staysWhileItsFileWindowIsOpen() throws {
        let desk = try TestDesk(), window = try tied(desk)
        desk.notes.show(window.id)
        window.isAsking = true
        desk.clickElsewhere()
        #expect(desk.isVisible(window))
        window.isAsking = false
        #expect(desk.isVisible(window) && window.isFocused)
        desk.clickElsewhere()
        #expect(!desk.isVisible(window))
    }

    @Test func goesAfterItsReminderFormIsLeft() async throws {
        let reminders = try ReminderDesk(), desk = reminders.desk, window = try tied(desk)
        desk.notes.show(window.id)
        window.remindMe(nil)
        #expect(desk.isVisible(window) && window.reminders.panel != nil)
        window.reminders.closeForm(returnsFocus: false)
        desk.clickElsewhere()
        for _ in 0..<200 where desk.isVisible(window) { try await Task.sleep(for: .milliseconds(5)) }
        #expect(!desk.isVisible(window))
    }

    /// The button that stops the microphone is on the note.
    @Test func staysWhileItRecords() async throws {
        let desk = try TestDesk(), window = try tied(desk)
        final class Run: AudioRun { func stop() {} }
        desk.notes.voice.system = AudioSystem(
            isAvailable: { true }, isAllowed: { true }, explainDenied: {}, explainFailed: {}, explainUnsaved: { _ in },
            record: { file, _ in try Data("a".utf8).write(to: file); return Run() }, play: { _, _ in Run() })
        desk.switchTo(Self.safari)
        await desk.notes.voice.record(in: window.id)
        desk.switchTo(Self.mail)
        #expect(desk.isVisible(window))
        desk.notes.voice.stop()
        #expect(!desk.isVisible(window))
    }

    @Test func tidyingLeavesItAwayWhereItIs() throws {
        let desk = try TestDesk(), window = try tied(desk), frame = window.note?.frame
        _ = try desk.note("b")
        for arrange in [desk.notes.tidyUp, desk.notes.stack, desk.notes.gather] {
            arrange()
            #expect(!desk.isVisible(window) && window.note?.frame == frame)
        }
    }

    @Test func choosingAnAppTakesItOffTheDesktop() throws {
        let desk = try TestDesk(), window = try desk.note("a")
        let item = NSMenuItem()
        item.representedObject = Self.safari
        window.chooseApp(item)
        #expect(window.note?.app == Self.safari && window.note?.layer == .floating)
        #expect(!window.noteView.header.appButton.isHidden)
        #expect(window.noteView.header.appButton.toolTip == "Shows only with Safari")
        let menu = AppMenu { window }
        menu.menuNeedsUpdate(menu)
        #expect(menu.items.contains { $0.title == "Safari" && $0.state == .on })
        window.chooseApp(menu.items[0])
        #expect(window.note?.app == nil && window.noteView.header.appButton.isHidden)
    }
}

@MainActor @Suite struct PatternTests {
    @Test func isChosenInTheMenuAndNotOnAPicture() throws {
        let desk = try TestDesk(), window = try desk.note("a")
        let items = window.paperMenu().items
        let ruled = try #require(items.first { $0.title == "Ruled" }), plain = try #require(items.first { $0.title == "Plain" })
        #expect(window.validateMenuItem(plain) && plain.state == .on)
        window.choosePattern(ruled)
        #expect(window.note?.pattern == .ruled && window.textView.look.pattern == .ruled)
        #expect(window.validateMenuItem(ruled) && ruled.state == .on)
        window.choosePattern(plain)
        #expect(window.note?.pattern == nil)
        desk.store.update(window.id) { $0.picture = UUID().uuidString + ".png" }
        #expect(!window.validateMenuItem(ruled))
    }

    /// Lines are drawn and nothing about the text moves (F-20).
    @Test func layoutStaysTheSame() throws {
        let desk = try TestDesk(), window = try desk.note("Ẫ Ộ ỷ\n☐ a\n\nb")
        let manager = try #require(window.textView.layoutManager)
        func lines() -> [NSRect] {
            var rects: [NSRect] = []
            manager.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: manager.numberOfGlyphs)) { rect, _, _, _, _ in rects.append(rect) }
            return rects
        }
        let before = lines()
        desk.store.update(window.id) { $0.pattern = .squares }
        #expect(lines() == before)
    }
}

@MainActor @Suite struct NoteLinkTests {
    @Test func aLinkOutlivesTheTitle() throws {
        let desk = try TestDesk(), list = try desk.note("Mua sắm"), window = try desk.note("Xem ")
        let menu = NoteLinkMenu { window }
        menu.menuNeedsUpdate(menu)
        #expect(menu.items.map(\.title) == ["Mua sắm"])
        window.linkToNote(menu.items[0])
        #expect(Markdown.write(desk.store.body(of: window.id)) == "Xem [Mua sắm](\(list.id.uuidString).md)")
        desk.store.setBody(RichText("Tên khác"), of: list.id)
        desk.click(window)
        window.textView.clicked(onLink: "\(list.id.uuidString).md", at: 5)
        #expect(list.isFocused)
    }

    @Test func selectedWordsBecomeTheLink() throws {
        let desk = try TestDesk(), list = try desk.note("A"), window = try desk.note("xem đây nhé")
        window.textView.select("đây")
        window.textView.insertLink(Markdown.link(toNote: list.id), title: "A")
        #expect(Markdown.write(desk.store.body(of: window.id)) == "xem [đây](\(list.id.uuidString).md) nhé")
    }

    @Test func aCopiedLinkIsPastedAsOne() throws {
        let desk = try TestDesk(), list = try desk.note("A"), window = try desk.note()
        let pasteboard = NSPasteboard(name: .init("test." + UUID().uuidString))
        desk.store.copyLink(to: list.id, on: pasteboard)
        #expect(pasteboard.string(forType: .string) == "A")
        #expect(window.textView.readSelection(from: pasteboard))
        #expect(Markdown.write(desk.store.body(of: window.id)) == "[A](\(list.id.uuidString).md)")
        window.textView.selectAll(nil)
        _ = window.textView.writeSelection(to: pasteboard, types: [])
        #expect(pasteboard.string(forType: NoteTextView.ownType)?.contains(list.id.uuidString) == true)
    }
}
