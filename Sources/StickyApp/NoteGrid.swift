import AppKit

/// The grid of cards: a click opens, Command and Shift select.
@MainActor
final class NoteGrid: NSCollectionView, NSMenuItemValidation {
    var onClick: () -> Void = {}
    var onReturn: () -> Void = {}
    var onDelete: () -> Void = {}
    var onCopy: () -> Void = {}
    var onUndo: () -> Void = {}
    var canUndo: () -> Bool = { false }
    var makeMenu: () -> NSMenu? = { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        // A recognizer, because it knows a click from the start of a selection drag.
        let click = NSClickGestureRecognizer(target: self, action: #selector(clicked))
        click.delaysPrimaryMouseButtonEvents = false
        addGestureRecognizer(click)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    @objc private func clicked(_ recognizer: NSClickGestureRecognizer) {
        let modifiers = NSApp.currentEvent?.modifierFlags ?? []
        guard modifiers.isDisjoint(with: [.command, .shift, .control]),
              let path = indexPathForItem(at: recognizer.location(in: self)) else { return }
        selectionIndexPaths = [path]
        onClick()
    }

    override func keyDown(with event: NSEvent) {
        let isPlain = event.modifierFlags.isDisjoint(with: [.command, .control, .option])
        switch event.specialKey {
        case .carriageReturn? where isPlain, .enter? where isPlain: onReturn()
        case .delete? where isPlain, .deleteForward? where isPlain: onDelete()
        default: super.keyDown(with: event)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let path = indexPathForItem(at: convert(event.locationInWindow, from: nil)) else { return nil }
        if !selectionIndexPaths.contains(path) { selectionIndexPaths = [path] }
        return makeMenu()
    }

    /// Command-Delete and Command-C from the main menu.
    @objc func deleteNote(_ sender: Any?) { onDelete() }
    @objc func copy(_ sender: Any?) { onCopy() }
    /// Command-Z.
    @objc func undo(_ sender: Any?) { onUndo() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action == #selector(undo) ? canUndo() : item.action == #selector(selectAll(_:)) || !selectionIndexPaths.isEmpty
    }
}
