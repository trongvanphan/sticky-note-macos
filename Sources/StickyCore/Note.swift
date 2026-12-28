import CoreGraphics
import Foundation

/// How high a note rests when nobody is writing in it (ADR 0003).
public enum Layer: String, Codable, CaseIterable, Sendable {
    case desktop, normal, floating
}

/// Lines on the paper to write on (F-40).
public enum PaperPattern: String, CaseIterable, Sendable { case ruled, squares }

/// The state of a note: everything except its text. Stored as `<id>.json` (context/04-data/note-format.md).
public struct Note: Identifiable, Equatable, Sendable {
    public static let defaultSize = CGSize(width: 260, height: 240)
    public static let defaultFontSize: CGFloat = 14
    public static let fontSizes: ClosedRange<CGFloat> = 11...28
    /// How long a note stays in Recently Deleted (F-08). The Library, `sticky` and the assistants say "30 days" in words.
    public static let keptAfterDeletion: TimeInterval = 30 * 86_400

    public private(set) var id: UUID
    public var created: Date
    public var modified: Date
    public var paper: Paper { didSet { others["paper"] = nil } }
    public var layer: Layer { didSet { others["layer"] = nil } }
    /// The home frame: where the user put the note, expanded, in AppKit screen coordinates.
    public var frame: CGRect
    public var isOpen: Bool
    public var isCollapsed: Bool
    public var isTranslucent: Bool
    /// Its text and place stay as they are until it is unlocked (F-29). A guard against accidents, not a secret.
    public var isLocked: Bool
    /// File name in `attachments/` of the picture on the paper (F-28).
    public var picture: String?
    public var fontSize: CGFloat { didSet { others["fontSize"] = nil } }
    public var pattern: PaperPattern? { didSet { others["pattern"] = nil } }
    /// Bundle id of the app the note shows with (F-38).
    public var app: String?
    /// When the note was moved to Recently Deleted.
    public var deleted: Date?
    public var reminder: Reminder?
    /// When to remind again after "Snooze". `reminder.due` stays, because a repetition takes its clock time from it.
    public var snoozed: Date?
    /// What a later version wrote into the state file and this one cannot read, as JSON text by key (ADR 0015): fields that it does not
    /// know, and a paper, layer, pattern or size of the text that it does not have. The latter goes when somebody chooses another.
    var others: [String: String] = [:]

    public init(
        id: UUID = UUID(), created: Date = Date(), modified: Date? = nil, paper: Paper = .yellow,
        layer: Layer = .desktop, frame: CGRect = CGRect(origin: .zero, size: Note.defaultSize),
        isOpen: Bool = true, isCollapsed: Bool = false, isTranslucent: Bool = false,
        isLocked: Bool = false, picture: String? = nil,
        fontSize: CGFloat = Note.defaultFontSize, pattern: PaperPattern? = nil, app: String? = nil, deleted: Date? = nil,
        reminder: Reminder? = nil, snoozed: Date? = nil
    ) {
        self.id = id
        self.created = created
        self.modified = modified ?? created
        self.paper = paper
        self.layer = layer
        self.frame = frame
        self.isOpen = isOpen
        self.isCollapsed = isCollapsed
        self.isTranslucent = isTranslucent
        self.isLocked = isLocked
        self.picture = picture
        self.fontSize = fontSize
        self.pattern = pattern
        self.app = app
        self.deleted = deleted
        self.reminder = reminder
        self.snoozed = snoozed
    }

    /// The same note under an id of its own.
    func withNewID() -> Note {
        var note = self
        note.id = UUID()
        return note
    }

    /// The time the reminder is about, or until when it was put off. A deleted note never reminds.
    public var remindsAt: Date? { deleted == nil ? reminder.map { max(snoozed ?? $0.due, $0.due) } : nil }

    /// When the note comes forward next, or came and got no answer: at the early notice, and again at the time itself (ADR 0016).
    /// A `snoozed` before `due` puts off the early notice; one at `due` says that it was answered.
    /// Follows from the file and the clock, so nothing has to be written when the early notice ends without an answer.
    public func ringsAt(now: Date, calendar: Calendar) -> Date? {
        guard deleted == nil, let reminder else { return nil }
        let first = snoozed ?? min(reminder.notice(calendar: calendar) ?? reminder.due, reminder.due)
        return first < reminder.due && reminder.due <= now ? reminder.due : first
    }

    /// Sets, moves or removes the reminder. An early notice whose time has passed already is left out.
    public mutating func remind(_ reminder: Reminder?, now: Date, calendar: Calendar) {
        (self.reminder, snoozed) = (reminder, nil)
        if let reminder, reminder.due > now, let notice = reminder.notice(calendar: calendar), notice <= now { snoozed = reminder.due }
    }
}

/// How the Library sorts notes (F-30).
public enum NoteOrder: String, CaseIterable, Sendable {
    case edited, created, title
}
