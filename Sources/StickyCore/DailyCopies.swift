import Foundation

/// A copy of all notes for each day on which something changed (F-47, ADR 0013). It lies beside the notes folder, and also in a second
/// folder if the user chose one: `<root>/2026-12-26/<id>.md` and `.json`, with the images of all days in `<root>/attachments/`.
///
/// Nothing here waits for a disk on the main thread, and nothing changes or removes a note.
@MainActor
public final class DailyCopies {
    /// The notes of one day.
    public struct Day: Equatable, Sendable {
        /// `2026-12-26`.
        public let name: String
        public let folder: URL
        public let count: Int
        public var date: Date? { DailyCopies.date(ofDay: name) }
    }
    public enum Problem: Equatable, Sendable {
        /// The second folder is not there, for example on a disk that is not connected.
        case folderMissing
        case failed(String)
    }
    public enum ChoiceError: Error { case insideNotes }

    /// Days that are kept in each place.
    nonisolated static let kept = 14
    public nonisolated static let folderName = "Sticky Note Copies"
    /// A text larger than this was not written by a person.
    private nonisolated static let largestFile = 20_000_000

    public nonisolated let root: URL
    /// The folder the user chose. A second place, never instead of the first one.
    public private(set) var chosen: URL?
    /// Why the last copy did not reach the first or the second place.
    public private(set) var problem: Problem?
    public private(set) var chosenProblem: Problem?
    /// After each attempt.
    public var onChange: (() -> Void)?

    /// Tests set these.
    var now: () -> Date = { Date() }
    var macName: @Sendable () -> String = { Host.current().localizedName ?? "" }

    private let store: NoteStore
    private let queue = DispatchQueue(label: "StickyNote.copies", qos: .utility)
    private var finishedDay: String?
    private var nextTry = Date.distantPast
    private var running: Task<Void, Never>?

    /// Before anything else observes the store: then the copy is what was on the disk before the first change of the day.
    public init(store: NoteStore, chosen: URL? = nil) {
        self.store = store
        self.chosen = chosen
        root = Self.root(for: store.home)
        store.observe(self) { [weak self] _ in self?.changed() }
    }

    /// Beside the notes folder, so that a copy of the app with a folder of its own never comes near those of the user.
    public nonisolated static func root(for home: URL) -> URL {
        home.deletingLastPathComponent().appendingPathComponent(home.lastPathComponent + " Copies", isDirectory: true)
    }

    // MARK: Making

    private func changed() {
        let time = now(), day = Self.name(of: time)
        guard running == nil, day != finishedDay, time >= nextTry else { return }
        make(day)
    }

    private func make(_ day: String) {
        // Also when there is nothing to copy yet, or it failed: the next change after an hour tries again.
        nextTry = now().addingTimeInterval(3600)
        let (root, chosen, macName, queue, attachments) = (root, chosen, macName, queue, store.attachmentsFolder)
        // Asked for before the change is saved, on the queue that saves.
        let (stream, continuation) = AsyncStream.makeStream(of: Result<[String: Data], any Error>.self)
        store.readFiles {
            continuation.yield($0)
            continuation.finish()
        }
        running = Task { [weak self] in
            var files: Result<[String: Data], any Error> = .success([:])
            for await result in stream { files = result }
            let read = files
            let (first, second, isEmpty) = await withCheckedContinuation { done in
                queue.async {
                    done.resume(returning: Self.write(read, day: day, attachments: attachments, root: root, chosen: chosen, macName: macName))
                }
            }
            guard let self else { return }
            running = nil
            problem = first
            // Another folder may have been chosen meanwhile.
            if self.chosen == chosen { chosenProblem = second }
            if !isEmpty, first == nil, second == nil, self.chosen == chosen { finishedDay = day }
            onChange?()
        }
    }

    /// When nothing is being copied any more.
    public func finish() async { while let running { await running.value } }

    private nonisolated static func write(
        _ files: Result<[String: Data], any Error>, day: String, attachments: URL, root: URL, chosen: URL?, macName: () -> String
    ) -> (Problem?, Problem?, isEmpty: Bool) {
        let content: [String: Data]
        switch files {
        case .success(let read): content = read
        case .failure(let error): return (.failed(error.localizedDescription), nil, false)
        }
        guard content.keys.contains(where: { $0.hasSuffix(".md") }) else { return (nil, nil, true) }
        func attempt(_ root: URL) -> Problem? {
            do { try write(content, day: day, attachments: attachments, root: root) } catch { return .failed(error.localizedDescription) }
            return nil
        }
        let first = attempt(root)
        guard let chosen else { return (first, nil, false) }
        // Made by nobody but the user: on a disk that is away, it would be a folder in its place.
        guard isFolder(chosen) else { return (first, .folderMissing, false) }
        return (first, attempt(place(in: chosen, macName: macName())), false)
    }

    /// Two Macs may have chosen the same folder.
    nonisolated static func place(in chosen: URL, macName: String) -> URL {
        let unsafe = CharacterSet(charactersIn: "/:\\").union(.controlCharacters).union(.newlines)
        let name = String(String.UnicodeScalarView(macName.unicodeScalars.filter { !unsafe.contains($0) }).drop { $0 == "." })
            .trimmingCharacters(in: .whitespaces)
        return chosen.appendingPathComponent(folderName, isDirectory: true).appendingPathComponent(name.isEmpty ? "Mac" : name, isDirectory: true)
    }

    /// The images first and the day last, under its name only when it is whole. Old days go after that.
    private nonisolated static func write(_ files: [String: Data], day: String, attachments: URL, root: URL) throws {
        let manager = FileManager.default
        let target = root.appendingPathComponent(day, isDirectory: true), images = root.appendingPathComponent("attachments", isDirectory: true)
        try manager.createDirectory(at: images, withIntermediateDirectories: true)
        // Left behind by a copy that was cut off.
        for folder in [root, images] {
            for name in try manager.contentsOfDirectory(atPath: folder.path) where name.hasPrefix(".partial-") {
                try manager.removeItem(at: folder.appendingPathComponent(name))
            }
        }
        guard !manager.fileExists(atPath: target.path) else { return }
        // One that is missing here is missing for the note too, and does not keep the texts from being copied.
        let present = Set(try manager.contentsOfDirectory(atPath: attachments.path))
        let copied = Set(try manager.contentsOfDirectory(atPath: images.path))
        for name in names(of: present, in: Array(files.values)).subtracting(copied) {
            let half = images.appendingPathComponent(".partial-" + UUID().uuidString)
            try manager.copyItem(at: attachments.appendingPathComponent(name), to: half)
            try manager.moveItem(at: half, to: images.appendingPathComponent(name))
        }
        let half = root.appendingPathComponent(".partial-" + UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: half, withIntermediateDirectories: false)
        for (name, data) in files { try data.write(to: half.appendingPathComponent(name)) }
        try manager.moveItem(at: half, to: target)
        try prune(root, images)
    }

    private nonisolated static func prune(_ root: URL, _ images: URL) throws {
        let manager = FileManager.default
        let days = try manager.contentsOfDirectory(atPath: root.path).filter { date(ofDay: $0) != nil }.sorted()
        for name in days.dropLast(kept) { try manager.removeItem(at: root.appendingPathComponent(name)) }
        guard days.count > kept else { return }
        // What cannot be read may name any image, so an error ends this before one goes.
        var texts: [Data] = []
        for day in days.suffix(kept) {
            let folder = root.appendingPathComponent(day)
            for name in try manager.contentsOfDirectory(atPath: folder.path) { texts.append(try Data(contentsOf: folder.appendingPathComponent(name))) }
        }
        let ours = Set(try manager.contentsOfDirectory(atPath: images.path).filter { UUID(uuidString: ($0 as NSString).deletingPathExtension) != nil })
        for name in ours.subtracting(names(of: ours, in: texts)) { try manager.removeItem(at: images.appendingPathComponent(name)) }
    }

    /// Which of these files the texts and states name. Case does not count, as on the disk.
    private nonisolated static func names(of files: Set<String>, in texts: [Data]) -> Set<String> {
        guard !files.isEmpty else { return [] }
        var left = files
        for data in texts {
            let text = String(decoding: data, as: UTF8.self).lowercased()
            // UTF-16 has a zero in every other place.
            let words = text.contains("\0") ? text.replacingOccurrences(of: "\0", with: "") : text
            guard words.contains(".") else { continue }
            left = left.filter { !words.contains($0.lowercased()) }
            if left.isEmpty { break }
        }
        return files.subtracting(left)
    }

    // MARK: The second place

    /// `nil` for none. Copies to it at once.
    public func choose(_ folder: URL?) async throws {
        if let folder {
            let (home, root) = (store.home, root)
            let isInside = await onQueue {
                let path = folder.resolvingSymlinksInPath().path + "/"
                return [home, root].contains { path.hasPrefix($0.resolvingSymlinksInPath().path + "/") }
            }
            if isInside { throw ChoiceError.insideNotes }
        }
        await finish()
        chosen = folder
        chosenProblem = nil
        finishedDay = nil
        if folder != nil { make(Self.name(of: now())) }
        await finish()
        onChange?()
    }

    // MARK: Reading

    /// Of both places, newest first. Of a day that is in both, the one beside the notes.
    public func days() async -> [Day] {
        let (root, chosen, macName) = (root, chosen, macName)
        return await onQueue {
            var days = Self.days(in: root)
            if let chosen { days += Self.days(in: Self.place(in: chosen, macName: macName())).filter { day in !days.contains { $0.name == day.name } } }
            return days.sorted { $0.name > $1.name }
        }
    }

    /// Newest first.
    public nonisolated static func days(in root: URL) -> [Day] {
        // A folder that is not there has no days.
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return names.filter { date(ofDay: $0) != nil }.sorted(by: >).compactMap { name in
            let folder = root.appendingPathComponent(name, isDirectory: true)
            let count = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { noteID($0) != nil }.count
            return count == 0 ? nil : Day(name: name, folder: folder, count: count)
        }
    }

    /// Adds the notes of that day which are gone here, also from Recently Deleted. One that is here stays as it is, whatever its text.
    /// They are closed, or with `reopens` as they were. Returns how many came back.
    public func bringBack(_ day: Day, reopens: Bool = false, calendar: Calendar = .current) async throws -> Int {
        let known = Set(store.allIDs)
        let notes = try await onQueue { Result { try Self.read(day, except: known) } }.get()
        // Through a place on this disk, so that saving never waits for a slow one.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("StickyNote-" + UUID().uuidString, isDirectory: true)
        let files = await onQueue { Self.fetch(notes.map { ($0.note, $0.markdown) }, beside: day, to: folder) }
        // Files that are left in the temporary folder are removed by macOS.
        defer { try? FileManager.default.removeItem(at: folder) }
        for file in files { try store.adoptAttachment(file, name: file.lastPathComponent) }
        var count = 0
        for (note, markdown) in notes where store[note.id] == nil && !store.isUnreadable(note.id) {
            var note = note
            if !reopens { note.isOpen = false }
            // It would ring at once for something long past.
            if let due = note.remindsAt, due <= now() {
                note.snoozed = nil
                note.reminder = note.reminder?.next(after: now(), calendar: calendar).map { Reminder(due: $0, recurrence: note.reminder?.recurrence) }
            }
            store.create(note, body: Markdown.read(markdown))
            count += 1
        }
        store.flush()
        return count
    }

    private nonisolated static func read(_ day: Day, except known: Set<UUID>) throws -> [(note: Note, markdown: String)] {
        try FileManager.default.contentsOfDirectory(atPath: day.folder.path).sorted().compactMap { name in
            guard let id = noteID(name), !known.contains(id), let data = content(of: day.folder.appendingPathComponent(name)),
                  let markdown = NoteFiles.text(in: data) else { return nil }
            var note = Note(id: id, created: day.date ?? Date())
            if let state = content(of: day.folder.appendingPathComponent(id.uuidString + ".json")) { note = Note(stateFile: state, fallback: note) }
            // Thrown away by then, and an empty one is nothing to miss.
            guard note.deleted == nil, note.picture != nil || !Markdown.read(markdown).isBlank else { return nil }
            return (note, markdown)
        }
    }

    /// Copies the images and files of these notes.
    private nonisolated static func fetch(_ notes: [(note: Note, markdown: String)], beside day: Day, to folder: URL) -> [URL] {
        let images = day.folder.deletingLastPathComponent().appendingPathComponent("attachments", isDirectory: true)
        let present = Set((try? FileManager.default.contentsOfDirectory(atPath: images.path)) ?? [])
        let wanted = names(of: present, in: notes.map { Data(($0.markdown + "\n" + ($0.note.picture ?? "")).utf8) })
        return wanted.filter(Markdown.isAttachmentName).compactMap { name in
            let target = folder.appendingPathComponent(name)
            // A text without its image is better than none.
            guard isPlainFile(images.appendingPathComponent(name)),
                  (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil,
                  (try? FileManager.default.copyItem(at: images.appendingPathComponent(name), to: target)) != nil else { return nil }
            return target
        }
    }

    /// Anybody can put something into these folders: no link is followed, and nothing huge is read.
    private nonisolated static func content(of file: URL) -> Data? {
        guard isPlainFile(file), let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= largestFile else { return nil }
        return try? Data(contentsOf: file)
    }
    private nonisolated static func isPlainFile(_ file: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: file.path))?[.type] as? FileAttributeType == .typeRegular
    }
    private nonisolated static func isFolder(_ url: URL) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) && isFolder.boolValue
    }

    private func onQueue<T: Sendable>(_ action: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { done in queue.async { done.resume(returning: action()) } }
    }

    // MARK: Names

    /// Exactly the name that `NoteFiles` gives a text.
    private nonisolated static func noteID(_ name: String) -> UUID? {
        guard name.hasSuffix(".md") else { return nil }
        return UUID(uuidString: String(name.dropLast(3))).flatMap { $0.uuidString + ".md" == name ? $0 : nil }
    }

    /// The same on every Mac: some calendars have another year.
    private nonisolated static var format: Date.ISO8601FormatStyle { Date.ISO8601FormatStyle(timeZone: .current).year().month().day() }
    nonisolated static func name(of date: Date) -> String { date.formatted(format) }
    nonisolated static func date(ofDay name: String) -> Date? {
        guard name.utf8.count == 10, let date = try? format.parse(name), self.name(of: date) == name else { return nil }
        return date
    }
}
