import AppKit
import StickyCore
import Testing
@testable import StickyApp

@MainActor @Suite struct MainMenuTests {
    private let delegate = AppDelegate()

    private func items(_ menu: NSMenu) -> [NSMenuItem] {
        menu.items.flatMap { [$0] + ($0.submenu.map(items) ?? []) }.filter { !$0.isSeparatorItem }
    }
    private func keys(_ item: NSMenuItem) -> String {
        let key = ["\r": "↩", "\u{8}": "⌫"][item.keyEquivalent] ?? item.keyEquivalent.uppercased()
        return key.isEmpty ? "" : item.keyEquivalentModifierMask.glyphs + key
    }

    /// The table of context/03-design/interaction.md.
    @Test func everyShortcutOfTheDesignIsInTheMenu() {
        let expected: [(String, Selector)] = [
            ("⌘N", #selector(AppActions.newNote)), ("⌘W", #selector(NoteActions.closeNote)), ("⌘⌫", #selector(NoteActions.deleteNote)),
            ("⌘P", #selector(NoteActions.printNote)), ("⌘B", #selector(NoteActions.toggleBold)), ("⌘I", #selector(NoteActions.toggleItalic)), ("⌘U", #selector(NoteActions.toggleUnderline)),
            ("⇧⌘X", #selector(NoteActions.toggleStrikethrough)), ("⇧⌘H", #selector(NoteActions.toggleHighlight)),
            ("⇧⌘L", #selector(NoteActions.toggleChecklist)), ("⇧⌘U", #selector(NoteActions.toggleBullets)), ("⌘↩", #selector(NoteActions.toggleDone)),
            ("⌘+", #selector(NoteActions.makeTextBigger)), ("⌘=", #selector(NoteActions.makeTextBigger)),
            ("⌘-", #selector(NoteActions.makeTextSmaller)), ("⌘0", #selector(NoteActions.resetTextSize)),
            ("⌘1", #selector(NoteActions.choosePaper)), ("⌘8", #selector(NoteActions.choosePaper)),
            ("⌥⌘1", #selector(NoteActions.chooseLayer)), ("⌥⌘3", #selector(NoteActions.chooseLayer)),
            ("⌥⌘T", #selector(NoteActions.toggleTranslucent)), ("⌥⌘L", #selector(NoteActions.toggleLocked)), ("⇧⌘M", #selector(NoteActions.toggleCollapsed)),
            ("⇧⌘R", #selector(NoteActions.remindMe)),
            ("⌘F", #selector(NSResponder.performTextFinderAction)), ("⇧⌘F", #selector(AppActions.searchLibrary)),
            ("⌥⇧⌘V", #selector(NSTextView.pasteAsPlainText)), ("⌘Z", Selector(("undo:"))), ("⇧⌘Z", Selector(("redo:"))),
        ]
        let all = items(MainMenu.make(target: delegate))
        for (key, action) in expected {
            #expect(all.contains { keys($0) == key && $0.action == action }, "\(key) \(action)")
        }
    }

    @Test func noShortcutIsUsedTwice() {
        let used = items(MainMenu.make(target: delegate)).map(keys).filter { !$0.isEmpty }
        #expect(Dictionary(grouping: used) { $0 }.filter { $1.count > 1 }.isEmpty)
    }

    /// Its panel hides whenever another app is active, which is nearly always.
    @Test func thereIsNoCommandForAPanelThatCannotBeSeen() {
        #expect(!items(MainMenu.make(target: delegate)).contains { $0.action == #selector(NSText.showGuessPanel(_:)) })
    }

    @Test func noteActionsGoToTheFocusedNote() {
        let all = items(MainMenu.make(target: delegate))
        #expect(all.first { $0.title == "Bold" }?.target == nil)
        #expect(all.first { $0.title == "Mint" }?.tag == 5)
        #expect(all.first { $0.title == "Mint" }?.image != nil)
        #expect(all.first { $0.title == "Floating" }?.tag == 2)
        #expect(all.first { $0.title == "Tidy Up" }?.target === delegate)
    }
}
