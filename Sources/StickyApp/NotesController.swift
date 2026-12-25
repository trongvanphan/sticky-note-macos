import AppKit
import StickyCore

/// Owns the note windows and keeps them in step with the store. Everything outside the notes talks to this.
@MainActor
final class NotesController {
    let store: NoteStore
    let preferences: Preferences
    private(set) var isPeeking = false
    private(set) var isHidden = false

    init(store: NoteStore, preferences: Preferences) {
        self.store = store
        self.preferences = preferences
    }

    /// Opens windows for all open notes. Called once at launch.
    func start() { fatalError("stub") }
    @discardableResult func newNote(body: RichText = RichText()) -> UUID { fatalError("stub") }
    /// Opens (or restores) the note, brings it forward and gives it the keyboard.
    func show(_ id: UUID) { fatalError("stub") }
    func togglePeek() { fatalError("stub") }
    func hideAll() { fatalError("stub") }
    func showAll() { fatalError("stub") }
    func tidyUp() { fatalError("stub") }
    func stack() { fatalError("stub") }
}
