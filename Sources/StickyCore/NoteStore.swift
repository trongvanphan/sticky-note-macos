import Foundation

/// Owns every note. The only thing that changes them, and the only thing that saves them.
/// Changes are visible at once in memory and reach the disk within a second (N-10).
@MainActor
public final class NoteStore {
    public enum Change: Equatable, Sendable {
        case created(UUID), state(UUID), body(UUID)
        /// Gone for good.
        case removed(UUID)
    }
    public enum StoreError: Error { case inUse }

    public let home: URL
    /// Called once per run of failures, with the first error (N-11).
    public var onError: ((Error) -> Void)?

    /// Loads all notes. Throws `StoreError.inUse` when another process holds the folder (N-13).
    public init(home: URL) throws { fatalError("stub") }

    /// `STICKY_NOTE_HOME`, or `~/Library/Application Support/StickyNote`.
    public static var defaultHome: URL { fatalError("stub") }

    /// Not deleted, newest edit first.
    public var notes: [Note] { fatalError("stub") }
    /// In Recently Deleted, newest deletion first.
    public var deletedNotes: [Note] { fatalError("stub") }
    public subscript(id: UUID) -> Note? { fatalError("stub") }
    public func body(of id: UUID) -> RichText { fatalError("stub") }

    @discardableResult
    public func create(_ note: Note, body: RichText = RichText()) -> Note { fatalError("stub") }
    /// Changes state. Does not touch `modified`. Does nothing if nothing changed.
    public func update(_ id: UUID, _ change: (inout Note) -> Void) { fatalError("stub") }
    /// Changes the text and sets `modified`. Does nothing if nothing changed.
    public func setBody(_ body: RichText, of id: UUID) { fatalError("stub") }
    /// Closes the note; removes it for good if it has no text or image (F-08).
    public func close(_ id: UUID) { fatalError("stub") }
    /// To Recently Deleted. An empty note is removed for good.
    public func delete(_ id: UUID, now: Date = Date()) { fatalError("stub") }
    /// Back from Recently Deleted, open.
    public func restore(_ id: UUID) { fatalError("stub") }
    public func remove(_ id: UUID) { fatalError("stub") }
    /// Removes notes deleted more than 30 days ago, and images that no note uses.
    public func removeExpired(now: Date = Date()) { fatalError("stub") }

    /// Every word of the query must occur; case and accents are ignored (also đ = d). Empty query: all.
    public func search(_ query: String, deleted: Bool = false) -> [Note] { fatalError("stub") }

    /// Stores PNG data, returns the file name for `RichText.Span.image`.
    public func addImage(_ png: Data) throws -> String { fatalError("stub") }
    public func imageURL(_ name: String) -> URL { fatalError("stub") }

    /// One Markdown file per note, named after its title, with images beside them. Returns the number of notes.
    public func export(to folder: URL) throws -> Int { fatalError("stub") }

    /// `observer` is held weakly.
    public func observe(_ observer: AnyObject, _ handler: @escaping @MainActor (Change) -> Void) { fatalError("stub") }
    /// Returns when everything is on disk.
    public func flush() { fatalError("stub") }
}
