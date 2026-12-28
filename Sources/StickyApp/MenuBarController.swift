import AppKit
import StickyCore

/// The menu bar item and its menu (F-13). The menu is built when it opens, so it costs nothing in between.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    static let maximumNotes = 15

    private let notes: NotesController
    private weak var target: AppActions?
    private var item: NSStatusItem?

    init(notes: NotesController, target: AppActions) {
        self.notes = notes
        self.target = target
    }

    func install() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(systemSymbolName: "note.text", accessibilityDescription: L("Sticky Note"))
        image?.isTemplate = true
        item.button?.image = image
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        self.item = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        addGlobal(L("New Note"), #selector(AppActions.newNote), .newNote, to: menu)
        addGlobal(L("Peek"), #selector(AppActions.togglePeek), .peek, to: menu).state = notes.isPeeking ? .on : .off
        // The title is set by the target's `validateMenuItem`, as in the main menu.
        menu.add(L("Hide All Notes"), #selector(AppActions.toggleHidden), target: target)
        menu.addItem(.separator())
        menu.add(L("Tidy Up"), #selector(AppActions.tidyUp), target: target)
        menu.add(L("Stack"), #selector(AppActions.stack), target: target)
        menu.add(L("Bring Notes to This Screen"), #selector(AppActions.gatherNotes), target: target)

        if notes.canUndoDelete { menu.add(L("Undo Delete"), #selector(AppActions.undoDelete), target: target) }

        let open = notes.store.notes.filter(\.isOpen).prefix(Self.maximumNotes)
        if !open.isEmpty {
            menu.addItem(.separator())
            menu.addItem(.sectionHeader(title: L("Open Notes")))
        }
        for note in open {
            let title = notes.store.title(of: note.id)
            let item = menu.add(title.count > 40 ? title.prefix(40) + "…" : title, #selector(AppActions.openNote), target: target)
            item.image = note.app.flatMap { OtherApp(id: $0).icon() } ?? NoteWindow.swatch(note.paper)
            item.representedObject = note.id
        }

        menu.addItem(.separator())
        addGlobal(L("Library"), #selector(AppActions.showLibrary), .library, to: menu)
        menu.add(L("Settings…"), #selector(AppActions.showSettings), ",", target: target)
        menu.addItem(.separator())
        // Without a Dock icon there is no menu bar, so what is seldom needed has its only place here.
        let more = NSMenu(title: L("More"))
        more.add(L("Import…"), #selector(AppActions.importNotes), target: target)
        more.add(L("Export All Notes…"), #selector(AppActions.exportNotes), target: target)
        more.add(L("Bring Back Notes…"), #selector(AppActions.bringBackNotes), target: target)
        more.addItem(.separator())
        more.add(L("Report a Problem…"), #selector(AppActions.reportProblem), target: target)
        more.add(L("About Sticky Note"), #selector(AppActions.showAbout), target: target)
        menu.add(more)
        menu.add(L("Quit Sticky Note"), #selector(NSApplication.terminate(_:)), "q", target: NSApplication.shared)
    }

    /// The menu shows the global shortcut, which is where people learn it.
    @discardableResult
    private func addGlobal(_ title: String, _ action: Selector, _ global: GlobalAction, to menu: NSMenu) -> NSMenuItem {
        let shortcut = notes.preferences.shortcut(for: global)
        return menu.add(title, action, shortcut?.keyEquivalent ?? "", shortcut?.modifierFlags ?? [], target: target)
    }
}

extension NoteStore {
    /// What lists call a note: its first line, or what it is when it has no words.
    func title(of id: UUID) -> String {
        let body = body(of: id)
        let title = ListEditing.title(of: body.string)
        if !title.isEmpty { return title }
        return body.spans.contains { $0.image != nil } ? L("Image") : L("Empty Note")
    }
}
