import Foundation

/// Owns every note. The only thing that changes them, and the only thing that saves them.
/// Changes are visible at once in memory and reach the disk within a second (N-10).
/// Call `flush()` before letting go of a store: what is not saved yet goes with it.
@MainActor
public final class NoteStore {
    public enum Change: Equatable, Sendable {
        case created(UUID), state(UUID), body(UUID)
        /// Gone for good.
        case removed(UUID)
    }
    public enum StoreError: Error { case inUse }
    /// The text that was replaced has no copy among the earlier versions. The note itself is saved.
    public struct CopyError: Error {
        public let underlying: any Error
        public init(underlying: any Error) { self.underlying = underlying }
    }

    /// An image or a file is not in the attachments. Unlike a text it is not kept in memory, and nobody tries again.
    public struct AttachmentError: Error {
        public let underlying: any Error
        public init(underlying: any Error) { self.underlying = underlying }
    }

    enum Body: Sendable {
        case unread(String), read(RichText)
        /// May have to read Markdown.
        var text: RichText {
            switch self {
            case .unread(let markdown): Markdown.read(markdown)
            case .read(let text): text
            }
        }
    }
    private struct Entry {
        var note: Note
        /// Markdown until somebody asks for the text, so that launch parses only the notes that are shown.
        var body: Body
        /// The text without case and accents, made by the first search.
        var searchText: String?
    }
    /// The files of a note that differ from memory. Of a note that is gone: both have to go.
    private struct Parts: OptionSet {
        let rawValue: Int
        static let body = Parts(rawValue: 1)
        static let state = Parts(rawValue: 2)
    }
    private struct Observer {
        weak var object: AnyObject?
        let handler: @MainActor (Change) -> Void
    }

    public let home: URL
    /// Files that look like notes and could not be read when the store was opened (N-12). They are not touched.
    public let unreadableFiles: [URL]
    /// Called once per run of failures, with the first error (N-11). `CopyError` when only a copy failed.
    /// Who adds an image or a file tells its `AttachmentError` here too.
    public var onError: ((Error) -> Void)?

    /// Dates earlier versions. Tests set it, so that none of them has to wait.
    var now: () -> Date = { Date() }
    /// Where unused images go, and texts of removed notes that another program wrote. Tests set it, so that none of them
    /// fills the user's Trash.
    var trash: @Sendable (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }

    private let files: NoteFiles
    private var entries: [UUID: Entry] = [:]
    private var observers: [Observer] = []
    private let unreadable: Set<UUID>
    private let hasReadEverything: Bool
    private let hasLoadedNotes: Bool
    /// Images that undo can bring back: added in this session, or in a text that was changed in this session.
    private var keptImages: Set<String> = []

    /// Not on disk, and not on the way there.
    private var pending: [UUID: Parts] = [:]
    /// On the way to disk. Empty when no write is running.
    private var writing: [UUID: Parts] = [:]
    /// Tells the result of the running write from one that `flush` has overtaken.
    private var writeNumber = 0
    private var saveTimer: Task<Void, Never>?
    /// Callers of `saveNow`.
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var isFailing = false
    /// The note as it was, while observers hear of a `stepReminder`.
    private(set) var steppedFrom: Note?
    /// Told apart from `isFailing`: a copy that failed must not hide that the text cannot be saved either.
    private var isCopyFailing = false

    /// Loads all notes. Throws `StoreError.inUse` when another process holds the folder (N-13).
    public init(home: URL) throws {
        self.home = home
        files = try NoteFiles(home: home)
        let loaded = try files.load()
        unreadable = loaded.unreadable
        unreadableFiles = loaded.unreadableFiles
        hasReadEverything = loaded.isComplete
        hasLoadedNotes = !loaded.notes.isEmpty
        for (note, markdown) in loaded.notes { entries[note.id] = Entry(note: note, body: .unread(markdown)) }
    }

    /// `STICKY_NOTE_HOME`, or `~/Library/Application Support/StickyNote`.
    public nonisolated static var defaultHome: URL {
        if let path = ProcessInfo.processInfo.environment["STICKY_NOTE_HOME"], !path.isEmpty {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        }
        return URL.applicationSupportDirectory.appendingPathComponent("StickyNote", isDirectory: true)
    }

    // MARK: Reading

    /// Not deleted, newest edit first.
    public var notes: [Note] {
        entries.values.map(\.note).filter { $0.deleted == nil }.sorted {
            ($0.modified, $0.created, $0.id.uuidString) > ($1.modified, $1.created, $1.id.uuidString)
        }
    }

    /// In Recently Deleted, newest deletion first.
    public var deletedNotes: [Note] {
        entries.values.map(\.note).filter { $0.deleted != nil }.sorted {
            ($0.deleted ?? .distantPast, $0.id.uuidString) > ($1.deleted ?? .distantPast, $1.id.uuidString)
        }
    }

    public subscript(id: UUID) -> Note? { entries[id]?.note }

    /// The text as it is held, for somebody who reads it on another thread. `nil` without a note.
    func source(of id: UUID) -> Body? { entries[id]?.body }

    /// For the daily copies: what is on the disk before anything that changes from now on is saved.
    func readFiles(unless folder: URL?, _ done: @escaping @Sendable (Result<NoteFiles.Bytes, any Error>) -> Void) { files.readAllBytes(unless: folder, done) }
    var attachmentsFolder: URL { files.attachments }

    /// There is a file for this note, and it could not be read when the store was opened.
    func isUnreadable(_ id: UUID) -> Bool { unreadable.contains(id) }

    /// Nobody ever wrote or put anything in it.
    func isUnused(_ id: UUID) -> Bool {
        body(of: id).isBlank && entries[id]?.note.picture == nil && files.revisions(of: id) { $0.isEmpty }
    }

    /// Also those in Recently Deleted, in no order.
    var allIDs: [UUID] { Array(entries.keys) }

    public func body(of id: UUID) -> RichText {
        switch entries[id]?.body {
        case nil: return RichText()
        case .read(let text): return text
        case .unread(let markdown):
            let text = Markdown.read(markdown)
            entries[id]?.body = .read(text)
            return text
        }
    }

    /// Every word of the query must occur; case and accents are ignored (also đ = d). Empty query: all.
    public func search(_ query: String, deleted: Bool = false, paper: Paper? = nil, order: NoteOrder = .edited) -> [Note] {
        let words = Self.folded(query).split(whereSeparator: \.isWhitespace)
        let notes = sorted((deleted ? deletedNotes : notes).filter { paper == nil || $0.paper == paper }, by: order)
        if words.isEmpty { return notes }
        return notes.filter { note in
            let text = entries[note.id]?.searchText ?? Self.folded(body(of: note.id).string)
            entries[note.id]?.searchText = text
            return words.allSatisfy { text.contains($0) }
        }
    }

    /// `notes` come newest edit first (deleted ones: newest deletion first), and stay so where the order says nothing.
    private func sorted(_ notes: [Note], by order: NoteOrder) -> [Note] {
        switch order {
        case .edited: return notes
        case .created: return notes.enumerated().sorted { ($1.element.created, $0.offset) < ($0.element.created, $1.offset) }.map(\.element)
        case .title:
            let titled = notes.enumerated().map { (offset: $0.offset, note: $0.element, title: ListEditing.title(of: body(of: $0.element.id).string)) }
            return titled.sorted { a, b in
                // Notes without words come last, not first.
                if a.title.isEmpty != b.title.isEmpty { return b.title.isEmpty }
                let result = a.title.localizedStandardCompare(b.title)
                return result == .orderedSame ? a.offset < b.offset : result == .orderedAscending
            }.map(\.note)
        }
    }

    private static func folded(_ text: String) -> String {
        // đ is a letter of its own in Unicode, not a d with an accent.
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "đ", with: "d")
    }

    /// Nothing would be lost with it: no text, image or picture now, none on disk, and none earlier.
    private func isWorthless(_ id: UUID) -> Bool {
        guard body(of: id).isBlank, entries[id]?.note.picture == nil else { return false }
        // The text may have gone a moment ago. Saving makes the copy; if that fails, we do not know enough to remove it.
        flush()
        return pending[id] == nil && files.isWorthless(id)
    }

    /// Newest first.
    public func revisions(of id: UUID) -> [Revision] { files.revisions(of: id) { $0.revisions() } }

    public func revisionBody(_ revision: Revision.ID, of id: UUID) -> RichText? {
        files.revisions(of: id) { $0.body(of: revision) }
    }

    // MARK: Changing

    /// Returns the note as stored. It has another id if that of `note` is taken.
    @discardableResult
    public func create(_ note: Note, body: RichText = RichText()) -> Note {
        var note = note
        if entries[note.id] != nil || unreadable.contains(note.id) {
            note = Note(
                created: note.created, modified: note.modified, paper: note.paper, layer: note.layer, frame: note.frame,
                isOpen: note.isOpen, isCollapsed: note.isCollapsed, isTranslucent: note.isTranslucent,
                isLocked: note.isLocked, picture: note.picture,
                fontSize: note.fontSize, pattern: note.pattern, app: note.app, deleted: note.deleted, reminder: note.reminder, snoozed: note.snoozed)
        }
        entries[note.id] = Entry(note: note, body: .read(body))
        changed(note.id, [.body, .state], .created(note.id))
        return note
    }

    /// Changes state. Does not touch `modified`. Does nothing if nothing changed.
    public func update(_ id: UUID, _ change: (inout Note) -> Void) {
        guard let old = entries[id]?.note else { return }
        var note = old
        change(&note)
        guard note != old, note.id == id else { return }
        entries[id]?.note = note
        changed(id, .state, .state(id))
    }

    /// A repeating reminder that got no answer goes on to its next time. Nobody chose that, so another Mac's answer counts more.
    public func stepReminder(of id: UUID, to due: Date) {
        steppedFrom = entries[id]?.note
        defer { steppedFrom = nil }
        update(id) {
            $0.reminder?.due = due
            $0.snoozed = nil
        }
    }

    /// Changes the text and sets `modified`. Does nothing if nothing changed.
    public func setBody(_ body: RichText, of id: UUID) { setBody(body, of: id, modified: Date()) }

    private func setBody(_ body: RichText, of id: UUID, modified: Date) {
        guard let note = entries[id]?.note else { return }
        let old = self.body(of: id)
        guard body != old else { return }
        keptImages.formUnion(old.attachments)
        entries[id] = Entry(note: note, body: .read(body))
        entries[id]?.note.modified = modified
        changed(id, [.body, .state], .body(id))
    }

    /// Saves the current text as a revision first, so this can be undone the same way. Observers get `.body`.
    /// If that is not possible, `onError` is told and the text stays as it is. The text of a locked note stays too.
    public func restoreRevision(_ revision: Revision.ID, of id: UUID) {
        guard let old = revisionBody(revision, of: id) else { return }
        replaceBody(old, of: id)
    }

    /// `setBody` for a text that comes from elsewhere: the current one is a revision first, whatever its age. False, with
    /// everything as it was, if that is not possible (`onError` is told) or the note is locked.
    @discardableResult
    public func replaceBody(_ new: RichText, of id: UUID) -> Bool {
        guard entries[id]?.note.isLocked == false else { return false }
        guard new != body(of: id) else { return true }
        guard keepCurrent(id) else { return false }
        setBody(new, of: id)
        return true
    }

    /// For a text that was written on another Mac at `modified` (F-41). Whoever wrote it had the present one before their eyes, so that
    /// is copied by the rules for any edit (ADR 0007), or many small edits there would push out the versions of this Mac. With
    /// `keepsAlways` that is not certain, and it is copied whatever the age of the last copy. A lock does not stop it: it guards
    /// against a slip of the hand, and this text was written where the note was not locked.
    func takeBody(_ new: RichText, modified: Date, keepsAlways: Bool, of id: UUID) -> Bool {
        guard entries[id] != nil else { return false }
        guard new != body(of: id) else { return true }
        if keepsAlways {
            guard keepCurrent(id) else { return false }
        } else {
            flush()
            // What is copied is the text on the disk.
            guard !hasUnsavedChanges else { return false }
            do { try files.keepText(of: id, before: new, now: now()) } catch {
                reportCopy(error)
                return false
            }
        }
        setBody(new, of: id, modified: modified)
        return true
    }

    /// Makes the current text a revision, whatever the age of the last one. False if that is not possible; `onError` is told.
    private func keepCurrent(_ id: UUID) -> Bool {
        let current = body(of: id)
        flush()
        do {
            if !current.isBlank {
                try files.revisions(of: id) { [now = now()] in try $0.keep(Data(Markdown.write(current).utf8), now: now) }
            }
            return true
        } catch {
            reportCopy(error)
            return false
        }
    }

    /// Closes the note. One without text or image goes to Recently Deleted if it has earlier versions, and is removed for
    /// good if not (F-08). With a reminder it is kept: it may be no more than "in one hour". So is one with a picture, or a locked one.
    public func close(_ id: UUID) {
        if body(of: id).isBlank, let note = entries[id]?.note, note.reminder == nil, note.picture == nil, !note.isLocked { delete(id) } else { update(id) { $0.isOpen = false } }
    }

    /// To Recently Deleted. A note that is empty and always was is removed for good.
    /// `now` is when it is deleted, by default the current time.
    public func delete(_ id: UUID, now: Date? = nil) {
        if isWorthless(id) { return remove(id) }
        // Saved after the deletion, our own text would look like an edit by somebody else to `removeExpired`.
        if pending[id, default: []].union(writing[id, default: []]).contains(.body) { flush() }
        let now = now ?? Date()
        update(id) {
            // Deleting it again does not give it another 30 days.
            $0.deleted = $0.deleted ?? now
            $0.isOpen = false
        }
    }

    /// Back from Recently Deleted, open unless it was closed when it was deleted by mistake.
    public func restore(_ id: UUID, isOpen: Bool = true) {
        guard entries[id]?.note.deleted != nil else { return }
        update(id) {
            $0.deleted = nil
            $0.isOpen = isOpen
        }
    }

    public func remove(_ id: UUID) {
        guard entries.removeValue(forKey: id) != nil else { return }
        changed(id, [], .removed(id))
    }

    /// Removes notes deleted more than 30 days ago, and moves images that no note uses to the Trash.
    public func removeExpired(now: Date = Date()) {
        for note in deletedNotes {
            guard let deleted = note.deleted, now.timeIntervalSince(deleted) > 30 * 86_400 else { continue }
            // Edited since by another program: somebody wants that text, so it gets another 30 days.
            // The state file cuts dates off after the millisecond.
            if let modified = files.bodyModified(note.id), modified > deleted + 0.001 {
                update(note.id) { $0.deleted = now }
            } else { remove(note.id) }
        }
        // An image goes only when the files on disk do not need it either: they are what a crash leaves behind.
        // A note we could not read may use any of them. Without any note, the folder with them is probably missing.
        flush()
        guard pending.isEmpty, hasReadEverything, hasLoadedNotes else { return }
        var used = keptImages
        var texts = ""
        for entry in entries.values {
            if let picture = entry.note.picture { texts += picture.lowercased() + "\n" }
            let text: String
            switch entry.body {
            case .unread(let markdown): text = markdown
            case .read(let body):
                used.formUnion(body.attachments)
                // The address of a link is not in the text.
                text = body.string + body.spans.compactMap(\.link).joined(separator: "\n")
            }
            // Also finds a link that our reader takes for plain text.
            if text.contains("attachments/") { texts += text.lowercased() + "\n" }
        }
        files.removeImages(where: { !used.contains($0) && !texts.contains($0.lowercased()) }, trash: trash)
    }

    private func changed(_ id: UUID, _ parts: Parts, _ change: Change) {
        pending[id, default: []].formUnion(parts)
        scheduleSave()
        observers.removeAll { $0.object == nil }
        for observer in observers where observer.object != nil { observer.handler(change) }
    }

    /// `observer` is held weakly.
    public func observe(_ observer: AnyObject, _ handler: @escaping @MainActor (Change) -> Void) {
        observers.append(Observer(object: observer, handler: handler))
    }

    // MARK: Saving

    /// Something is only in memory. After `flush()` it means that the disk did not take it.
    public var hasUnsavedChanges: Bool { !pending.isEmpty || !writing.isEmpty }

    /// Counts from the first change that is not saved, not from the last: steady typing must not put off saving.
    private func scheduleSave() {
        guard saveTimer == nil else { return }
        saveTimer = Task { [weak self] in
            // Fails only when cancelled, which the next line handles.
            try? await Task.sleep(for: .milliseconds(400), tolerance: .milliseconds(100))
            guard !Task.isCancelled, let self else { return }
            saveTimer = nil
            save()
        }
    }

    /// Saves now, and returns when that write has ended. The main thread goes on meanwhile, so there may be new changes after it.
    func saveNow() async {
        guard hasUnsavedChanges else { return }
        if writing.isEmpty {
            saveTimer?.cancel()
            saveTimer = nil
            save()
        }
        await withCheckedContinuation { waiting.append($0) }
    }

    private func save() {
        // The disk is slow. One write at a time, so that its result is about what is in `writing`.
        guard writing.isEmpty else { return scheduleSave() }
        guard !pending.isEmpty else { return }
        writing = pending
        pending = [:]
        writeNumber += 1
        files.perform(jobs(for: writing)) { [weak self, writeNumber] failures in
            guard let self else { return }
            guard self.writeNumber == writeNumber else {
                // `flush` wrote the rest again, but it found the new text on disk and had nothing to copy.
                if let failure = failures.first(where: \.copy) { reportCopy(failure.error) }
                return
            }
            writing = [:]
            finish(failures)
        }
    }

    /// Returns when everything is on disk.
    /// If that is not possible, the changes stay in memory, `onError` is told, and the next change or flush tries again.
    public func flush() {
        saveTimer?.cancel()
        saveTimer = nil
        // A write may be running and its result is not known yet, so do it again: this one waits for it.
        pending.merge(writing) { $0.union($1) }
        writing = [:]
        writeNumber += 1
        guard !pending.isEmpty else { return }
        let jobs = jobs(for: pending)
        pending = [:]
        finish(files.performNow(jobs))
    }

    private func jobs(for changes: [UUID: Parts]) -> [NoteFiles.Job] {
        let now = now()
        return changes.map { [trash] id, parts in
            guard let note = entries[id]?.note else { return .remove(id, trash: trash) }
            return .write(id, body: parts.contains(.body) ? body(of: id) : nil, state: parts.contains(.state) ? note : nil, now: now)
        }
    }

    private func finish(_ failures: [NoteFiles.Failure]) {
        defer {
            waiting.forEach { $0.resume() }
            waiting = []
        }
        for failure in failures where !failure.copy {
            var parts: Parts = []
            if failure.body { parts.insert(.body) }
            if failure.state { parts.insert(.state) }
            pending[failure.id, default: []].formUnion(parts)
        }
        if !failures.contains(where: \.copy) { isCopyFailing = false }
        if let unsaved = failures.first(where: { !$0.copy }) {
            if !isFailing {
                isFailing = true
                onError?(unsaved.error)
            }
        } else { isFailing = false }
        // Where the new text could not be saved either, the old one is still in its file.
        let unsavedBodies = Set(failures.filter(\.body).map(\.id))
        if let copy = failures.first(where: { $0.copy && !unsavedBodies.contains($0.id) }) { reportCopy(copy.error) }
    }

    private func reportCopy(_ error: any Error) {
        guard !isCopyFailing else { return }
        isCopyFailing = true
        onError?(CopyError(underlying: error))
    }

    // MARK: Images and export

    /// Stores PNG data, returns the file name for `RichText.Span.image`.
    public func addImage(_ png: Data) throws -> String {
        let name = UUID().uuidString + ".png"
        do { try files.addImage(png, name: name) } catch { throw AttachmentError(underlying: error) }
        keptImages.insert(name)
        return name
    }

    /// Copies a PDF or a recording to the attachments and returns its name there. `nil` for other kinds of files.
    public func addFile(_ source: URL) throws -> String? {
        let type = source.pathExtension.lowercased()
        // What a link leads to, and only a file: a "PDF" that is an app in disguise would start with a click.
        let source = source.resolvingSymlinksInPath()
        guard Markdown.fileTypes.contains(type),
              (try? source.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { return nil }
        let name = UUID().uuidString + "." + type
        do { try files.addFile(source, name: name) } catch { throw AttachmentError(underlying: error) }
        keptImages.insert(name)
        return name
    }

    /// Copies an image or a file under the name that notes know it by (F-41). One that is there already stays as it is.
    func adoptAttachment(_ source: URL, name: String) throws {
        guard Markdown.isAttachmentName(name) else { throw CocoaError(.fileWriteInvalidFileName) }
        try files.adoptFile(source, name: name)
        keptImages.insert(name)
    }

    public func imageURL(_ name: String) -> URL {
        // The name comes from a file anyone can edit: it must not lead out of the folder.
        files.attachments.appendingPathComponent((name as NSString).lastPathComponent)
    }

    /// One Markdown file per note, named after its title, with images beside them. Returns the number of notes.
    /// Images are in `attachments/` in the same folder. Files that are already there are never replaced.
    /// An image that cannot be copied is reported after all texts are written.
    public func export(to folder: URL, includingDeleted: Bool = false) throws -> Int {
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let images = folder.appendingPathComponent("attachments", isDirectory: true)
        let notes = notes + (includingDeleted ? deletedNotes : [])
        var imageError: (any Error)?
        // All names first, because a link names the file of another note.
        var files: [UUID: String] = [:]
        // Nothing empty stays behind when a text cannot be written.
        var unwritten: Set<String> = []
        defer { for name in unwritten { try? manager.removeItem(at: folder.appendingPathComponent(name)) } }
        for note in notes {
            let title = Self.fileName(ListEditing.title(of: body(of: note.id).string))
            var name = title + ".md", number = 2
            while manager.fileExists(atPath: folder.appendingPathComponent(name).path) {
                name = "\(title) \(number).md"
                number += 1
            }
            // Made at once, so that the disk decides which names are the same: case, accents, ß and ss.
            try Data().write(to: folder.appendingPathComponent(name), options: .withoutOverwriting)
            unwritten.insert(name)
            files[note.id] = name
        }
        for note in notes {
            var body = body(of: note.id)
            body.spans = body.spans.map { span in
                var span = span
                // One that is not exported leaves its words.
                if let id = span.link.flatMap(Markdown.noteID) { span.link = files[id].map(Self.address(ofFile:)) }
                return span
            }
            for name in body.attachments {
                let copy = images.appendingPathComponent((name as NSString).lastPathComponent)
                // A missing image must not keep the text from being exported.
                guard manager.fileExists(atPath: imageURL(name).path), !manager.fileExists(atPath: copy.path) else { continue }
                do {
                    try manager.createDirectory(at: images, withIntermediateDirectories: true)
                    try manager.copyItem(at: imageURL(name), to: copy)
                } catch { imageError = imageError ?? error }
            }
            // The writer escapes brackets in text, so these are found only in links.
            let markdown = Markdown.write(body)
                .replacingOccurrences(of: "](../attachments/", with: "](attachments/")
                .replacingOccurrences(of: "](<../attachments/", with: "](<attachments/")

            let file = folder.appendingPathComponent(files[note.id]!)
            try Data(markdown.utf8).write(to: file, options: .atomic)
            unwritten.remove(files[note.id]!)
        }
        if let imageError { throw imageError }
        return notes.count
    }

    /// As a link writes the name of a file: in a web address some characters have another meaning.
    private static func address(ofFile name: String) -> String {
        name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: ":()"))) ?? name
    }

    private static func fileName(_ title: String) -> String {
        let unsafe = CharacterSet(charactersIn: "/:\\\u{FFFC}").union(.controlCharacters).union(.newlines)
        var name = String(String.UnicodeScalarView(title.unicodeScalars.filter { !unsafe.contains($0) }))
        // A leading dot would hide the file.
        name = String(name.drop { $0 == "." || $0.isWhitespace })
        // A name may have 255 bytes; this leaves room for a number and the extension.
        while name.utf8.count > 200 { name.removeLast() }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Note" : name
    }
}
