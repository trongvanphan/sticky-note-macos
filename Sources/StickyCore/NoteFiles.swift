import Foundation

/// The files of context/04-data/note-format.md. Everything that changes a note's files happens on one serial queue, in the
/// order it was asked for. Holds no note: `NoteStore` decides what has to be written and what to do after a failure.
final class NoteFiles: Sendable {
    /// What a note's files should become.
    enum Job: Sendable {
        /// `nil` parts did not change and are not written.
        /// `now` dates the copy of the text that is replaced (ADR 0007).
        case write(UUID, body: RichText?, state: Note?, now: Date)
        /// `trash` gets the body when it is not the one we last read or wrote.
        case remove(UUID, trash: @Sendable (URL) throws -> Void)
    }
    /// What is not on disk, and why.
    struct Failure: Sendable {
        var id: UUID
        var body = false
        var state = false
        /// The text that was replaced has no copy. Nothing is left to write again.
        var copy = false
        var error: any Error
    }
    struct Loaded {
        var notes: [(note: Note, markdown: String)] = []
        /// Ids of files that could not be read. They stay as they are, so nothing may be written under these ids.
        var unreadable: Set<UUID> = []
        /// All files that are not shown as notes although their name says that they are one.
        var unreadableFiles: [URL] = []
        /// Some file was not read, so we do not know which images it uses.
        var isComplete = true
    }

    let notes: URL
    let attachments: URL
    private let revisions: URL
    private let lock: FolderLock
    private let queue = DispatchQueue(label: "StickyNote.files", qos: .userInitiated)
    /// Used only on `queue`.
    nonisolated(unsafe) private var histories: [UUID: BodyHistory] = [:]

    init(home: URL) throws {
        notes = home.appendingPathComponent("notes", isDirectory: true)
        attachments = home.appendingPathComponent("attachments", isDirectory: true)
        revisions = home.appendingPathComponent("revisions", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        lock = try FolderLock(home.appendingPathComponent("lock"))
        try createFolders()
    }

    private func createFolders() throws {
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
    }

    // MARK: Reading

    /// Reads every note. A file that cannot be read is left alone and does not stop the others (N-12).
    func load() throws -> Loaded { try queue.sync { try readAll() } }

    private func readAll() throws -> Loaded {
        var loaded = Loaded()
        for file in try FileManager.default.contentsOfDirectory(at: notes, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        where file.pathExtension.lowercased() == "md" {
            // Our own names are always in this exact form.
            let known = UUID(uuidString: file.deletingPathExtension().lastPathComponent)
                .flatMap { file.lastPathComponent == "\($0.uuidString).md" ? $0 : nil }
            do {
                let data = try Data(contentsOf: file)
                guard let markdown = Self.text(in: data) else { throw CocoaError(.fileReadInapplicableStringEncoding) }
                let id = known ?? UUID()
                let dates = try FileManager.default.attributesOfItem(atPath: file.path)
                // A `.md` with another name was put here by a person. It becomes a note by being renamed: its bytes stay
                // the same, it exists exactly once at every moment, and the next launch finds an ordinary note.
                // (Reading it under its own name would need a second place that remembers the id.) If renaming
                // fails, the file is left for the next launch and not shown, or edits to it would have nowhere to go.
                if known == nil { try FileManager.default.moveItem(at: file, to: url(id, "md")) }

                let modified = dates[.modificationDate] as? Date ?? Date()
                let fallback = Note(id: id, created: dates[.creationDate] as? Date ?? modified, modified: modified)
                // No state, or state that cannot be read, is the same: the body counts, the rest has defaults.
                var state: Data?
                do {
                    state = try Data(contentsOf: url(id, "json"))
                    // Damaged or, below, not to be opened: it may have named a picture, which must not go to the Trash as unused.
                    if let state, (try? JSONSerialization.jsonObject(with: state)) as? [String: Any] == nil { loaded.isComplete = false }
                } catch CocoaError.fileReadNoSuchFile {} catch { loaded.isComplete = false }
                histories[id] = BodyHistory(read: data)
                loaded.notes.append((state.map { Note(stateFile: $0, fallback: fallback) } ?? fallback, markdown))
            } catch {
                loaded.isComplete = false
                if let known { loaded.unreadable.insert(known) }
                // A folder is nobody's note. If the disk does not even say what this is, the user should know.
                if (try? file.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory != true { loaded.unreadableFiles.append(file) }
            }
        }
        return loaded
    }

    /// Texts and states by file name, and the names of those that could not be read.
    struct Bytes: Sendable { var files: [String: Data] = [:], unreadable: [String] = [] }

    /// What is on the disk after all jobs that were asked for before; nothing if `folder` is there. Does not wait.
    func readAllBytes(unless folder: URL? = nil, _ done: @escaping @Sendable (Result<Bytes, any Error>) -> Void) {
        queue.async { [notes] in
            done(Result {
                var bytes = Bytes()
                if let folder, FileManager.default.fileExists(atPath: folder.path) { return bytes }
                for name in try FileManager.default.contentsOfDirectory(atPath: notes.path)
                where !name.hasPrefix(".") && (name.hasSuffix(".md") || name.hasSuffix(".json")) {
                    // One that cannot be read does not keep the others from being copied.
                    do { bytes.files[name] = try Data(contentsOf: notes.appendingPathComponent(name)) } catch {
                        // A folder with such a name is nobody's note, and one that went meanwhile is no loss.
                        var isFolder: ObjCBool = false
                        if FileManager.default.fileExists(atPath: notes.appendingPathComponent(name).path, isDirectory: &isFolder), !isFolder.boolValue {
                            bytes.unreadable.append(name)
                        }
                    }
                }
                return bytes
            })
        }
    }

    static func text(of file: URL) throws -> String {
        guard let text = text(in: try Data(contentsOf: file)) else {
            throw CocoaError(.fileReadInapplicableStringEncoding, userInfo: [NSURLErrorKey: file])
        }
        return text
    }

    /// UTF-8, or UTF-16 with a byte order mark. `nil` for anything else: a wrong guess would be saved as the text.
    static func text(in data: Data) -> String? {
        guard var text = String(data: data, encoding: .utf8) ?? utf16(data) else { return nil }
        // Some editors begin a file with this invisible character.
        if text.unicodeScalars.first == "\u{FEFF}" { text.unicodeScalars.removeFirst() }
        return text
    }

    private static func utf16(_ data: Data) -> String? {
        let isBig = data.starts(with: [0xFE, 0xFF])
        guard isBig || data.starts(with: [0xFF, 0xFE]), data.count.isMultiple(of: 2) else { return nil }
        let bytes = [UInt8](data)
        let units = stride(from: 2, to: bytes.count, by: 2).map { index in
            UInt16(bytes[isBig ? index : index + 1]) << 8 | UInt16(bytes[isBig ? index + 1 : index])
        }
        let text = String(decoding: units, as: UTF16.self)
        // Decoding repairs what is broken; then it is not the text that is in the file. A zero means UTF-32 or no text.
        return !units.contains(0) && text.utf16.elementsEqual(units) ? text : nil
    }

    /// Earlier versions of one note. `action` runs after all jobs that were asked for before.
    func revisions<T>(of id: UUID, _ action: (RevisionFolder) throws -> T) rethrows -> T {
        try queue.sync { try action(revisionFolder(id)) }
    }

    /// Copies the text on disk if the rules of ADR 0007 ask for it before `body` replaces it. Unlike the same step in `run`, it can
    /// still stop the change.
    func keepText(of id: UUID, before body: RichText, now: Date) throws {
        try queue.sync { try revisionFolder(id).keepText(of: url(id, "md"), before: body, history: &histories[id, default: .init()], now: now) }
    }

    private func revisionFolder(_ id: UUID) -> RevisionFolder {
        RevisionFolder(url: revisions.appendingPathComponent(id.uuidString, isDirectory: true))
    }

    /// Neither the body on disk nor an earlier version has anything a person wrote, and no text went without a copy.
    /// What cannot be read may have something.
    func isWorthless(_ id: UUID) -> Bool {
        queue.sync {
            guard histories[id]?.hasLostText != true, revisionFolder(id).isEmpty else { return false }
            do {
                return try Markdown.read(Self.text(of: url(id, "md"))).isBlank
            } catch CocoaError.fileReadNoSuchFile { return true } catch { return false }
        }
    }

    /// When the body on disk was last written, by anyone. `nil` when there is none.
    func bodyModified(_ id: UUID) -> Date? {
        // If the disk does not say it, removing the body fails too and is reported.
        queue.sync { try? FileManager.default.attributesOfItem(atPath: url(id, "md").path)[.modificationDate] as? Date }
    }

    /// The Markdown of every earlier version, also of a note that is not there now: somebody may bring it back.
    private func revisionTexts() throws -> [String] {
        let folders: [String]
        do { folders = try FileManager.default.contentsOfDirectory(atPath: revisions.path) } catch CocoaError.fileReadNoSuchFile { return [] }
        return try folders.compactMap(UUID.init).flatMap { try revisionFolder($0).texts() }
    }

    // MARK: Writing

    /// Does the jobs in the background. `completion` gets what failed.
    func perform(_ jobs: [Job], completion: @escaping @MainActor @Sendable ([Failure]) -> Void) {
        queue.async {
            let failures = self.run(jobs)
            Task { @MainActor in completion(failures) }
        }
    }

    /// Does the jobs after all earlier ones and returns when they are done.
    func performNow(_ jobs: [Job]) -> [Failure] {
        queue.sync { run(jobs) }
    }

    func addImage(_ png: Data, name: String) throws {
        try queue.sync {
            try createFolders()
            try png.write(to: attachments.appendingPathComponent(name), options: .atomic)
        }
    }

    /// A copy costs no space where the disk can clone.
    func addFile(_ source: URL, name: String) throws {
        try queue.sync {
            try createFolders()
            try FileManager.default.copyItem(at: source, to: attachments.appendingPathComponent(name))
        }
    }

    /// The same under a name that notes use already: it is there whole or not at all, and one that is there stays.
    func adoptFile(_ source: URL, name: String) throws {
        try queue.sync {
            try createFolders()
            let target = attachments.appendingPathComponent(name)
            guard !FileManager.default.fileExists(atPath: target.path) else { return }
            let half = attachments.appendingPathComponent("." + UUID().uuidString)
            // A leftover has no name of ours and harms nobody.
            defer { try? FileManager.default.removeItem(at: half) }
            try FileManager.default.copyItem(at: source, to: half)
            try FileManager.default.moveItem(at: half, to: target)
        }
    }

    /// Hands the images and files we made that neither the caller nor an earlier version uses to `trash`. Other files in the folder
    /// are not ours to remove.
    func removeImages(where isUnused: (String) -> Bool, trash: (URL) throws -> Void) {
        queue.sync {
            // Failing here loses nothing: the images stay and the next launch tries again.
            var unused = ((try? FileManager.default.contentsOfDirectory(atPath: attachments.path)) ?? []).filter {
                ($0.hasSuffix(".png") && UUID(uuidString: String($0.dropLast(4))) != nil || Markdown.isFileName($0)) && isUnused($0)
            }
            // Earlier versions are read only when there is something to decide. One that cannot be read may use any image.
            guard !unused.isEmpty, let texts = try? revisionTexts() else { return }
            for text in texts where text.contains("attachments/") {
                let text = text.lowercased()
                unused.removeAll { text.contains($0.lowercased()) }
            }
            for name in unused {
                try? trash(attachments.appendingPathComponent(name))
            }
        }
    }

    private func run(_ jobs: [Job]) -> [Failure] {
        // Someone may have removed the folder while the app runs. If this fails, so do the writes, which report it.
        try? createFolders()
        var failures: [Failure] = []
        for job in jobs {
            switch job {
            case .write(let id, let body, let state, let now):
                // One after the other, each on its own: they hold independent facts (ADR 0002).
                if let body {
                    // The new text is worth more than a copy of the old one: failing here does not stop it.
                    do {
                        try revisionFolder(id).keepText(of: url(id, "md"), before: body, history: &histories[id, default: .init()], now: now)
                    } catch {
                        histories[id]?.hasLostText = true
                        failures.append(Failure(id: id, copy: true, error: error))
                    }
                    do {
                        let data = Data(Markdown.write(body).utf8)
                        try data.write(to: url(id, "md"), options: .atomic)
                        histories[id, default: .init()].wrote(data, text: body.string)
                    } catch {
                        failures.append(Failure(id: id, body: true, error: error))
                    }
                }
                if let state {
                    do { try state.stateFile().write(to: url(id, "json"), options: .atomic) } catch {
                        failures.append(Failure(id: id, state: true, error: error))
                    }
                }
            case .remove(let id, let trash):
                // The body first: if it cannot go, the note comes back, and then with its versions and state.
                do {
                    try removeBody(id, trash: trash)
                    histories[id] = nil
                    try revisionFolder(id).remove()
                    try remove(url(id, "json"))
                } catch {
                    failures.append(Failure(id: id, error: error))
                }
            }
        }
        return failures
    }

    /// A text that somebody else wrote was never seen here, so it can be taken back from the Trash.
    private func removeBody(_ id: UUID, trash: (URL) throws -> Void) throws {
        let file = url(id, "md")
        do {
            let data = try Data(contentsOf: file)
            if histories[id, default: .init()].isForeign(data) { try trash(file) } else { try remove(file) }
        } catch CocoaError.fileReadNoSuchFile {}
    }

    private func remove(_ file: URL) throws {
        do { try FileManager.default.removeItem(at: file) } catch CocoaError.fileNoSuchFile {}
    }

    private func url(_ id: UUID, _ type: String) -> URL {
        notes.appendingPathComponent("\(id.uuidString).\(type)")
    }
}

/// Holds the folder for this process until it is released (N-13). The system lets go of it after a crash too.
private final class FolderLock: Sendable {
    private let descriptor: Int32

    init(_ file: URL) throws {
        descriptor = open(file.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o644)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            // All properties are set, so `deinit` closes the file.
            throw errno == EWOULDBLOCK ? NoteStore.StoreError.inUse : POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    deinit { if descriptor >= 0 { close(descriptor) } }
}

// MARK: The state file

/// Read field by field, so that one bad value costs only itself.
extension Note {
    /// A field that is missing or makes no sense has the value of `fallback`, whose id always counts: it is the file name.
    init(stateFile data: Data, fallback: Note) {
        self = fallback
        // Not JSON: nothing to read, and the body is what matters.
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        func date(_ key: String) -> Date? {
            (json[key] as? String).flatMap(Date.init(stateText:))
        }
        created = date("created") ?? created
        modified = date("modified") ?? modified
        deleted = date("deleted")
        paper = (json["paper"] as? String).flatMap(Paper.init) ?? paper
        layer = (json["layer"] as? String).flatMap(Layer.init) ?? layer
        isOpen = json["isOpen"] as? Bool ?? isOpen
        isCollapsed = json["isCollapsed"] as? Bool ?? isCollapsed
        isTranslucent = json["isTranslucent"] as? Bool ?? isTranslucent
        isLocked = json["isLocked"] as? Bool ?? isLocked
        picture = (json["picture"] as? String).flatMap { Markdown.isAttachmentName($0) ? $0 : nil }
        pattern = (json["pattern"] as? String).flatMap(PaperPattern.init)
        app = (json["app"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        if let size = json["fontSize"] as? Double {
            fontSize = min(max(size, Self.fontSizes.lowerBound), Self.fontSizes.upperBound)
        }
        if let numbers = json["frame"] as? [String: Any],
           let x = numbers["x"] as? Double, let y = numbers["y"] as? Double,
           let width = numbers["width"] as? Double, let height = numbers["height"] as? Double {
            let stored = CGRect(x: x, y: y, width: width, height: height)
            if stored.isUsable { frame = stored }
        }
        // A reminder that makes no sense reads as none, like any other field.
        reminder = (json["reminder"] as? [String: Any]).flatMap { fields in
            (try? JSONSerialization.data(withJSONObject: fields)).flatMap { try? JSONDecoder().decode(Reminder.self, from: $0) }
        }
        snoozed = reminder == nil ? nil : date("snoozed")
    }

    func stateFile() throws -> Data {
        // JSON has no infinity, and JSONSerialization would stop the app for one.
        let frame = frame.isUsable ? frame : CGRect(origin: .zero, size: Self.defaultSize)
        var json: [String: Any] = [
            "version": 3, "id": id.uuidString, "created": created.stateText,
            "modified": modified.stateText, "paper": paper.rawValue, "layer": layer.rawValue,
            "frame": [
                "x": Double(frame.origin.x), "y": Double(frame.origin.y),
                "width": Double(frame.size.width), "height": Double(frame.size.height),
            ],
            "isOpen": isOpen, "isCollapsed": isCollapsed, "isTranslucent": isTranslucent,
            "fontSize": fontSize.isFinite ? Double(fontSize) : Double(Self.defaultFontSize),
            "deleted": deleted.map { $0.stateText } ?? NSNull(),
        ]
        if isLocked { json["isLocked"] = true }
        json["picture"] = picture
        json["pattern"] = pattern?.rawValue
        json["app"] = app
        if let reminder {
            json["reminder"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(reminder))
            json["snoozed"] = snoozed?.stateText
        }
        return try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
    }
}

private extension CGRect {
    var isUsable: Bool {
        origin.x.isFinite && origin.y.isFinite && size.width.isFinite && size.height.isFinite
            && size.width > 0 && size.height > 0
    }
}
