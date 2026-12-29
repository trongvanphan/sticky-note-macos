import AppKit
import StickyCore

/// Actions that need no focused note. The app delegate performs them.
@MainActor @objc protocol AppActions {
    func newNote(_ sender: Any?)
    func togglePeek(_ sender: Any?)
    /// Hides all notes, or shows them when they are hidden.
    func toggleHidden(_ sender: Any?)
    func tidyUp(_ sender: Any?)
    func stack(_ sender: Any?)
    /// Moves every open note to the screen with the pointer.
    func gatherNotes(_ sender: Any?)
    func showLibrary(_ sender: Any?)
    func searchLibrary(_ sender: Any?)
    func showSettings(_ sender: Any?)
    func importNotes(_ sender: Any?)
    func exportNotes(_ sender: Any?)
    /// Notes that are gone, from a daily copy.
    func bringBackNotes(_ sender: Any?)
    /// Brings back what was deleted last.
    func undoDelete(_ sender: Any?)
    func showAbout(_ sender: Any?)
    func reportProblem(_ sender: Any?)
    /// `representedObject` is the note's `UUID`.
    func openNote(_ sender: NSMenuItem)
}

/// The main menu. It is never seen while the app has no Dock icon, but its key equivalents work all the same,
/// and with a Dock icon every action can be found in it (N-30).
@MainActor
enum MainMenu {
    /// Without a target it is only a list of the commands (`NoteShortcuts`).
    static func make(target: AppActions?) -> NSMenu {
        let menu = NSMenu()
        for submenu in [app(target), file(target), edit(target), format(), note(), view(target), window(target)] {
            let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
            item.submenu = submenu
            menu.addItem(item)
        }
        return menu
    }

    private static func app(_ target: AppActions?) -> NSMenu {
        let menu = NSMenu(title: L("Sticky Note"))
        menu.add(L("About Sticky Note"), #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
        menu.add(L("Report a Problem…"), #selector(AppActions.reportProblem), target: target)
        menu.addItem(.separator())
        menu.add(L("Settings…"), #selector(AppActions.showSettings), ",", target: target)
        menu.addItem(.separator())
        let services = NSMenu(title: L("Services"))
        menu.add(services)
        if target != nil { NSApplication.shared.servicesMenu = services }
        menu.addItem(.separator())
        // For the Library and Settings. Notes stay: they have Hide All.
        menu.add(L("Hide Sticky Note"), #selector(NSApplication.hide(_:)), "h")
        menu.add(L("Hide Others"), #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
        menu.add(L("Show All"), #selector(NSApplication.unhideAllApplications(_:)))
        menu.addItem(.separator())
        menu.add(L("Quit Sticky Note"), #selector(NSApplication.terminate(_:)), "q")
        return menu
    }

    private static func file(_ target: AppActions?) -> NSMenu {
        let menu = NSMenu(title: L("File"))
        menu.add(L("New Note"), #selector(AppActions.newNote), "n", target: target)
        menu.addItem(.separator())
        menu.add(L("Close"), #selector(NoteActions.closeNote), "w")
        menu.add(L("Delete"), #selector(NoteActions.deleteNote), "\u{8}")
        menu.addItem(.separator())
        menu.add(L("Copy Link to Note"), #selector(NoteActions.copyNoteLink))
        menu.add(L("Share…"), #selector(NoteActions.shareNote))
        menu.add(L("Share as PDF…"), #selector(NoteActions.shareNoteAsPDF))
        menu.add(L("Export as PDF…"), #selector(NoteActions.exportNoteAsPDF))
        menu.add(L("Print…"), #selector(NoteActions.printNote), "p")
        menu.addItem(.separator())
        menu.add(L("Import…"), #selector(AppActions.importNotes), target: target)
        menu.add(L("Export All Notes…"), #selector(AppActions.exportNotes), target: target)
        menu.add(L("Bring Back Notes…"), #selector(AppActions.bringBackNotes), target: target)
        return menu
    }

    private static func edit(_ target: AppActions?) -> NSMenu {
        let menu = NSMenu(title: L("Edit"))
        menu.add(L("Undo"), Selector(("undo:")), "z")
        menu.add(L("Redo"), Selector(("redo:")), "z", [.command, .shift])
        // Of a whole note. Command-Z does it in the Library.
        menu.add(L("Undo Delete"), #selector(AppActions.undoDelete), target: target)
        menu.addItem(.separator())
        menu.add(L("Cut"), #selector(NSText.cut(_:)), "x")
        menu.add(L("Copy"), #selector(NSText.copy(_:)), "c")
        menu.add(L("Paste"), #selector(NSText.paste(_:)), "v")
        menu.add(L("Paste as Plain Text"), #selector(NSTextView.pasteAsPlainText(_:)), "v", [.command, .option, .shift])
        menu.add(L("Select All"), #selector(NSResponder.selectAll(_:)), "a")
        menu.addItem(.separator())

        let find = NSMenu(title: L("Find"))
        func finder(_ title: String, _ action: NSTextFinder.Action, _ key: String, _ modifiers: NSEvent.ModifierFlags = .command) {
            find.add(title, #selector(NSResponder.performTextFinderAction(_:)), key, modifiers).tag = action.rawValue
        }
        finder(L("Find…"), .showFindInterface, "f")
        finder(L("Find Next"), .nextMatch, "g")
        finder(L("Find Previous"), .previousMatch, "g", [.command, .shift])
        finder(L("Use Selection for Find"), .setSearchString, "e")
        find.add(L("Jump to Selection"), #selector(NSResponder.centerSelectionInVisibleArea(_:)), "j")
        menu.add(find)

        let spelling = NSMenu(title: L("Spelling and Grammar"))
        // Without the spelling panel: it hides whenever another app is active. Suggestions are in the context menu.
        spelling.add(L("Check Document Now"), #selector(NSText.checkSpelling(_:)), ";")
        spelling.addItem(.separator())
        spelling.add(L("Check Spelling While Typing"), #selector(NSTextView.toggleContinuousSpellChecking(_:)))
        spelling.add(L("Check Grammar With Spelling"), #selector(NSTextView.toggleGrammarChecking(_:)))
        spelling.add(L("Correct Spelling Automatically"), #selector(NSTextView.toggleAutomaticSpellingCorrection(_:)))
        menu.add(spelling)
        return menu
    }

    private static func format() -> NSMenu {
        let menu = NSMenu(title: L("Format"))
        menu.add(L("Bold"), #selector(NoteActions.toggleBold), "b")
        menu.add(L("Italic"), #selector(NoteActions.toggleItalic), "i")
        menu.add(L("Underline"), #selector(NoteActions.toggleUnderline), "u")
        menu.add(L("Strikethrough"), #selector(NoteActions.toggleStrikethrough), "x", [.command, .shift])
        menu.add(L("Highlight"), #selector(NoteActions.toggleHighlight), "h", [.command, .shift])
        menu.addItem(.separator())
        menu.add(L("Checklist"), #selector(NoteActions.toggleChecklist), "l", [.command, .shift])
        menu.add(L("Bullets"), #selector(NoteActions.toggleBullets), "u", [.command, .shift])
        menu.add(L("Tick or Untick"), #selector(NoteActions.toggleDone), "\r")
        menu.addItem(.separator())
        menu.add(L("Insert Table"), #selector(NoteActions.insertTable))
        menu.add(L("Attach PDF…"), #selector(NoteActions.attachFile))
        menu.add(L("Record Audio"), #selector(NoteActions.recordVoice))
        menu.add(NoteLinkMenu { NSApp.keyWindow as? NoteWindow })
        menu.addItem(.separator())
        menu.add(L("Bigger"), #selector(NoteActions.makeTextBigger), "+")
        // The same key without Shift, which is what people press on most keyboards.
        let equals = menu.add(L("Bigger"), #selector(NoteActions.makeTextBigger), "=")
        equals.isHidden = true
        equals.allowsKeyEquivalentWhenHidden = true
        menu.add(L("Smaller"), #selector(NoteActions.makeTextSmaller), "-")
        menu.add(L("Normal Size"), #selector(NoteActions.resetTextSize), "0")
        return menu
    }

    private static func note() -> NSMenu {
        let menu = NSMenu(title: L("Note"))
        menu.add(paper())
        menu.add(layer())
        menu.add(AppMenu { NSApp.keyWindow as? NoteWindow })
        menu.addItem(.separator())
        menu.add(L("Remind Me…"), #selector(NoteActions.remindMe), "r", [.command, .shift])
        menu.add(L("Reminder Done"), #selector(NoteActions.finishReminder))
        menu.add(Snooze.menu(target: nil))
        menu.add(L("Remove Reminder"), #selector(NoteActions.removeReminder))
        menu.addItem(.separator())
        menu.add(L("Translucent"), #selector(NoteActions.toggleTranslucent), "t", [.command, .option])
        menu.add(L("Locked"), #selector(NoteActions.toggleLocked), "l", [.command, .option])
        menu.add(L("Collapse"), #selector(NoteActions.toggleCollapsed), "m", [.command, .shift])
        menu.addItem(.separator())
        menu.add(EarlierVersionsMenu {
            (NSApp.keyWindow as? NoteWindow).flatMap { window in window.controller.map { ($0, window.id) } }
        })
        return menu
    }

    private static func paper() -> NSMenu {
        let menu = NSMenu(title: L("Paper"))
        for (index, paper) in Paper.allCases.enumerated() {
            let item = menu.add(paper.title, #selector(NoteActions.choosePaper), "\(index + 1)")
            item.tag = index
            item.image = NoteWindow.swatch(paper)
        }
        menu.addItem(.separator())
        for (index, title) in ([L("Plain")] + PaperPattern.allCases.map(\.title)).enumerated() {
            menu.add(title, #selector(NoteActions.choosePattern)).tag = index - 1
        }
        menu.addItem(.separator())
        menu.add(L("Choose Picture…"), #selector(NoteActions.choosePicture))
        menu.add(L("Remove Picture"), #selector(NoteActions.removePicture))
        return menu
    }

    private static func layer() -> NSMenu {
        let menu = NSMenu(title: L("Layer"))
        for (index, layer) in Layer.allCases.enumerated() {
            menu.add(layer.title, #selector(NoteActions.chooseLayer), "\(index + 1)", [.command, .option]).tag = index
        }
        return menu
    }

    private static func view(_ target: AppActions?) -> NSMenu {
        let menu = NSMenu(title: L("View"))
        menu.add(L("Peek"), #selector(AppActions.togglePeek), target: target)
        menu.add(L("Hide All Notes"), #selector(AppActions.toggleHidden), target: target)
        menu.addItem(.separator())
        menu.add(L("Tidy Up"), #selector(AppActions.tidyUp), target: target)
        menu.add(L("Stack"), #selector(AppActions.stack), target: target)
        return menu
    }

    private static func window(_ target: AppActions?) -> NSMenu {
        let menu = NSMenu(title: L("Window"))
        menu.add(L("Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m")
        menu.add(L("Zoom"), #selector(NSWindow.performZoom(_:)))
        menu.addItem(.separator())
        menu.add(L("Bring Notes to This Screen"), #selector(AppActions.gatherNotes), target: target)
        menu.addItem(.separator())
        menu.add(L("Library"), #selector(AppActions.showLibrary), target: target)
        menu.add(L("Search Library"), #selector(AppActions.searchLibrary), "f", [.command, .shift], target: target)
        return menu
    }
}

extension NSMenu {
    /// Without a target the action goes to the focused note, or whatever else has the keyboard.
    @discardableResult
    func add(_ title: String, _ action: Selector, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command,
             target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = target
        addItem(item)
        return item
    }

    func add(_ submenu: NSMenu) {
        let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        addItem(item)
    }
}
