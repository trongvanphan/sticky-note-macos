import Foundation

/// Earlier versions of a note's text (ADR 0007): `revisions/<id>/<UTC time>.md`, each a copy of the body.
extension NoteStore {
    public struct Revision: Identifiable, Equatable, Sendable {
        /// The file name.
        public let id: String
        /// When the copy was made, because the text was about to be replaced.
        public let date: Date
        /// Plain text, the first 200 characters. Empty when there were only images.
        public let preview: String
    }
}

/// What is remembered about the body of one note while the app runs. Used only on the queue of `NoteFiles`.
struct BodyHistory {
    /// Of the file as we last read or wrote it. Another one means that somebody else changed the file.
    private(set) var fingerprint: Int?
    /// The longest text that was replaced and has no copy yet. Held only while the file has less text than this.
    fileprivate var longest: (data: Data, text: String)?
    /// A copy failed. Stays set: once a later copy succeeds, that copy keeps the note anyway.
    var hasLostText = false

    init(read data: Data? = nil) { fingerprint = data.map(Self.fingerprint) }

    func isForeign(_ data: Data) -> Bool { fingerprint != Self.fingerprint(data) }

    mutating func wrote(_ data: Data, text: String) {
        fingerprint = Self.fingerprint(data)
        // As long as the longest: from now on the file has that text.
        if let longest, text.utf16.count >= longest.text.utf16.count { self.longest = nil }
    }

    /// Not `hashValue`, which looks only at the beginning of the data.
    private static func fingerprint(_ data: Data) -> Int {
        var hasher = Hasher()
        data.withUnsafeBytes { hasher.combine(bytes: $0) }
        return hasher.finalize()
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
    func keepText(of file: URL, before body: RichText, history: inout BodyHistory, now: Date) throws {
        let data: Data
        do { data = try Data(contentsOf: file) } catch CocoaError.fileReadNoSuchFile { return }
        // Bytes that are not text are not ours to judge, and those in UTF-16 are about to become UTF-8: both are kept.
        guard String(data: data, encoding: .utf8) != nil, let markdown = NoteFiles.text(in: data) else { return try keep(data, now: now) }
        let old = Markdown.read(markdown)
        // Written and read again, because the file does not hold everything the editor does (styles are trimmed).
        if old.isBlank || old == Markdown.read(Markdown.write(body)) { return }

        // A text that goes completely counts however short it is: the note may be closed next.
        func isRemoval(of text: String) -> Bool { body.isBlank || Self.removesMost(of: text, in: body.string) }
        // Remembered before anything can fail, so that the next save tries again.
        if old.string.utf16.count >= history.longest?.text.utf16.count ?? 0 { history.longest = (data, old.string) }
        let hadRecent = try files().contains { Self.isRecent($0, now) }
        // Against the longest text and not only the last one: many small steps remove as much as a big one.
        if let longest = history.longest, isRemoval(of: longest.text) {
            if try !isKept(longest.data, now: now) { try keep(longest.data, now: now) }
            history.longest = nil
        }
        if history.isForeign(data) {
            try keep(data, now: now)
        } else if !hadRecent || isRemoval(of: old.string), try !isKept(data, now: now) {
            try keep(data, now: now)
        } else { return }
        if history.longest?.data == data { history.longest = nil }
    }

    /// Whether a copy of the last ten minutes has all of this text. While a long text is deleted in steps, copies of what
    /// is left would push out older versions.
    private func isKept(_ data: Data, now: Date) throws -> Bool {
        guard let text = NoteFiles.text(in: data) else { return false }
        for file in try files() where Self.isRecent(file, now) {
            // Bytes that are not text have nothing to compare; one copy more does no harm.
            guard let copy = try NoteFiles.text(in: Data(contentsOf: url.appendingPathComponent(file.name))) else { continue }
            if Self.removed(from: text, in: copy) == 0 { return true }
        }
        return false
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
        let count = old.count
        return count >= 40 && removed(from: old, in: new) * 2 > count
    }

    /// The number of characters of `old` that are not in `new`.
    private static func removed(from old: String, in new: String) -> Int {
        // Lines that are in both do not count, wherever they are.
        var lines: [Substring: Int] = [:]
        let newLines = new.split(separator: "\n", omittingEmptySubsequences: false)
        for line in newLines { lines[line, default: 0] += 1 }
        func take(_ line: Substring) -> Bool {
            guard let count = lines[line], count > 0 else { return false }
            lines[line] = count - 1
            return true
        }
        let gone = Array(old.split(separator: "\n", omittingEmptySubsequences: false).filter { !take($0) }.joined(separator: "\n"))
        let added = Array(newLines.filter(take).joined(separator: "\n"))
        // shortcut: in the other lines, everything between the first and the last difference counts as removed, so a list
        // marker on every line can make a copy too many. Revisit if those crowd out useful versions.
        let start = zip(gone, added).prefix { $0 == $1 }.count
        let end = zip(gone.dropFirst(start).reversed(), added.dropFirst(start).reversed()).prefix { $0 == $1 }.count
        return gone.count - start - end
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
    public var isBlank: Bool {
        string.unicodeScalars.allSatisfy {
            CharacterSet.whitespacesAndNewlines.contains($0) || "•☐☑".unicodeScalars.contains($0)
        }
    }
}
