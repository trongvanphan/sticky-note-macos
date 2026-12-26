import Foundation

/// The files in the folder that the user chose, and `sync.json`. Everything runs on a queue of its own: a service may first have to
/// fetch a file, and that can take as long as the network does.
actor SyncFolder {
    typealias There = SyncJudge.There

    enum Failure: Error { case folderMissing }
    /// SHA-256 of both files as they were judged.
    struct Seal: Equatable, Sendable { var text: String?, state: String? }
    struct Found: Equatable, Sendable {
        var there = There.missing
        var seal = Seal()
    }
    struct Contents: Sendable {
        var notes: [UUID: Found] = [:]
        var attachments: Set<String> = []
    }

    static let name = "Sticky Notes"
    let url: URL
    private let notes: URL
    private let attachments: URL
    /// Without it, only for tests, which are many and have no service beside them.
    private let coordinates: Bool
    private let queue = DispatchSerialQueue(label: "StickyNote.sync", qos: .utility)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    /// Size and date of both files when they were read. A pass reads only what changed.
    // shortcut: held in memory, so each launch reads every note there once, and a service may have to fetch those it took off the
    // disk. Keep it in sync.json if that turns out to be slow.
    private var cache: [UUID: (stamps: [FileStamp?], found: Found)] = [:]
    private struct FileStamp: Equatable { var size: Int?, modified: Date? }

    init(chosen: URL, coordinates: Bool = true) {
        url = chosen.appendingPathComponent(Self.name, isDirectory: true)
        notes = url.appendingPathComponent("notes", isDirectory: true)
        attachments = url.appendingPathComponent("attachments", isDirectory: true)
        self.coordinates = coordinates
    }

    /// Returns when what was asked for before is done, or after `seconds`.
    nonisolated func wait(atMost seconds: Double) {
        let done = DispatchSemaphore(value: 0)
        queue.async { done.signal() }
        _ = done.wait(timeout: .now() + seconds)
    }

    // MARK: Reading

    /// Throws `folderMissing` when it is not there: that says nothing about the notes in it.
    func scan() throws -> Contents {
        try check()
        var contents = Contents()
        var stamps: [UUID: [FileStamp?]] = [:]
        for file in try list(notes) {
            let isState = file.pathExtension == "json"
            // Only names that are exactly ours. A service may add others beside them.
            guard isState || file.pathExtension == "md", let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                  file.lastPathComponent == "\(id.uuidString).\(file.pathExtension)" else { continue }
            let values = try? file.resourceValues(forKeys: Self.keys)
            stamps[id, default: [nil, nil]][isState ? 1 : 0] = FileStamp(size: values?.fileSize, modified: values?.contentModificationDate)
        }
        cache = cache.filter { stamps[$0.key] != nil }
        for (id, stamps) in stamps {
            if let known = cache[id], known.stamps == stamps, !stamps.contains(FileStamp()) {
                contents.notes[id] = known.found
            } else {
                let found = read(id)
                contents.notes[id] = found
                // What could not be read may be readable next time without looking any different.
                cache[id] = found.there == .unreadable ? nil : (stamps, found)
            }
        }
        contents.attachments = Set(try list(attachments).filter { Self.size(of: $0) != nil }.map(\.lastPathComponent))
        return contents
    }

    /// Of a file, not of something that a link leads to: the folder comes from elsewhere, and a link in it could lead to any file here.
    private static func size(of file: URL) -> Int? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: file.path), attributes[.type] as? FileAttributeType == .typeRegular
        else { return nil }
        return attributes[.size] as? Int
    }
    /// No note is near that. A damaged file must not fill the memory.
    private static let sizeLimit = 20_000_000

    private static let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]

    private func check() throws {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder), isFolder.boolValue else { throw Failure.folderMissing }
    }

    /// Empty when the folder is not there. Any other error is one: it must not look like missing notes.
    private func list(_ folder: URL) throws -> [URL] {
        do {
            return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(Self.keys), options: .skipsHiddenFiles)
        } catch CocoaError.fileReadNoSuchFile { return [] }
    }

    private func read(_ id: UUID) -> Found {
        do {
            let text = try data(file(id, "md")), state = try data(file(id, "json"))
            let seal = Seal(text: text.map(sha256), state: state.map(sha256))
            var found: (text: SyncJudge.Text?, state: SyncRecord?)
            if let text, let sha = seal.text {
                guard let markdown = NoteFiles.text(in: text) else { return Found(there: .unreadable, seal: seal) }
                let body = Markdown.read(markdown)
                found.text = .init(sha: sha, asHere: sha256(Markdown.write(body)), body: body, attachments: body.attachments)
            }
            if let state {
                guard let record = SyncRecord(file: state) else { return Found(there: .unreadable, seal: seal) }
                found.state = record
            }
            return Found(there: .files(text: found.text, state: found.state), seal: seal)
        } catch { return Found(there: .unreadable) }
    }

    /// `nil` when there is no such file.
    private func data(_ file: URL) throws -> Data? {
        do {
            return try coordinate(reading: file) {
                // Asks for the item itself, so a link is there and is refused, and a missing file throws as always.
                _ = try FileManager.default.attributesOfItem(atPath: $0.path)
                guard let size = Self.size(of: $0), size <= Self.sizeLimit else { throw CocoaError(.fileReadTooLarge) }
                return try Data(contentsOf: $0)
            }
        } catch CocoaError.fileReadNoSuchFile { return nil }
    }

    // MARK: Writing

    /// Writes what is not `nil`, the text first. If the files are not those that were judged any more, writes nothing and returns
    /// what is there now.
    func write(_ id: UUID, state: SyncRecord, text: NoteStore.Body?, removesText: Bool, judged: Seal) throws -> Found? {
        try check()
        let now = read(id)
        guard now.seal == judged else { return now }
        cache[id] = nil
        try createFolder(notes)
        if let text = text.map({ Data(Markdown.write($0.text).utf8) }), sha256(text) != judged.text { try put(text, file(id, "md")) }
        try put(state.file(id: id), file(id, "json"))
        // The mark is there first: a text without a state would look like one that is still arriving.
        if removesText, judged.text != nil {
            try coordinate(writing: file(id, "md"), .forDeleting) { try FileManager.default.removeItem(at: $0) }
        }
        return nil
    }

    private func put(_ data: Data, _ file: URL) throws {
        try coordinate(writing: file, .forReplacing) { try data.write(to: $0, options: .atomic) }
    }

    /// Copies an image or a file there, unless one with this name is there.
    func putAttachment(_ source: URL) throws {
        try check()
        try createFolder(attachments)
        let target = attachments.appendingPathComponent(source.lastPathComponent)
        guard !FileManager.default.fileExists(atPath: target.path) else { return }
        // Its name is hidden until it is whole.
        let half = attachments.appendingPathComponent("." + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: half) }
        try FileManager.default.copyItem(at: source, to: half)
        try coordinate(writing: target, .forReplacing) { try FileManager.default.moveItem(at: half, to: $0) }
    }

    /// Hands out a copy, because the file there may go at any time. The caller removes it.
    func fetchAttachment(_ name: String) throws -> URL {
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try coordinate(reading: attachments.appendingPathComponent(name)) {
            guard Self.size(of: $0) != nil else { throw CocoaError(.fileReadNoPermission) }
            try FileManager.default.copyItem(at: $0, to: copy)
        }
        return copy
    }

    private func createFolder(_ folder: URL) throws {
        // Never the one above it: if that is gone, a disk is not connected.
        do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false) } catch CocoaError.fileWriteFileExists {}
    }

    private func file(_ id: UUID, _ type: String) -> URL { notes.appendingPathComponent("\(id.uuidString).\(type)") }

    private func coordinate<T>(reading file: URL, _ action: (URL) throws -> T) throws -> T {
        guard coordinates else { return try action(file) }
        var result: Result<T, any Error>?
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: file, options: .withoutChanges, error: &error) { url in result = Result { try action(url) } }
        if let error { throw error }
        return try result!.get()
    }

    private func coordinate(writing file: URL, _ options: NSFileCoordinator.WritingOptions, _ action: (URL) throws -> Void) throws {
        guard coordinates else { return try action(file) }
        var result: Result<Void, any Error>?
        var error: NSError?
        NSFileCoordinator().coordinate(writingItemAt: file, options: options, error: &error) { url in result = Result { try action(url) } }
        if let error { throw error }
        try result!.get()
    }

    // MARK: sync.json

    /// `nil` when there is none, or none that can be read: then this Mac joins the folder again, which loses no text.
    nonisolated static func load(_ file: URL) -> SyncMemory? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(SyncMemory.self, from: $0) }
    }

    /// After everything that was asked for before.
    func forget(_ file: URL) throws {
        do { try FileManager.default.removeItem(at: file) } catch CocoaError.fileNoSuchFile {}
    }

    func load(_ file: URL) -> SyncMemory? { Self.load(file) }
    func save(_ memory: SyncMemory, to file: URL) throws { try Self.save(memory, to: file) }

    nonisolated static func save(_ memory: SyncMemory, to file: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(memory).write(to: file, options: .atomic)
    }
}
