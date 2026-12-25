import AppKit
import StickyCore

/// "New Sticky Note" in the Services menu of every app (F-25). Resources/Info.plist names the method below.
@MainActor
final class SelectionService: NSObject {
    private let notes: NotesController

    init(notes: NotesController) { self.notes = notes }

    @objc func newNoteFromSelection(
        _ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>
    ) {
        let store = notes.store
        let reader = PasteReader { data in
            // A picture that cannot be stored must not cost the text around it.
            do { return try store.addImage(data) } catch { store.onError?(error); return nil }
        }
        guard let text = reader.read(pasteboard), text.string.contains(where: { !$0.isWhitespace }) else {
            error.pointee = L("There is no text to make a note from.") as NSString
            return
        }
        notes.present(text)
    }
}
