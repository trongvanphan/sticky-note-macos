import AppKit
import Carbon
import StickyCore
import Testing
@testable import StickyApp

private let strikethrough = "toggleStrikethrough:", bold = "toggleBold:", bigger = "makeTextBigger:", delete = "deleteNote:"
private let commandY = Shortcut(keyCode: UInt32(kVK_ANSI_Y), modifiers: UInt32(cmdKey))

/// F-46.
@MainActor @Suite struct NoteShortcutsTests {
    private final class Target: NSObject {
        var ran: [String] = []
        @objc func run(_ sender: NSMenuItem) { ran.append(sender.title) }
    }

    private func command(_ id: String) throws -> NoteShortcuts.Command { try #require(NoteShortcuts.changeable.first { $0.id == id }) }
    private func items(_ menu: NSMenu) -> [NSMenuItem] { menu.items.flatMap { [$0] + ($0.submenu.map(items) ?? []) } }
    private func item(_ id: String, in menu: NSMenu, hidden: Bool = false) throws -> NSMenuItem {
        try #require(items(menu).first { $0.action.map(NSStringFromSelector) == id && $0.isHidden == hidden })
    }
    private func sheet(_ preferences: Preferences) -> NoteShortcutsSheet {
        NoteShortcutsSheet(preferences: preferences, hotKeys: HotKeyCenter(preferences: preferences) { _ in })
    }
    /// As the keyboard sends it: what Shift does is in the characters.
    private func press(_ keyCode: Int, _ flags: NSEvent.ModifierFlags) throws -> NSEvent {
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(keyCode), keyDown: true))
        // The two have the same bits.
        event.flags = CGEventFlags(rawValue: UInt64(flags.rawValue))
        return try #require(NSEvent(cgEvent: event))
    }

    @Test func theListHasTheCommandsOfANoteAndNotTheOnesOfMacOS() {
        let ids = NoteShortcuts.changeable.map(\.id)
        #expect(Set(ids).count == ids.count)
        for id in ["newNote:", "closeNote:", delete, bold, strikethrough, "toggleDone:", "remindMe:", "insertTable:", "choosePaper:", "choosePaper:7",
                   "chooseLayer:2", "pasteAsPlainText:", "searchLibrary:"] {
            #expect(ids.contains(id), "\(id)")
        }
        for id in ["copy:", "paste:", "undo:", "terminate:", "showSettings:", "performTextFinderAction:1"] { #expect(!ids.contains(id), "\(id)") }
    }

    @Test func everyStandardKeyCanBeShownInItsField() {
        for command in NoteShortcuts.changeable where !command.key.isEmpty {
            #expect(NoteShortcuts.standard(command) != nil, "\(command.id)")
        }
    }

    @Test func aChangeIsStoredAndTheStandardIsNot() throws {
        try withPreferences { preferences in
            let command = try command(strikethrough)
            let standard = try #require(NoteShortcuts.current(command, preferences))
            NoteShortcuts.set(commandY, for: command, preferences)
            #expect(NoteShortcuts.current(command, preferences) == commandY)
            NoteShortcuts.set(nil, for: command, preferences)
            #expect(preferences.noteShortcuts.count == 1 && NoteShortcuts.current(command, preferences) == nil)
            NoteShortcuts.set(standard, for: command, preferences)
            #expect(preferences.noteShortcuts.isEmpty && NoteShortcuts.current(command, preferences) == standard)
        }
    }

    @Test func menusFollowAndComeBack() throws {
        try withPreferences { preferences in
            let menu = MainMenu.make(target: nil)
            let before = items(menu).map { $0.keyEquivalentModifierMask.glyphs + $0.keyEquivalent }
            preferences.noteShortcuts = [strikethrough: commandY, bold: nil, bigger: Shortcut(keyCode: UInt32(kVK_F5), modifiers: UInt32(cmdKey))]
            NoteShortcuts.apply(preferences, to: menu)
            let changed = try item(strikethrough, in: menu)
            #expect(changed.keyEquivalent == commandY.keyEquivalent && changed.keyEquivalentModifierMask == .command)
            #expect(try item(bold, in: menu).keyEquivalent.isEmpty)
            #expect(try item(bigger, in: menu, hidden: true).keyEquivalent.isEmpty)
            #expect(try item("toggleItalic:", in: menu).keyEquivalent == "i")
            preferences.noteShortcuts = [:]
            NoteShortcuts.apply(preferences, to: menu)
            #expect(items(menu).map { $0.keyEquivalentModifierMask.glyphs + $0.keyEquivalent } == before)
        }
    }

    /// Keys as they come from a keyboard, through the menu of AppKit.
    @Test func recordedKeysRunTheCommand() throws {
        let presses: [(Int, NSEvent.ModifierFlags)] = [
            (kVK_ANSI_Y, .command), (kVK_ANSI_1, [.command, .shift]), (kVK_ANSI_J, .control),
            (kVK_ANSI_Semicolon, [.command, .shift]), (kVK_F5, [.command, .function]), (kVK_ANSI_H, [.control, .option]),
        ]
        for (key, flags) in presses { try recordAndPress(key, flags) }
    }

    private func recordAndPress(_ key: Int, _ flags: NSEvent.ModifierFlags) throws {
        try withPreferences { preferences in
            let event = try press(key, flags)
            NoteShortcuts.set(try #require(Shortcut(event: event)), for: try command(strikethrough), preferences)
            let menu = MainMenu.make(target: nil), target = Target()
            NoteShortcuts.apply(preferences, to: menu)
            for item in items(menu) where item.submenu == nil && !item.isSeparatorItem {
                item.target = target
                item.action = #selector(Target.run)
            }
            #expect(menu.performKeyEquivalent(with: event), "\(flags.glyphs) \(key)")
            #expect(target.ran == ["Strikethrough"], "\(flags.glyphs) \(key)")
        }
    }

    @Test func takenKeysAreRefusedAndTheMessageNamesTheirCommand() throws {
        try withPreferences { preferences in
            let sheet = sheet(preferences)
            let recorder = try #require(sheet.recorders[strikethrough]), standard = recorder.shortcut
            recorder.startRecording()
            recorder.record(try press(kVK_ANSI_B, .command))
            #expect(sheet.message.stringValue == "⌘B is already used for “Bold”.")
            recorder.record(try press(kVK_ANSI_C, .command))
            #expect(sheet.message.stringValue == "⌘C is already used for “Copy”.")
            // The two ways to type ⌘+.
            recorder.record(try press(kVK_ANSI_Equal, .command))
            #expect(sheet.message.stringValue == "⌘= is already used for “Bigger”.")
            recorder.record(try press(kVK_ANSI_Equal, [.command, .shift]))
            #expect(sheet.message.stringValue == "⇧⌘= is already used for “Bigger”.")
            recorder.record(try press(kVK_ANSI_Slash, [.command, .shift]))
            #expect(sheet.message.stringValue == "macOS already uses ⇧⌘/.")
            recorder.record(try press(kVK_ANSI_J, .option))
            #expect(sheet.message.stringValue == "Add Control or Command to the key.")
            preferences.setShortcut(Shortcut(keyCode: 80, modifiers: 0x1B00), for: .peek)
            recorder.record(try press(80, [.command, .shift, .option, .control]))
            #expect(sheet.message.stringValue.hasSuffix("is already used for “Peek”."))
            #expect(recorder.isRecording && recorder.shortcut == standard && preferences.noteShortcuts.isEmpty)
        }
    }

    @Test func keysThatWereGivenUpAreFreeAndNewOnesAreNot() throws {
        try withPreferences { preferences in
            let commandB = try #require(NoteShortcuts.standard(try command(bold)))
            #expect(NoteShortcuts.title(using: commandB, preferences) == "Bold")
            #expect(NoteShortcuts.title(using: commandB, except: bold, preferences) == nil)
            NoteShortcuts.set(commandY, for: try command(bold), preferences)
            #expect(NoteShortcuts.title(using: commandB, preferences) == nil)
            #expect(NoteShortcuts.title(using: commandY, preferences) == "Bold")
        }
    }

    @Test func theStandardKeysTypedAnotherWayAreNoChange() throws {
        try withPreferences { preferences in
            let recorder = try #require(sheet(preferences).recorders[bigger]), menu = MainMenu.make(target: nil)
            for flags in [NSEvent.ModifierFlags.command, [.command, .shift]] {
                recorder.startRecording()
                recorder.record(try press(kVK_ANSI_Equal, flags))
                NoteShortcuts.apply(preferences, to: menu)
                #expect(preferences.noteShortcuts.isEmpty)
                #expect(try item(bigger, in: menu, hidden: true).keyEquivalent == "=")
            }
        }
    }

    @Test func theNumberPadHasTheSameDigits() throws {
        try withPreferences { preferences in
            NoteShortcuts.set(Shortcut(keyCode: UInt32(kVK_ANSI_1), modifiers: UInt32(controlKey)), for: try command(strikethrough), preferences)
            let pad = Shortcut(keyCode: UInt32(kVK_ANSI_Keypad1), modifiers: UInt32(controlKey))
            #expect(NoteShortcuts.title(using: pad, except: bold, preferences) == "Strikethrough")
        }
    }

    @Test func aGlobalShortcutCannotTakeTheKeysOfANoteCommand() throws {
        try withPreferences { preferences in
            let settings = SettingsWindowController(preferences: preferences, hotKeys: HotKeyCenter(preferences: preferences) { _ in },
                                                    home: FileManager.default.temporaryDirectory, loginItem: LoginItem(status: { .enabled }, setEnabled: { _ in }))
            let recorder = try #require(settings.recorders[.peek])
            recorder.startRecording()
            recorder.record(try press(kVK_ANSI_B, .command))
            #expect(settings.shortcutMessage.stringValue == "⌘B is already used for “Bold”.")
        }
    }

    @Test func restoreDefaultsBringsAllBack() throws {
        try withPreferences { preferences in
            let sheet = sheet(preferences)
            #expect(!sheet.restoreButton.isEnabled)
            let recorder = try #require(sheet.recorders[strikethrough]), standard = recorder.shortcut
            recorder.startRecording()
            recorder.record(try press(kVK_ANSI_Y, .command))
            #expect(recorder.text == "⌘Y" && preferences.noteShortcuts == [strikethrough: commandY] && sheet.restoreButton.isEnabled)
            sheet.restoreButton.performClick(nil)
            #expect(recorder.shortcut == standard && preferences.noteShortcuts.isEmpty && !sheet.restoreButton.isEnabled)
        }
    }

    /// The text view knows Command-Delete itself, for the start of an empty note (F-46 must reach that too).
    @Test func commandDeleteLeavesTheNoteWhenDeleteHasOtherKeys() throws {
        let desk = try TestDesk()
        let id = desk.notes.newNote()
        let window = try desk.window(id)
        desk.preferences.noteShortcuts = [delete: nil]
        window.textView.deleteToBeginningOfLine(nil)
        #expect(desk.store[id]?.isOpen == true)
        desk.preferences.noteShortcuts = [:]
        window.textView.deleteToBeginningOfLine(nil)
        // An empty note is not kept.
        #expect(desk.store[id] == nil)
    }

    /// A disabled menu item leaves its keys to the text view, which must know them. What it does then needs a real keyboard: UI test.
    @Test func theTextKnowsTheKeysOfCommands() throws {
        let desk = try TestDesk()
        let text = try desk.window(desk.notes.newNote(body: RichText("one two"))).textView
        let controlK = try press(kVK_ANSI_K, .control)
        desk.preferences.noteShortcuts = ["toggleDone:": Shortcut(event: controlK)]
        #expect(text.isCommand(controlK))
        #expect(try !text.isCommand(press(kVK_ANSI_K, [])))
        desk.preferences.noteShortcuts = [:]
        #expect(!text.isCommand(controlK))
    }

    /// The menus of a note name their commands and no keys. One that is missing in the main menu would have none.
    @Test func theMenusOfANoteHaveTheKeysOfTheMainMenu() throws {
        func keys(_ item: NSMenuItem) -> String { item.keyEquivalent.isEmpty ? "" : item.keyEquivalentModifierMask.glyphs + item.keyEquivalent }
        func id(_ item: NSMenuItem) -> String { "\(item.action.map(NSStringFromSelector) ?? "")\(item.tag)" }
        let main = Dictionary(items(MainMenu.make(target: nil)).filter { !$0.isHidden }.map { (id($0), keys($0)) }) { first, _ in first }
        let desk = try TestDesk()
        let window = try desk.window(desk.notes.newNote())
        let mine = [window.paperMenu(), window.layerMenu(), window.moreMenu()].flatMap(items)
        for item in mine where item.action != nil && item.submenu == nil {
            #expect(main[id(item)] == keys(item), "\(item.title)")
        }
        #expect(mine.filter { !keys($0).isEmpty }.count == 29)
        let more = window.moreMenu()
        #expect(try keys(item(strikethrough, in: more)) == "⇧⌘x")
        #expect(try keys(item("toggleItalic:", in: more)) == "⌘i")
    }

    @Test func theMenusOfANoteShowTheUsersKeys() throws {
        let desk = try TestDesk()
        let window = try desk.window(desk.notes.newNote())
        desk.preferences.noteShortcuts = [strikethrough: commandY, "insertTable:": Shortcut(keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(cmdKey))]
        let menu = window.moreMenu()
        #expect(try item(strikethrough, in: menu).keyEquivalent == commandY.keyEquivalent)
        #expect(try item("insertTable:", in: menu).keyEquivalent == "t")
        #expect(try item("insertTable:", in: menu).keyEquivalentModifierMask == .command)
    }
}
