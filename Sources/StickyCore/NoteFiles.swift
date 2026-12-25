import Foundation

/// The files of context/04-data/note-format.md. Everything that changes a note's files happens on one serial queue, in the
/// order it was asked for. Holds no note: `NoteStore` decides what has to be written and what to do after a failure.
final class NoteFiles: Sendable {
    /// What a note's files should become.
    enum Job: Sendable {
        /// `nil` parts did not change and are not written.
        case write(UUID, body: RichText?, state: Note?)
        case remove(UUID)
    }
    /// What is not on disk, and why.
    struct Failure: Sendable {
        var id: UUID
        var body = false
        var state = false
        var error: any Error
    }
    struct Loaded {
        var notes: [(note: Note, markdown: String)] = []
        /// Ids of files that could not be read. They stay as they are, so nothing may be written under these ids.
        var unreadable: Set<UUID> = []
        /// Some file was not read, so we do not know which images it uses.
        var isComplete = true
    }

    let notes: URL
    let attachments: URL
    private let lock: FolderLock
    private let queue = DispatchQueue(label: "StickyNote.files", qos: .userInitiated)

    init(home: URL) throws {
        notes = home.appendingPathComponent("notes", isDirectory: true)
        attachments = home.appendingPathComponent("attachments", isDirectory: true)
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
    func load() throws -> Loaded {
        var loaded = Loaded()
        for file in try FileManager.default.contentsOfDirectory(at: notes, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        where file.pathExtension.lowercased() == "md" {
            // Our own names are always in this exact form.
            let known = UUID(uuidString: file.deletingPathExtension().lastPathComponent)
                .flatMap { file.lastPathComponent == "\($0.uuidString).md" ? $0 : nil }
            do {
                var markdown = try Self.text(of: file)
                // Written by another editor: our own files have neither.
                if markdown.utf8.contains(13) { markdown = markdown.replacingOccurrences(of: "\r\n", with: "\n") }
                if markdown.unicodeScalars.first == "\u{FEFF}" { markdown.unicodeScalars.removeFirst() }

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
                let state = try? Data(contentsOf: url(id, "json"))
                loaded.notes.append((state.map { Note(stateFile: $0, fallback: fallback) } ?? fallback, markdown))
            } catch {
                loaded.isComplete = false
                if let known { loaded.unreadable.insert(known) }
            }
        }
        return loaded
    }

    private static func text(of file: URL) throws -> String {
        guard let text = String(data: try Data(contentsOf: file), encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding, userInfo: [NSURLErrorKey: file])
        }
        return text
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

    /// Removes the images we made that are not in use. Other files in the folder are not ours to remove.
    func removeImages(where isUnused: (String) -> Bool) {
        queue.sync {
            // Failing here loses nothing: the images stay and the next launch tries again.
            for name in (try? FileManager.default.contentsOfDirectory(atPath: attachments.path)) ?? []
            where name.hasSuffix(".png") && UUID(uuidString: String(name.dropLast(4))) != nil && isUnused(name) {
                try? FileManager.default.removeItem(at: attachments.appendingPathComponent(name))
            }
        }
    }

    private func run(_ jobs: [Job]) -> [Failure] {
        // Someone may have removed the folder while the app runs. If this fails, so do the writes, which report it.
        try? createFolders()
        var failures: [Failure] = []
        for job in jobs {
            switch job {
            case .write(let id, let body, let state):
                // One after the other, each on its own: they hold independent facts (ADR 0002).
                if let body {
                    do { try Data(Markdown.write(body).utf8).write(to: url(id, "md"), options: .atomic) } catch {
                        failures.append(Failure(id: id, body: true, error: error))
                    }
                }
                if let state {
                    do { try state.stateFile().write(to: url(id, "json"), options: .atomic) } catch {
                        failures.append(Failure(id: id, state: true, error: error))
                    }
                }
            case .remove(let id):
                // The body first: state without a body is not a note, a body without state would come back as one.
                do { try remove(url(id, "md")); try remove(url(id, "json")) } catch {
                    failures.append(Failure(id: id, error: error))
                }
            }
        }
        return failures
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
    private static let dateFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    /// A field that is missing or makes no sense has the value of `fallback`, whose id always counts: it is the file name.
    init(stateFile data: Data, fallback: Note) {
        self = fallback
        // Not JSON: nothing to read, and the body is what matters.
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        func date(_ key: String) -> Date? {
            guard let text = json[key] as? String else { return nil }
            return (try? Self.dateFormat.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text))
        }
        created = date("created") ?? created
        modified = date("modified") ?? modified
        deleted = date("deleted")
        paper = (json["paper"] as? String).flatMap(Paper.init) ?? paper
        layer = (json["layer"] as? String).flatMap(Layer.init) ?? layer
        isOpen = json["isOpen"] as? Bool ?? isOpen
        isCollapsed = json["isCollapsed"] as? Bool ?? isCollapsed
        isTranslucent = json["isTranslucent"] as? Bool ?? isTranslucent
        if let size = json["fontSize"] as? Double {
            fontSize = min(max(size, Self.fontSizes.lowerBound), Self.fontSizes.upperBound)
        }
        if let numbers = json["frame"] as? [String: Any],
           let x = numbers["x"] as? Double, let y = numbers["y"] as? Double,
           let width = numbers["width"] as? Double, let height = numbers["height"] as? Double {
            let stored = CGRect(x: x, y: y, width: width, height: height)
            if stored.isUsable { frame = stored }
        }
    }

    func stateFile() throws -> Data {
        // JSON has no infinity, and JSONSerialization would stop the app for one.
        let frame = frame.isUsable ? frame : CGRect(origin: .zero, size: Self.defaultSize)
        let json: [String: Any] = [
            "version": 1, "id": id.uuidString, "created": created.formatted(Self.dateFormat),
            "modified": modified.formatted(Self.dateFormat), "paper": paper.rawValue, "layer": layer.rawValue,
            "frame": [
                "x": Double(frame.origin.x), "y": Double(frame.origin.y),
                "width": Double(frame.size.width), "height": Double(frame.size.height),
            ],
            "isOpen": isOpen, "isCollapsed": isCollapsed, "isTranslucent": isTranslucent,
            "fontSize": fontSize.isFinite ? Double(fontSize) : Double(Self.defaultFontSize),
            "deleted": deleted.map { $0.formatted(Self.dateFormat) } ?? NSNull(),
        ]
        return try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
    }
}

private extension CGRect {
    var isUsable: Bool {
        origin.x.isFinite && origin.y.isFinite && size.width.isFinite && size.height.isFinite
            && size.width > 0 && size.height > 0
    }
}
