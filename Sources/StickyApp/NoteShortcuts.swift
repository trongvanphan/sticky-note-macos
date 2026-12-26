import AppKit
import StickyCore

/// The shortcuts of the commands in the menus (F-46). The menus are written with the standard keys, and `apply` puts the
/// user's in their place. The main menu is also the list of commands: what is added there can be changed in Settings.
@MainActor
enum NoteShortcuts {
    struct Command {
        /// The action, with the tag for papers and layers. It is stored in the settings, so an action keeps its name.
        let id: String
        let title: String
        /// The title of its menu.
        let group: String
        /// The standard keys, as in a menu. Empty when it has none.
        let key: String
        let modifiers: NSEvent.ModifierFlags
        /// A hidden second key for a command that is in the menu already.
        let isAlias: Bool
        /// The others are the usual ones of macOS, such as Copy and Quit.
        let canChange: Bool
    }

    /// Not kept: the titles are in the language of the moment.
    static var all: [Command] { commands(in: MainMenu.make(target: nil)) }
    static var changeable: [Command] { all.filter { $0.canChange && !$0.isAlias } }

    private static func commands(in menu: NSMenu) -> [Command] {
        menu.items.flatMap { item -> [Command] in
            if let submenu = item.submenu { return commands(in: submenu) }
            guard let action = item.action, let id = id(of: item) else { return [] }
            return [Command(id: id, title: item.title, group: menu.title, key: item.keyEquivalent, modifiers: item.keyEquivalentModifierMask,
                            isAlias: item.isHidden, canChange: canChange(action))]
        }
    }

    private static func canChange(_ action: Selector) -> Bool {
        let others = [#selector(AppActions.newNote), #selector(AppActions.searchLibrary), #selector(NSTextView.pasteAsPlainText(_:))]
        return others.contains(action) || protocol_getMethodDescription(NoteActions.self, action, true, true).name != nil
    }

    private static func id(of item: NSMenuItem) -> String? {
        item.action.map { item.tag == 0 ? NSStringFromSelector($0) : "\(NSStringFromSelector($0))\(item.tag)" }
    }

    // MARK: Menus

    /// A menu that was just made has the standard keys, and nothing to do for most people.
    static func apply(_ preferences: Preferences, toNew menu: NSMenu) {
        if !preferences.noteShortcuts.isEmpty { apply(preferences, to: menu) }
    }

    static func apply(_ preferences: Preferences, to menu: NSMenu) {
        apply(preferences.noteShortcuts, all.filter(\.canChange), to: menu)
    }

    private static func apply(_ own: [String: Shortcut?], _ commands: [Command], to menu: NSMenu) {
        for item in menu.items {
            if let submenu = item.submenu { apply(own, commands, to: submenu) }
            guard let id = id(of: item),
                  let standard = commands.first(where: { $0.id == id && $0.isAlias == item.isHidden }) else { continue }
            let changed = own[id]
            // What was recorded is the key of this keyboard already.
            item.allowsAutomaticKeyEquivalentLocalization = changed == nil
            if let changed {
                item.keyEquivalent = item.isHidden ? "" : changed?.keyEquivalent ?? ""
                item.keyEquivalentModifierMask = changed?.modifierFlags ?? []
            } else {
                item.keyEquivalent = standard.key
                item.keyEquivalentModifierMask = standard.modifiers
            }
        }
    }

    // MARK: Settings

    static func standard(_ command: Command) -> Shortcut? {
        command.key.isEmpty ? nil : KeyNames.keyCode(of: command.key).map { Shortcut(keyCode: $0, flags: command.modifiers) }
    }

    static func current(_ command: Command, _ preferences: Preferences) -> Shortcut? {
        preferences.noteShortcuts[command.id] ?? standard(command)
    }

    /// The standard keys are not stored, in whichever way they were typed: they stay the ones of a later version, and ⌘= stays a
    /// second key of ⌘+.
    static func set(_ shortcut: Shortcut?, for command: Command, _ preferences: Preferences) {
        let isStandard = if let shortcut {
            all.contains { $0.id == command.id && shortcut.types($0.key, $0.modifiers) }
        } else { command.key.isEmpty }
        if isStandard {
            preferences.noteShortcuts.removeValue(forKey: command.id)
        } else {
            preferences.noteShortcuts.updateValue(shortcut, forKey: command.id)
        }
    }

    /// The command that `shortcut` runs already.
    static func title(using shortcut: Shortcut, except id: String? = nil, _ preferences: Preferences) -> String? {
        let own = preferences.noteShortcuts
        return all.first { command in
            guard command.id != id else { return false }
            if command.canChange, let changed = own[command.id] {
                // By what they type, as the menu does: the number pad has the same digits.
                guard !command.isAlias, let changed else { return false }
                return shortcut.types(changed.keyEquivalent, changed.modifierFlags) || changed.types(shortcut.keyEquivalent, shortcut.modifierFlags)
            }
            return shortcut.types(command.key, command.modifiers)
        }?.title
    }

    /// Whether the user gave these keys to a command.
    static func isChanged(to event: NSEvent, _ preferences: Preferences) -> Bool {
        // Most keys are plain ones: nothing is read for them.
        guard let shortcut = Shortcut(event: event) else { return false }
        return preferences.noteShortcuts.values.contains { $0 == shortcut }
    }

    /// Whether Command-Delete still means the note, in the places that do not go through the menu.
    static func deletesWithStandardKeys(_ preferences: Preferences) -> Bool {
        preferences.noteShortcuts[NSStringFromSelector(#selector(NoteActions.deleteNote))] == nil
    }
}

private extension Shortcut {
    /// ⇧⌘/, which AppKit keeps for the Help menu: no other item gets it, even in an app without that menu.
    @MainActor var opensHelp: Bool { types("?", .command) }

    /// Whether these keys choose a menu item. `+` is reached with Shift on most keyboards and written without it.
    @MainActor func types(_ key: String, _ modifiers: NSEvent.ModifierFlags) -> Bool {
        guard !key.isEmpty else { return false }
        if modifierFlags == modifiers { return keyEquivalent == key }
        return modifierFlags == modifiers.union(.shift) && KeyNames.shifted(keyCode) == key
    }
}

/// "Note Shortcuts…" in Settings: every command of a note with its keys.
@MainActor
final class NoteShortcutsSheet: NSWindow {
    private let preferences: Preferences
    private let hotKeys: HotKeyCenter
    private(set) var recorders: [String: ShortcutRecorder] = [:]
    let message = SettingsWindowController.caption("")
    let restoreButton = NSButton(title: L("Restore Defaults"), target: nil, action: nil)

    init(preferences: Preferences, hotKeys: HotKeyCenter) {
        self.preferences = preferences
        self.hotKeys = hotKeys
        super.init(contentRect: NSRect(x: 0, y: 0, width: 440, height: 520), styleMask: [.titled], backing: .buffered, defer: true)
        title = L("Note Shortcuts")
        isReleasedWhenClosed = false
        contentView = makeContent()
        refresh()
    }

    private func makeContent() -> NSView {
        let grid = NSGridView()
        grid.rowSpacing = 6
        grid.columnSpacing = 12
        var group: String?
        for command in NoteShortcuts.changeable {
            if command.group != group {
                let header = NSTextField(labelWithString: command.group)
                header.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
                let row = grid.addRow(with: [header])
                if group != nil { row.topPadding = 14 }
                group = command.group
            }
            let recorder = makeRecorder(command)
            recorders[command.id] = recorder
            recorder.widthAnchor.constraint(equalToConstant: 150).isActive = true
            let title = NSTextField(labelWithString: command.title)
            title.lineBreakMode = .byTruncatingTail
            title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            grid.addRow(with: [title, recorder]).yPlacement = .center
        }
        // Leaves room for a scroll bar that is always there, as with a mouse.
        grid.column(at: 0).width = 196
        grid.column(at: 1).xPlacement = .trailing

        let list = FlippedView()
        let scroll = NSScrollView()
        scroll.documentView = list
        scroll.hasVerticalScroller = true
        scroll.borderType = .lineBorder
        let hint = SettingsWindowController.caption(L("These work while you are in a note. Click one and press the new keys."))
        restoreButton.target = self
        restoreButton.action = #selector(restore)
        let done = NSButton(title: L("Done"), target: self, action: #selector(finish))
        done.keyEquivalent = "\r"

        let content = NSView()
        for view in [hint, scroll, message, restoreButton, done] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        for view in [list, grid] { view.translatesAutoresizingMaskIntoConstraints = false }
        list.addSubview(grid)
        NSLayoutConstraint.activate([
            content.widthAnchor.constraint(equalToConstant: 440),
            content.heightAnchor.constraint(equalToConstant: 520),
            hint.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            hint.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            hint.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            scroll.topAnchor.constraint(equalTo: hint.bottomAnchor, constant: 10),
            scroll.leadingAnchor.constraint(equalTo: hint.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: hint.trailingAnchor),
            list.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            list.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            list.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            grid.topAnchor.constraint(equalTo: list.topAnchor, constant: 12),
            grid.bottomAnchor.constraint(equalTo: list.bottomAnchor, constant: -12),
            grid.leadingAnchor.constraint(equalTo: list.leadingAnchor, constant: 12),
            message.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 8),
            message.leadingAnchor.constraint(equalTo: hint.leadingAnchor),
            message.trailingAnchor.constraint(equalTo: hint.trailingAnchor),
            // Room for two lines, so that a message moves nothing.
            message.heightAnchor.constraint(equalToConstant: 28),
            restoreButton.topAnchor.constraint(equalTo: message.bottomAnchor, constant: 8),
            restoreButton.leadingAnchor.constraint(equalTo: hint.leadingAnchor),
            restoreButton.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -18),
            done.trailingAnchor.constraint(equalTo: hint.trailingAnchor),
            done.centerYAnchor.constraint(equalTo: restoreButton.centerYAnchor),
        ])
        return content
    }

    private func makeRecorder(_ command: NoteShortcuts.Command) -> ShortcutRecorder {
        let recorder = ShortcutRecorder(label: command.title)
        recorder.onChange = { [weak self, preferences] in
            NoteShortcuts.set($0, for: command, preferences)
            self?.refresh()
        }
        recorder.onRecording = { [hotKeys] in hotKeys.isSuspended = $0 }
        recorder.onMessage = { [weak self] in self?.show($0) }
        recorder.problem = { [weak self] in self?.problem(with: $0, for: command) }
        return recorder
    }

    private func problem(with shortcut: Shortcut, for command: NoteShortcuts.Command) -> String? {
        // Option alone types a character, such as å.
        guard !shortcut.modifierFlags.isDisjoint(with: [.control, .command]) else { return L("Add Control or Command to the key.") }
        // A key without a name could not be put into a menu.
        guard !shortcut.keyEquivalent.isEmpty else { return String(format: L("%@ cannot be used."), shortcut.glyphs) }
        let global = GlobalAction.allCases.first { preferences.shortcut(for: $0) == shortcut }?.displayName
        if let title = global ?? NoteShortcuts.title(using: shortcut, except: command.id, preferences) {
            return String(format: L("%@ is already used for “%@”."), shortcut.glyphs, title)
        }
        return shortcut.opensHelp || HotKeyCenter.isUsedBySystem(shortcut) ? String(format: L("macOS already uses %@."), shortcut.glyphs) : nil
    }

    private func refresh() {
        for command in NoteShortcuts.changeable { recorders[command.id]?.shortcut = NoteShortcuts.current(command, preferences) }
        restoreButton.isEnabled = !preferences.noteShortcuts.isEmpty
    }

    private func show(_ text: String?) {
        message.stringValue = text ?? ""
        guard let text else { return }
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [
            .announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }

    @objc private func restore() {
        makeFirstResponder(nil)
        show(nil)
        preferences.noteShortcuts = [:]
        refresh()
    }

    @objc private func finish() {
        // Ends a recording, so that the global shortcuts work again.
        makeFirstResponder(nil)
        sheetParent?.endSheet(self)
    }
    override func cancelOperation(_ sender: Any?) { finish() }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
