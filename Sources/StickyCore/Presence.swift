/// Whether an open note is on the screen, and how high: all that decides it, and the rules (ADR 0003, F-38).
///
/// Made anew from what is true at that moment and never kept. A note that is created, closed or focused during Peek therefore needs
/// no bookkeeping.
public struct Presence: Sendable {
    // MARK: The note

    public var layer: Layer
    /// Bundle id of the app it shows with. `nil` for a note that always shows.
    public var app: String?

    // MARK: All notes

    /// The app the user is in. Our own windows do not count.
    public var frontApp: String?
    public var isPeeking: Bool
    /// By Hide All.
    public var isHidden: Bool

    // MARK: Its window

    /// Has the keyboard.
    public var isFocused: Bool
    /// Somebody opened it, and has not left it yet.
    public var isVisited: Bool
    /// Made by another app, or back from a deletion, and not looked at yet.
    public var isPresented: Bool
    /// Its reminder is due, and nobody has clicked into it since.
    public var isCalling: Bool
    /// Its reminder came due, and it has had no answer and no Hide All since.
    public var isSummoned: Bool
    /// The form of its reminder is open, and has the keyboard.
    public var hasForm: Bool
    /// A file or print window of it is open.
    public var isAsking: Bool
    /// It records or plays.
    public var hasSound: Bool

    /// Nothing has a default: a fact that `NoteWindow.presence` forgets would be false without a word.
    public init(
        layer: Layer, app: String?, frontApp: String?, isPeeking: Bool, isHidden: Bool, isFocused: Bool, isVisited: Bool,
        isPresented: Bool, isCalling: Bool, isSummoned: Bool, hasForm: Bool, isAsking: Bool, hasSound: Bool
    ) {
        self.layer = layer
        self.app = app
        self.frontApp = frontApp
        self.isPeeking = isPeeking
        self.isHidden = isHidden
        self.isFocused = isFocused
        self.isVisited = isVisited
        self.isPresented = isPresented
        self.isCalling = isCalling
        self.isSummoned = isSummoned
        self.hasForm = hasForm
        self.isAsking = isAsking
        self.hasSound = hasSound
    }

    // MARK: The rules

    public var isOnScreen: Bool {
        if isPeeking || isSummoned { return true }
        if isHidden { return false }
        guard let app, app != frontApp else { return true }
        // Its app is not in front, but somebody is busy with it. The button that stops a sound is on the note.
        return isFocused || isVisited || isPresented || hasForm || isAsking || hasSound
    }

    /// The layer it is on now: `floating` while it is lifted, else the one it rests on.
    public var height: Layer {
        if isPeeking || isPresented || isCalling { return .floating }
        // Not a focused note of the normal layer: it is in front there, and lowering it later would put it in front of the
        // app the user went to.
        return (isFocused || hasForm) && layer != .normal ? .floating : layer
    }

    /// The layer whose spaces it is in. A due note is in all of them; one that is lifted for another reason stays where it is.
    public var spaces: Layer { isCalling ? .floating : layer }
}
