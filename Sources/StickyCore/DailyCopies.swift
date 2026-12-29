import CryptoKit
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
        /// In the second folder, the name of another Mac whose notes these are.
        public var mac: String?
        public var date: Date? { DailyCopies.date(ofDay: name) }
    }
    public enum Problem: Equatable, Sendable {
        /// The second folder is not there, for example on a disk that is not connected.
        case folderMissing
        /// The day is there, but this many files could not be read.
        case incomplete(Int)
        case failed(String)
    }
    public struct Outcome: Equatable, Sendable {
        /// Notes that are back, and notes that are gone here but could not be read there.
        public var restored: Int, unreadable: Int
        public init(restored: Int = 0, unreadable: Int = 0) { (self.restored, self.unreadable) = (restored, unreadable) }
    }
    public enum ChoiceError: Error { case insideNotes }

    /// Days that are kept in each place.
    nonisolated static let kept = 14
    public nonisolated static let folderName = "Sticky Note Copies"
    /// In the folder of a day: the names of the files that could not be read that day, one on each line.
    private nonisolated static let missedFile = "not-copied.txt"
    /// A text larger than this was not written by a person.
    private nonisolated static let largestFile = 20_000_000

    /// Beside the notes, or in the folder the user chose. Each on its own: a disk that does not answer must not stop the other.
    @MainActor private final class Place {
        let queue = DispatchQueue(label: "StickyNote.copies", qos: .utility)
        /// `nil` for the one beside the notes.
        let chosen: URL?
        var finishedDay: String?
        /// After a failure, or when there was nothing to copy: with a change after an hour, or on another day.
        var wait: (day: String, until: Date)?
        var running: Task<Void, Never>?
        var problem: Problem?
        init(chosen: URL?) { self.chosen = chosen }

        func run<T: Sendable>(_ action: @escaping @Sendable () -> T) async -> T {
            await withCheckedContinuation { done in queue.async { done.resume(returning: action()) } }
        }
    }

    public nonisolated let root: URL
    private let beside = Place(chosen: nil)
    /// A second place, never instead of the first one.
    private var second: Place?
    /// One for each folder that was chosen since the launch, by path: two would write into the same folder at once.
    private var places: [String: Place] = [:]
    private var choices = 0
    public var chosen: URL? { second?.chosen }
    /// Why the last copy did not reach the first or the second place, or not whole.
    public var problem: Problem? { beside.problem }
    public var chosenProblem: Problem? { second?.problem }
    /// After each attempt.
    public var onChange: (() -> Void)?

    /// Tests set these.
    var now: () -> Date = { Date() }
    var mac: @Sendable () -> (name: String, id: String) = { (Host.current().localizedName ?? "", DailyCopies.macID) }

    private let store: NoteStore

    /// Before anything else observes the store: then the copy is what was on the disk before the first change of the day.
    public init(store: NoteStore, chosen: URL? = nil) {
        self.store = store
        root = Self.root(for: store.home)
        second = chosen.map(place)
        store.observe(self) { [weak self] _ in self?.changed() }
    }

    /// Beside the notes folder, so that a copy of the app with a folder of its own never comes near those of the user.
    public nonisolated static func root(for home: URL) -> URL {
        home.deletingLastPathComponent().appendingPathComponent(home.lastPathComponent + " Copies", isDirectory: true)
    }

    // MARK: Making

    private func changed() {
        let time = now(), day = Self.name(of: time)
        for place in [beside, second].compactMap({ $0 }) where place.running == nil && place.finishedDay != day {
            if let wait = place.wait, wait.day == day, time < wait.until { continue }
            make(day, in: place)
        }
    }

    private func make(_ day: String, in place: Place) {
        let (root, chosen, mac, attachments, until) = (root, place.chosen, mac, store.attachmentsFolder, now().addingTimeInterval(3600))
        // Asked for before the change is saved, on the queue that saves.
        let (stream, continuation) = AsyncStream.makeStream(of: Result<NoteFiles.Bytes, any Error>.self)
        // The notes need not be read when the day is there. In a chosen folder that shows later: its disk must not delay saving.
        store.readFiles(unless: chosen == nil ? root.appendingPathComponent(day) : nil) {
            continuation.yield($0)
            continuation.finish()
        }
        place.running = Task { [weak self] in
            var files: Result<NoteFiles.Bytes, any Error> = .success(.init())
            for await result in stream { files = result }
            let read = files
            let (isThere, problem) = await place.run { Self.write(read, day: day, attachments: attachments, root: root, chosen: chosen, mac: mac) }
            place.running = nil
            place.problem = problem
            if isThere { (place.finishedDay, place.wait) = (day, nil) } else { place.wait = (day, until) }
            self?.onChange?()
        }
    }

    /// When nothing is being copied any more.
    public func finish() async {
        for place in [beside, second].compactMap({ $0 }) { while let running = place.running { await running.value } }
    }

    /// Whether the day has its copy now, and what is wrong.
    private nonisolated static func write(
        _ files: Result<NoteFiles.Bytes, any Error>, day: String, attachments: URL, root: URL, chosen: URL?, mac: () -> (name: String, id: String)
    ) -> (Bool, Problem?) {
        do {
            let content = try files.get()
            if chosen == nil, isFolder(root.appendingPathComponent(day)) { return (true, nil) }
            guard content.files.keys.contains(where: { $0.hasSuffix(".md") }) else {
                return (false, content.unreadable.isEmpty ? nil : .incomplete(content.unreadable.count))
            }
            var root = root
            if let chosen {
                // Made by nobody but the user: on a disk that is away, it would be a folder in its place.
                guard isFolder(chosen) else { return (false, .folderMissing) }
                root = place(in: chosen, mac: mac())
            }
            let missed = try write(content, day: day, attachments: attachments, root: root)
            return (true, missed == 0 ? nil : .incomplete(missed))
        } catch { return (false, .failed(error.localizedDescription)) }
    }

    /// The folder of this Mac there, also after it got another name. Two Macs may have the same name and have chosen the same folder.
    nonisolated static func place(in chosen: URL, mac: (name: String, id: String)) -> URL {
        let all = chosen.appendingPathComponent(folderName, isDirectory: true)
        // Not there yet: then it is made.
        let names = (try? FileManager.default.contentsOfDirectory(atPath: all.path)) ?? []
        if let ours = names.sorted().first(where: { $0.hasSuffix(" " + mac.id) }) { return all.appendingPathComponent(ours, isDirectory: true) }
        let unsafe = CharacterSet(charactersIn: "/:\\").union(.controlCharacters).union(.newlines)
        let name = String(String.UnicodeScalarView(mac.name.unicodeScalars.filter { !unsafe.contains($0) }).drop { $0 == "." })
            .trimmingCharacters(in: .whitespaces)
        return all.appendingPathComponent((name.isEmpty ? "Mac" : name) + " " + mac.id, isDirectory: true)
    }

    /// Of this account on this Mac. The same for as long as the Mac lives, also with a new disk. Shortened, so that the folder does not tell the number of the Mac.
    private nonisolated static let macID: String = {
        var uuid = [UInt8](repeating: 0, count: 16), wait = timespec(tv_sec: 1, tv_nsec: 0)
        guard gethostuuid(&uuid, &wait) == 0 else { return "0000" }
        return SHA256.hash(data: Data("Sticky Note \(getuid())".utf8) + Data(uuid)).prefix(3).map { String(format: "%02x", $0) }.joined()
    }()

    /// The images first and the day last, under its name only when it is whole. Old days go after that. Returns how many files are
    /// not in it because they could not be read.
    private nonisolated static func write(_ content: NoteFiles.Bytes, day: String, attachments: URL, root: URL) throws -> Int {
        let manager = FileManager.default
        let target = root.appendingPathComponent(day, isDirectory: true), images = root.appendingPathComponent("attachments", isDirectory: true)
        try manager.createDirectory(at: images, withIntermediateDirectories: true)
        // Left behind by a copy that was cut off.
        for folder in [root, images] {
            for name in try manager.contentsOfDirectory(atPath: folder.path) where name.hasPrefix(".partial-") {
                try manager.removeItem(at: folder.appendingPathComponent(name))
            }
        }
        guard !manager.fileExists(atPath: target.path) else { return 0 }
        // One that is missing here is missing for the note too, and does not keep the texts from being copied.
        let present = Set(try manager.contentsOfDirectory(atPath: attachments.path))
        let copied = Set(try manager.contentsOfDirectory(atPath: images.path))
        var missed = content.unreadable
        for name in content.files.values.reduce(into: Set<String>(), { $0.formUnion(names(of: present, in: $1)) }).subtracting(copied) {
            let source = attachments.appendingPathComponent(name), half = images.appendingPathComponent(".partial-" + UUID().uuidString)
            do {
                try manager.copyItem(at: source, to: half)
                try manager.moveItem(at: half, to: images.appendingPathComponent(name))
            } catch {
                // The texts are worth more than one image. It may also have gone with its note a moment ago.
                if manager.fileExists(atPath: source.path) { missed.append(name) }
            }
        }
        let half = root.appendingPathComponent(".partial-" + UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: half, withIntermediateDirectories: false)
        for (name, data) in content.files { try data.write(to: half.appendingPathComponent(name)) }
        // Else a note would come back without them one day, as if it had never had them.
        if !missed.isEmpty { try Data(missed.sorted().joined(separator: "\n").utf8).write(to: half.appendingPathComponent(missedFile)) }
        try manager.moveItem(at: half, to: target)
        // An old day may have the last good copy of what cannot be read now.
        if missed.isEmpty { try prune(root, images, today: day) }
        return missed.count
    }

    /// Oldest first. A day of the future was made while the clock was wrong, and counts as older than all others.
    private nonisolated static func ordered(_ names: [String], today: String) -> [String] {
        let days = names.filter { date(ofDay: $0) != nil }.sorted()
        return days.filter { $0 > today } + days.filter { $0 <= today }
    }

    private nonisolated static func prune(_ root: URL, _ images: URL, today: String) throws {
        let manager = FileManager.default
        let days = ordered(try manager.contentsOfDirectory(atPath: root.path), today: today)
        for name in days.dropLast(kept) { try manager.removeItem(at: root.appendingPathComponent(name)) }
        guard days.count > kept else { return }
        // What cannot be read may name any image, so an error ends this before one goes.
        var unnamed = Set(try manager.contentsOfDirectory(atPath: images.path).filter { UUID(uuidString: ($0 as NSString).deletingPathExtension) != nil })
        for day in days.suffix(kept) {
            let folder = root.appendingPathComponent(day)
            for name in try manager.contentsOfDirectory(atPath: folder.path) {
                try autoreleasepool { unnamed.subtract(names(of: unnamed, in: try Data(contentsOf: folder.appendingPathComponent(name)))) }
            }
        }
        for name in unnamed { try manager.removeItem(at: images.appendingPathComponent(name)) }
    }

    /// Which of these files a text or state names. Ours are named by a UUID, so one walk over the text finds them all, however many
    /// there are; what comes behind the UUID does not count.
    private nonisolated static func names(of files: Set<String>, in data: Data) -> Set<String> {
        guard !files.isEmpty else { return [] }
        // UTF-16 has a zero in every other place.
        let bytes = data.contains(0) ? data.filter { $0 != 0 } : data
        var stems: Set<UUID> = []
        bytes.withUnsafeBytes { (text: UnsafeRawBufferPointer) in
            guard text.count > 36 else { return }
            for dot in 36..<text.count where text[dot] == UInt8(ascii: ".") && text[dot - 13] == UInt8(ascii: "-") {
                if let id = UUID(uuidString: String(decoding: text[(dot - 36)..<dot], as: UTF8.self)) { stems.insert(id) }
            }
        }
        var others: String?
        return files.filter { name in
            if let id = UUID(uuidString: (name as NSString).deletingPathExtension) { return stems.contains(id) }
            // Put there by somebody. Case does not count, as on the disk.
            let text = others ?? String(decoding: bytes, as: UTF8.self).lowercased()
            others = text
            return text.contains(name.lowercased())
        }
    }

    // MARK: The second place

    private func place(for folder: URL) -> Place {
        let path = folder.standardizedFileURL.path, place = places[path] ?? Place(chosen: folder)
        places[path] = place
        return place
    }

    /// `nil` for none. Copies to it at once; `finish` waits for that. False when something else was chosen before this folder answered.
    @discardableResult
    public func choose(_ folder: URL?) async throws -> Bool {
        choices += 1
        let choice = choices
        guard let folder else {
            // One that hangs is left alone and can do no more harm.
            second = nil
            onChange?()
            return true
        }
        let (home, root, place) = (store.home, root, place(for: folder))
        let isInside = await place.run {
            let path = folder.resolvingSymlinksInPath().path + "/"
            return [home, root].contains { path.hasPrefix($0.resolvingSymlinksInPath().path + "/") }
        }
        guard choice == choices else { return false }
        if isInside { throw ChoiceError.insideNotes }
        second = place
        if place.running == nil { make(Self.name(of: now()), in: place) }
        onChange?()
        return true
    }

    // MARK: Reading

    /// The ones beside the notes, newest first.
    public func daysBeside() async -> [Day] {
        let (root, today) = (root, now())
        return await beside.run { Self.days(in: root, now: today) }
    }

    /// The second folder gave no answer when `days` asked last.
    public private(set) var isSecondSilent = false

    /// Of both places, newest first. Of a day that is in both, the one beside the notes. A second folder that does not answer within
    /// `limit` seconds is left out.
    public func days(limit: TimeInterval = 4) async -> [Day] {
        let days = await daysBeside()
        isSecondSilent = false
        guard let second, let chosen = second.chosen else { return days }
        let (mac, today) = (mac, now())
        let (stream, continuation) = AsyncStream.makeStream(of: [Day].self)
        second.queue.async {
            continuation.yield(Self.days(ofAllIn: chosen, mac: mac(), now: today))
            continuation.finish()
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + limit) { continuation.finish() }
        var answer: [Day]?
        for await found in stream { answer = found }
        isSecondSilent = answer == nil
        let more = answer ?? []
        let known = Set(days.map(\.name))
        return days + more.filter { $0.mac != nil || !known.contains($0.name) }
    }

    /// Those of this Mac first, then those of others: a new Mac finds the notes of the old one.
    private nonisolated static func days(ofAllIn chosen: URL, mac: (name: String, id: String), now: Date) -> [Day] {
        let ours = place(in: chosen, mac: mac), all = ours.deletingLastPathComponent()
        let others = ((try? FileManager.default.contentsOfDirectory(atPath: all.path)) ?? []).sorted()
            .filter { !$0.hasPrefix(".") && $0 != ours.lastPathComponent }
        return days(in: ours, now: now) + others.flatMap { name in
            days(in: all.appendingPathComponent(name, isDirectory: true), now: now).map { day in
                var day = day
                day.mac = name.split(separator: " ").dropLast().joined(separator: " ")
                if day.mac == "" { day.mac = name }
                return day
            }
        }
    }

    /// Newest first.
    public nonisolated static func days(in root: URL, now: Date = Date()) -> [Day] {
        // A folder that is not there has no days.
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return ordered(names, today: name(of: now)).reversed().compactMap { name in
            let folder = root.appendingPathComponent(name, isDirectory: true)
            let count = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { noteID($0) != nil }.count
            return count == 0 ? nil : Day(name: name, folder: folder, count: count)
        }
    }

    /// Adds the notes of that day which are gone here, also from Recently Deleted. One that is here stays as it is, whatever its text.
    /// They are closed, or with `reopens` as they were. One that cannot be read whole stays away, so that it can come another time.
    public func bringBack(_ day: Day, reopens: Bool = false, calendar: Calendar = .current) async throws -> Outcome {
        let known = Set(store.allIDs), place = day.folder.path.hasPrefix(root.path + "/") ? beside : second ?? beside
        // Through a place on this disk, so that saving never waits for a slow one.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("StickyNote-" + UUID().uuidString, isDirectory: true)
        // Files that are left in the temporary folder are removed by macOS.
        defer { try? FileManager.default.removeItem(at: folder) }
        let (found, unreadable) = try await place.run { Result { try Self.read(day, except: known, to: folder) } }.get()
        var outcome = Outcome(unreadable: unreadable)
        for gone in found where store[gone.note.id] == nil && !store.isUnreadable(gone.note.id) {
            var note = gone.note
            for name in gone.files { try store.adoptAttachment(folder.appendingPathComponent(name), name: name) }
            if !reopens { note.isOpen = false }
            // It would ring at once for something long past.
            // One whose repetition only a later version can read rings all the same, or it would be gone.
            if let time = note.ringsAt(now: now(), calendar: calendar), time <= now(), note.reminder?.others["repeat"] == nil {
                let next = note.reminder.flatMap { old in old.due > now() ? old : old.next(after: now(), calendar: calendar).map(old.moved) }
                note.remind(next, now: now(), calendar: calendar)
            }
            store.create(note, body: Markdown.read(gone.markdown))
            outcome.restored += 1
        }
        store.flush()
        return outcome
    }

    private struct Found: Sendable { let note: Note, markdown: String, files: [String] }

    /// The notes with the names of their images, which are in `target` then, and how many could not be read.
    private nonisolated static func read(
        _ day: Day, except known: Set<UUID>, to target: URL
    ) throws -> ([Found], Int) {
        let manager = FileManager.default
        let images = day.folder.deletingLastPathComponent().appendingPathComponent("attachments", isDirectory: true)
        // A day without any image may have no such folder.
        let present = manager.fileExists(atPath: images.path) ? Set(try manager.contentsOfDirectory(atPath: images.path)) : []
        try manager.createDirectory(at: target, withIntermediateDirectories: true)
        let names = Set(try manager.contentsOfDirectory(atPath: day.folder.path))
        let missed: Set<String>
        if names.contains(missedFile) {
            guard let list = content(of: day.folder.appendingPathComponent(missedFile)) else { throw CocoaError(.fileReadUnknown) }
            missed = Set(String(decoding: list, as: UTF8.self).split(separator: "\n").map(String.init))
        } else { missed = [] }
        var found: [Found] = [], unreadable = 0
        for name in names.union(missed).sorted() {
            guard let id = noteID(name), !known.contains(id) else { continue }
            var note = Note(id: id, created: day.date ?? Date())
            let state = id.uuidString + ".json"
            if missed.contains(state) { unreadable += 1; continue }
            if names.contains(state) {
                // It may say that the note was thrown away.
                guard let data = content(of: day.folder.appendingPathComponent(state)) else { unreadable += 1; continue }
                note = Note(stateFile: data, fallback: note)
            }
            guard note.deleted == nil else { continue }
            guard let data = content(of: day.folder.appendingPathComponent(name)), let markdown = NoteFiles.text(in: data) else { unreadable += 1; continue }
            // An empty one is nothing to miss.
            guard note.hasMoreThanText || !Markdown.read(markdown).isBlank else { continue }
            // One that was gone already that day is missing for the note too, and does not keep it away.
            let wanted = self.names(of: present.union(missed), in: Data(([markdown, note.picture ?? "", note.unreadText].joined(separator: "\n")).utf8)).filter(Markdown.isAttachmentName)
            let isWhole = wanted.allSatisfy { file in
                let copy = target.appendingPathComponent(file), source = images.appendingPathComponent(file)
                if manager.fileExists(atPath: copy.path) { return true }
                return isPlainFile(source) && (try? manager.copyItem(at: source, to: copy)) != nil
            }
            if isWhole { found.append(Found(note: note, markdown: markdown, files: wanted.sorted())) } else { unreadable += 1 }
        }
        return (found, unreadable)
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
