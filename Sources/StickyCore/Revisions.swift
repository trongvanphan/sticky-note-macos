import Foundation

/// Earlier versions of a note's text (ADR 0007): `revisions/<id>/<UTC time>.md`, each a copy of the body.
extension NoteStore {
    public struct Revision: Identifiable, Equatable, Sendable {
        /// The file name.
        public let id: String
        /// When the text was about to be replaced.
        public let date: Date
        /// Plain text, the first 200 characters. Empty when there were only images.
        public let preview: String
    }
}

/// The folder of one note's earlier versions. Used only on the queue of `NoteFiles`.
struct RevisionFolder {
    private typealias File = (name: String, date: Date)

    /// A newer copy than this is enough, unless much is removed.
    private static let interval: TimeInterval = 10 * 60
    private static let limit = 20
    private static let lifetime: TimeInterval = 90 * 86_400
    /// No colons: Finder shows them as slashes.
    private static let nameFormat = Date.ISO8601FormatStyle(timeSeparator: .omitted, includingFractionalSeconds: true)

    let url: URL

    // MARK: Reading

    /// Newest first. A copy that is not text (a body can be edited by anyone) cannot be shown or restored.
    func revisions() -> [NoteStore.Revision] {
        // Nothing to show if the folder cannot be read; the files stay.
        ((try? files()) ?? []).compactMap { file in
            guard let text = body(of: file.name)?.string.replacingOccurrences(of: "\u{FFFC}", with: "") else { return nil }
            return .init(id: file.name, date: file.date, preview: String(text.prefix(200)))
        }
    }

    /// `nil` also for a name that is not ours, which could lead out of the folder.
    func body(of name: String) -> RichText? {
        guard Self.date(of: name) != nil else { return nil }
        // Not there or not text: there is nothing to give back.
        return (try? NoteFiles.text(of: url.appendingPathComponent(name))).map(Markdown.read)
    }

    /// No copies. A folder that cannot be read may have some.
    var isEmpty: Bool { (try? files())?.isEmpty ?? false }

    /// The Markdown of all copies.
    func texts() throws -> [String] {
        try files().map { try NoteFiles.text(of: url.appendingPathComponent($0.name)) }
    }

    /// Our files, newest first. Everything else in the folder belongs to somebody else.
    private func files() throws -> [File] {
        let found: [URL]
        do {
            found = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isRegularFileKey])
        } catch CocoaError.fileReadNoSuchFile { return [] }
        return try found.compactMap { file -> File? in
            guard let date = Self.date(of: file.lastPathComponent),
                  try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { return nil }
            return (file.lastPathComponent, date)
        }.sorted { $0.date > $1.date }
    }

    // MARK: Changing

    /// Called before `file` is replaced by `body`: copies what is there if ADR 0007 asks for it.
    func keepText(of file: URL, before body: RichText, now: Date) throws {
        let data: Data
        do { data = try Data(contentsOf: file) } catch CocoaError.fileReadNoSuchFile { return }
        // Bytes that are not text are not ours to judge, so they are kept like any other version.
        let old = (try? NoteFiles.text(of: file)).map(Markdown.read)
        // Written and read again, because the file does not hold everything the editor does (styles are trimmed).
        if let old, old.isBlank || old == Markdown.read(Markdown.write(body)) { return }
        let hasRecent = try files().contains { Self.isRecent($0, now) }
        // A text that goes completely is kept however short it is: the note may be closed next.
        if hasRecent, let old, !body.isBlank, !Self.removesMost(of: old.string, in: body.string) { return }
        try keep(data, now: now)
    }

    /// Adds a copy, unless one of the last ten minutes says the same: writing again after an error must not push out
    /// older versions.
    func keep(_ data: Data, now: Date) throws {
        let files = try files()
        for file in files where Self.isRecent(file, now) {
            if try Data(contentsOf: url.appendingPathComponent(file.name)) == data { return }
        }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        // The name has milliseconds. A taken one moves on by one, which also keeps the order.
        var date = now
        while FileManager.default.fileExists(atPath: url.appendingPathComponent(Self.name(for: date)).path) { date += 0.001 }
        let name = Self.name(for: date)
        try data.write(to: url.appendingPathComponent(name), options: .atomic)
        removeOld(files + [(name, date)], now: now)
    }

    private func removeOld(_ files: [File], now: Date) {
        // After the clock was set back, copies with a date in the future are the older ones. They go first, or they
        // would push out every new copy until that date.
        let newestFirst = files.sorted { $0.date > $1.date }
        let past = newestFirst.filter { $0.date <= now + Self.interval }
        let future = newestFirst.filter { $0.date > now + Self.interval }
        for (index, file) in (past + future).enumerated()
        where index >= Self.limit || (index > 0 && now.timeIntervalSince(file.date) > Self.lifetime) {
            // A copy too many does no harm, and the next one tries again.
            try? FileManager.default.removeItem(at: url.appendingPathComponent(file.name))
        }
    }

    /// The note is gone for good.
    func remove() throws {
        for file in try files() { try FileManager.default.removeItem(at: url.appendingPathComponent(file.name)) }
        // Removes only an empty folder: one with somebody's files stays.
        rmdir(url.path)
    }

    // MARK: Rules

    /// In both directions, because the clock may have been set back a little.
    private static func isRecent(_ file: File, _ now: Date) -> Bool {
        abs(now.timeIntervalSince(file.date)) <= interval
    }

    /// More than half of a text of at least 40 characters. What is typed in its place does not count, however long.
    private static func removesMost(of old: String, in new: String) -> Bool {
        let old = Array(old), new = Array(new)
        guard old.count >= 40 else { return false }
        // shortcut: everything between the first and the last difference counts as removed, so two distant changes in one
        // save (or a list marker on every line) can make a copy too many. Revisit if those crowd out useful versions.
        let start = zip(old, new).prefix { $0 == $1 }.count
        let end = zip(old.dropFirst(start).reversed(), new.dropFirst(start).reversed()).prefix { $0 == $1 }.count
        return (old.count - start - end) * 2 > old.count
    }

    /// The format cuts off, and a date that was read can lie just below its millisecond: without the half, one file in ten
    /// would not be recognised as ours.
    private static func name(for date: Date) -> String { (date + 0.0005).formatted(nameFormat) + ".md" }

    /// `nil` when we did not write this name.
    private static func date(of name: String) -> Date? {
        guard name.hasSuffix(".md"), let date = try? nameFormat.parse(String(name.dropLast(3))),
              self.name(for: date) == name else { return nil }
        return date
    }
}

extension RichText {
    /// Nothing a person wrote. A list marker alone is not; an image is a character, so it counts.
    var isBlank: Bool {
        string.unicodeScalars.allSatisfy {
            CharacterSet.whitespacesAndNewlines.contains($0) || "•☐☑".unicodeScalars.contains($0)
        }
    }
}
