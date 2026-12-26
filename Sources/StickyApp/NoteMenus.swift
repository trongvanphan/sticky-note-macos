import AppKit
import StickyCore

/// The menus behind the header's buttons. Our menu bar is not visible while another app is in front, so these have
/// every command of a note, with its shortcut.
extension NoteWindow {
    func connectButtons() {
        let header = noteView.header
        header.closeButton.target = self
        header.closeButton.action = #selector(closeNote(_:))
        header.lockButton.target = self
        header.lockButton.action = #selector(toggleLocked(_:))
        header.appButton.target = self
        header.appButton.action = #selector(showAppMenu(_:))
        for button in [header.paperButton, header.layerButton, header.moreButton] {
            button.target = self
            button.action = #selector(showMenu(_:))
        }
    }

    @objc private func showMenu(_ sender: HeaderButton) {
        let header = noteView.header
        let menu = sender === header.paperButton ? paperMenu() : sender === header.layerButton ? layerMenu() : moreMenu()
        if let preferences = controller?.preferences { NoteShortcuts.apply(preferences, toNew: menu) }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 4), in: sender)
    }

    func paperMenu() -> NSMenu {
        let menu = NSMenu()
        for (index, paper) in Paper.allCases.enumerated() {
            let item = add(paper.title, #selector(choosePaper(_:)), "\(index + 1)", to: menu)
            item.tag = index
            item.image = Self.swatch(paper)
        }
        menu.addItem(.separator())
        for (index, title) in ([L("Plain")] + PaperPattern.allCases.map(\.title)).enumerated() {
            add(title, #selector(choosePattern(_:)), "", to: menu).tag = index - 1
        }
        menu.addItem(.separator())
        add(L("Choose Picture…"), #selector(choosePicture(_:)), "", to: menu)
        add(L("Remove Picture"), #selector(removePicture(_:)), "", to: menu)
        return menu
    }

    func layerMenu() -> NSMenu {
        let menu = NSMenu()
        for (index, layer) in Layer.allCases.enumerated() {
            let item = add(layer.title, #selector(chooseLayer(_:)), "\(index + 1)", [.command, .option], to: menu)
            item.tag = index
            item.image = NSImage(systemSymbolName: layer.symbol, accessibilityDescription: nil)
        }
        menu.addItem(.separator())
        menu.add(AppMenu { [weak self] in self })
        return menu
    }

    func moreMenu() -> NSMenu {
        let menu = NSMenu()
        add(L("Checklist"), #selector(toggleChecklist(_:)), "l", [.command, .shift], to: menu)
        add(L("Bullets"), #selector(toggleBullets(_:)), "u", [.command, .shift], to: menu)
        add(L("Tick or Untick"), #selector(toggleDone(_:)), "\r", to: menu)
        menu.addItem(.separator())
        add(L("Insert Table"), #selector(insertTable(_:)), "", to: menu)
        add(L("Attach PDF…"), #selector(attachFile(_:)), "", to: menu)
        add(L("Record Audio"), #selector(recordVoice(_:)), "", to: menu)
        menu.add(NoteLinkMenu { [weak self] in self })
        menu.addItem(.separator())
        add(L("Remind Me…"), #selector(remindMe(_:)), "r", [.command, .shift], to: menu)
        if reminders.isDue {
            menu.add(L("Reminder Done"), #selector(finishReminder(_:)), target: self)
            menu.add(Snooze.menu(target: self))
        }
        if note?.reminder != nil { menu.add(L("Remove Reminder"), #selector(removeReminder(_:)), target: self) }
        menu.addItem(.separator())
        let style = NSMenu()
        add(L("Bold"), #selector(toggleBold(_:)), "b", to: style)
        add(L("Italic"), #selector(toggleItalic(_:)), "i", to: style)
        add(L("Underline"), #selector(toggleUnderline(_:)), "u", to: style)
        add(L("Strikethrough"), #selector(toggleStrikethrough(_:)), "x", [.command, .shift], to: style)
        add(L("Highlight"), #selector(toggleHighlight(_:)), "h", [.command, .shift], to: style)
        let size = NSMenu()
        add(L("Bigger"), #selector(makeTextBigger(_:)), "+", to: size)
        add(L("Smaller"), #selector(makeTextSmaller(_:)), "-", to: size)
        add(L("Normal Size"), #selector(resetTextSize(_:)), "0", to: size)
        add(L("Paste as Plain Text"), #selector(NSTextView.pasteAsPlainText(_:)), "v", [.command, .option, .shift], to: menu).target = textView
        for (title, submenu) in [(L("Format"), style), (L("Text Size"), size)] {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.submenu = submenu
            menu.addItem(item)
        }
        menu.addItem(.separator())
        add(L("Translucent"), #selector(toggleTranslucent(_:)), "t", [.command, .option], to: menu)
        add(L("Locked"), #selector(toggleLocked(_:)), "l", [.command, .option], to: menu)
        add(L("Collapse"), #selector(toggleCollapsed(_:)), "m", [.command, .shift], to: menu)
        menu.addItem(.separator())
        menu.add(earlierVersions())
        add(L("Copy Link to Note"), #selector(copyNoteLink(_:)), "", to: menu)
        add(L("Share…"), #selector(shareNote(_:)), "", to: menu)
        add(L("Share as PDF…"), #selector(shareNoteAsPDF(_:)), "", to: menu)
        add(L("Export as PDF…"), #selector(exportNoteAsPDF(_:)), "", to: menu)
        add(L("Print…"), #selector(printNote(_:)), "p", to: menu)
        menu.addItem(.separator())
        add(L("Delete"), #selector(deleteNote(_:)), "\u{8}", to: menu)
        return menu
    }

    private func earlierVersions() -> NSMenu {
        EarlierVersionsMenu { [weak self] in self.flatMap { window in window.controller.map { ($0, window.id) } } }
    }

    @discardableResult
    private func add(
        _ title: String, _ action: Selector, _ key: String, _ modifiers: NSEvent.ModifierFlags = .command, to menu: NSMenu
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        // Not through the responder chain: the menu belongs to this note, whichever one has the keyboard.
        item.target = self
        menu.addItem(item)
        return item
    }

    /// Follows the menu's own appearance, which can differ from the note's while the menu is open.
    static func swatch(_ paper: Paper) -> NSImage {
        NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            let tone = paper.tone(dark: NSAppearance.currentDrawing().isDark)
            let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1))
            NSColor(tone.background).setFill()
            circle.fill()
            NSColor(tone.secondaryInk).withAlphaComponent(0.55).setStroke()
            circle.stroke()
            return true
        }
    }
}

extension PaperPattern {
    var title: String {
        switch self {
        case .ruled: L("Ruled")
        case .squares: L("Squares")
        }
    }
}
