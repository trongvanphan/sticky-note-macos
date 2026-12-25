import AppKit
import StickyCore

/// The texts a note had before (F-23, ADR 0007). Read from disk when the menu opens.
final class EarlierVersionsMenu: NSMenu, NSMenuDelegate {
    private struct Version { let id: NoteStore.Revision.ID, note: UUID }

    private let source: () -> (notes: NotesController, id: UUID)?

    /// `source` says which note, each time the menu opens.
    init(_ source: @escaping () -> (notes: NotesController, id: UUID)?) {
        self.source = source
        super.init(title: L("Earlier Versions"))
        delegate = self
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        removeAllItems()
        guard let (notes, id) = source() else { return addNothing() }
        // The text that was just replaced becomes a version when the new one is saved.
        notes.store.flush()
        for version in notes.store.revisions(of: id) {
            let words = ListEditing.title(of: version.preview)
            let start = words.count > 40 ? words.prefix(40) + "…" : words.isEmpty ? L("Image") : words
            let item = add("\(LibraryWindowController.date(version.date))  \(start)", #selector(NotesController.restoreVersion), target: notes)
            item.representedObject = Version(id: version.id, note: id)
            // Without an action it can be read, not chosen.
            if notes.store[id]?.isLocked == true { item.action = nil }
        }
        if items.isEmpty { addNothing() }
    }

    private func addNothing() {
        let item = NSMenuItem(title: L("No Earlier Versions"), action: nil, keyEquivalent: "")
        item.isEnabled = false
        addItem(item)
    }

    /// Without this AppKit may fill the menu, from disk, to look for a shortcut. macOS 27 does not; its documentation says
    /// that it can.
    func menuHasKeyEquivalent(
        _ menu: NSMenu, for event: NSEvent, target: AutoreleasingUnsafeMutablePointer<AnyObject?>,
        action: UnsafeMutablePointer<Selector?>
    ) -> Bool { false }

    fileprivate static func choice(_ item: NSMenuItem) -> (NoteStore.Revision.ID, UUID)? {
        (item.representedObject as? Version).map { ($0.id, $0.note) }
    }
}

extension NotesController {
    @objc func restoreVersion(_ sender: NSMenuItem) {
        guard let (version, id) = EarlierVersionsMenu.choice(sender), store[id]?.isLocked == false else { return }
        // Before the store changes the text: a word that is still being composed is part of what gets kept.
        window(for: id)?.textView.commitComposition()
        // Read first: with 20 versions, keeping the current text removes the oldest, which may be this one.
        let text = store.revisionBody(version, of: id)
        store.restoreRevision(version, of: id)
        // Someone who wants its text wants the note. In Recently Deleted it would be gone after 30 days.
        if store[id]?.deleted != nil, text == store.body(of: id) { store.restore(id) }
    }
}
