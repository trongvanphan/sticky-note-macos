import AppKit
import StickyCore

/// "Link to Note": the other notes, newest edit first (F-39). Filled when it opens.
final class NoteLinkMenu: NSMenu, NSMenuDelegate {
    static let maximumNotes = 20
    private let source: () -> NoteWindow?

    init(_ source: @escaping () -> NoteWindow?) {
        self.source = source
        super.init(title: L("Link to Note"))
        delegate = self
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        removeAllItems()
        let window = source()
        for note in window?.store.notes.lazy.filter({ $0.id != window?.id }).prefix(Self.maximumNotes) ?? [] {
            guard let window, let title = window.store.linkTitle(of: note.id) else { continue }
            // Without an action it can be read, not chosen.
            let item = add(title.count > 40 ? title.prefix(40) + "…" : title, #selector(NoteWindow.linkToNote), target: window)
            if window.note?.isLocked == true { item.action = nil }
            item.representedObject = note.id
            item.image = NoteWindow.swatch(note.paper)
        }
        guard items.isEmpty else { return }
        let item = NSMenuItem(title: L("No Other Notes"), action: nil, keyEquivalent: "")
        item.isEnabled = false
        addItem(item)
    }

    func menuHasKeyEquivalent(
        _ menu: NSMenu, for event: NSEvent, target: AutoreleasingUnsafeMutablePointer<AnyObject?>,
        action: UnsafeMutablePointer<Selector?>
    ) -> Bool { false }
}

extension NoteStore {
    /// Words that can carry a link to this note.
    func linkTitle(of id: UUID) -> String? { self[id] == nil ? nil : title(of: id) }

    /// To paste into another note, or its title into another app.
    func copyLink(to id: UUID, on pasteboard: NSPasteboard) {
        let title = title(of: id), all = NSRange(location: 0, length: (title as NSString).length)
        let link = RichText(title, spans: [.init(range: all, link: Markdown.link(toNote: id))])
        pasteboard.clearContents()
        pasteboard.setString(Markdown.write(link), forType: NoteTextView.ownType)
        pasteboard.setString(title, forType: .string)
    }
}

extension NoteWindow {
    @objc func linkToNote(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID, let title = store.linkTitle(of: id) else { return }
        textView.insertLink(Markdown.link(toNote: id), title: title)
    }

    func copyNoteLink(_ sender: Any?) { store.copyLink(to: id, on: .general) }

    /// A click on a link to a note. One that is deleted is not opened by accident.
    func openNote(_ id: UUID) {
        guard let controller, let note = store[id] else { return NSSound.beep() }
        guard note.deleted != nil else { return controller.show(id) }
        let alert = NSAlert()
        alert.messageText = L("This note is in Recently Deleted")
        alert.informativeText = store.title(of: id)
        alert.addButton(withTitle: L("Restore"))
        alert.addButton(withTitle: L("Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        let answer = alert.runModal()
        Activation.shared.giveBack(closing: alert.window)
        if answer == .alertFirstButtonReturn { controller.show(id) }
    }
}
