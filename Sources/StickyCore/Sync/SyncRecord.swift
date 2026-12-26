import CryptoKit
import Foundation

/// What Macs share about a note besides its text (ADR 0012). Each has a stamp of its own.
enum SyncField: String, CaseIterable, Sendable {
    case paper, pattern, app, fontSize, isTranslucent, isLocked, picture, deleted
    /// With `snoozed` in it: "Done" and "Snooze" answer the same ring, and half of each would skip one.
    case reminder
    /// Removed for good on some Mac. No part of `Note`.
    case removed
}

/// A field as JSON text, so that values this version does not understand can be compared and kept, and when a person last changed it.
struct SyncValue: Equatable, Sendable {
    static let yes = "true", no = "false", null = "null"
    var json: String
    /// Milliseconds since 1970: what a file can hold, so that reading and writing changes nothing.
    var stamp: Int

    /// The later one. For equal stamps the greater text, which every Mac computes alike.
    static func later(_ a: SyncValue, _ b: SyncValue) -> SyncValue { (a.stamp, a.json) >= (b.stamp, b.json) ? a : b }
}

/// The state of a note in the chosen folder: `<id>.json` there.
struct SyncRecord: Equatable, Sendable {
    /// SHA-256 of the `.md` it belongs to.
    var text: String
    /// `short` of the texts that this one replaced, newest last.
    var history: [String] = []
    var created: Int
    var modified: Int
    var fields: [SyncField: SyncValue] = [:]
    /// Images and files of this note that the Mac which wrote this did not have, and found nowhere there either. Nobody waits for them.
    var absent: [String] = []
    /// Fields of a later version, as JSON text.
    var others: [String: String] = [:]
    var version = 3

    var isRemoved: Bool { fields[.removed]?.json == SyncValue.yes }

    /// A text for each pause in typing: a day of it, while the other Mac sleeps.
    static let historyLimit = 1000
    /// Enough of a SHA-256 to know one of a thousand texts again.
    static func short(_ sha: String) -> String { String(sha.prefix(16)) }

    /// All of both, newest last. `newer` keeps its order and its end.
    static func merged(_ older: [String], _ newer: [String]) -> [String] {
        let known = Set(newer)
        return Array((older.filter { !known.contains($0) } + newer).suffix(historyLimit))
    }
}

func sha256(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
func sha256(_ text: String) -> String { sha256(Data(text.utf8)) }

// MARK: Dates

extension Date {
    private static let stateFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    var milliseconds: Int { Int((timeIntervalSince1970 * 1000).rounded()) }
    init(milliseconds: Int) { self.init(timeIntervalSince1970: Double(milliseconds) / 1000) }

    /// For a state file. The format cuts off, and half of all dates lie just below their millisecond after they were read:
    /// without the half they would become a millisecond earlier with every save.
    var stateText: String { (Date(milliseconds: milliseconds) + 0.0005).formatted(Self.stateFormat) }
    init?(stateText text: String) {
        guard let date = (try? Self.stateFormat.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text)) else { return nil }
        self = date
    }
}

// MARK: JSON

/// One value as text, always the same for the same value.
private func jsonText(_ value: Any) -> String? {
    guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys, .withoutEscapingSlashes])
    else { return nil }
    return String(decoding: data, as: UTF8.self)
}
/// A reminder and its snooze as one value.
func joinedReminder(_ reminder: String, snoozed: String?) -> String {
    guard var fields = jsonValue(reminder) as? [String: Any], let time = snoozed.flatMap(jsonValue) as? String else { return reminder }
    fields["snoozed"] = time
    return jsonText(fields) ?? reminder
}
private func jsonValue(_ text: String) -> Any? { try? JSONSerialization.jsonObject(with: Data(text.utf8), options: .fragmentsAllowed) }

extension SyncRecord {
    /// `nil` when it is no state of ours: then nobody knows what it says, and the note is left alone.
    init?(file data: Data) {
        guard var json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let text = json.removeValue(forKey: "text") as? String else { return nil }
        func date(_ key: String) -> Int? { (json.removeValue(forKey: key) as? String).flatMap(Date.init(stateText:))?.milliseconds }
        let modified = date("modified"), created = date("created")
        guard let modified = modified ?? created else { return nil }
        self.init(text: text, history: Array((json.removeValue(forKey: "history") as? [String] ?? []).suffix(Self.historyLimit)), created: created ?? modified, modified: modified)
        version = json.removeValue(forKey: "version") as? Int ?? version
        json["id"] = nil
        absent = (json.removeValue(forKey: "absent") as? [String] ?? []).filter(Markdown.isAttachmentName)
        let snoozed = json.removeValue(forKey: "snoozed").flatMap(jsonText)
        var stamps = json.removeValue(forKey: "stamps") as? [String: String] ?? [:]
        for field in SyncField.allCases {
            let value = json.removeValue(forKey: field.rawValue).flatMap(jsonText)
            // Without a stamp nobody can say who is right, so any other value is.
            guard let stamp = stamps.removeValue(forKey: field.rawValue).flatMap(Date.init(stateText:)) else { continue }
            fields[field] = SyncValue(json: value ?? (field == .removed ? SyncValue.no : SyncValue.null), stamp: stamp.milliseconds)
        }
        // The first files had a stamp of its own for the snooze.
        let snoozeStamp = stamps.removeValue(forKey: "snoozed").flatMap(Date.init(stateText:))?.milliseconds
        if let reminder = fields[.reminder] {
            fields[.reminder] = SyncValue(json: joinedReminder(reminder.json, snoozed: snoozed), stamp: max(reminder.stamp, snoozeStamp ?? .min))
        }
        others = json.compactMapValues(jsonText)
        // Of fields that only a later version has.
        if !stamps.isEmpty { others["stamps"] = jsonText(stamps) }
    }

    func file(id: UUID) throws -> Data {
        var json: [String: Any] = others.compactMapValues(jsonValue)
        var stamps = json["stamps"] as? [String: String] ?? [:]
        json["version"] = max(version, 3)
        json["id"] = id.uuidString
        json["created"] = Date(milliseconds: created).stateText
        json["modified"] = Date(milliseconds: modified).stateText
        json["text"] = text
        json["history"] = history
        for (field, value) in fields {
            stamps[field.rawValue] = Date(milliseconds: value.stamp).stateText
            if field == .removed, value.json != SyncValue.yes { continue }
            json[field.rawValue] = jsonValue(value.json)
        }
        if var reminder = json["reminder"] as? [String: Any], let snoozed = reminder.removeValue(forKey: "snoozed") {
            (json["reminder"], json["snoozed"]) = (reminder, snoozed)
        }
        if !absent.isEmpty { json["absent"] = absent }
        json["stamps"] = stamps
        return try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
    }
}

// MARK: Fields of a note

extension Note {
    /// Every shared field but `removed`.
    var syncFields: [SyncField: String] {
        func text(_ value: Any?) -> String { value.flatMap(jsonText) ?? SyncValue.null }
        return [
            .paper: text(paper.rawValue), .pattern: text(pattern?.rawValue), .app: text(app),
            .fontSize: text(fontSize.isFinite ? Double(fontSize) : Double(Self.defaultFontSize)),
            .isTranslucent: text(isTranslucent), .isLocked: text(isLocked), .picture: text(picture),
            .deleted: text(deleted?.stateText),
            // As in the state file, a snooze without a reminder means nothing.
            .reminder: joinedReminder(
                text(reminder.flatMap { try? JSONSerialization.jsonObject(with: JSONEncoder().encode($0)) }), snoozed: snoozed.map { text($0.stateText) }),
        ]
    }

    /// Takes values that came from another Mac, read as the state file is: what makes no sense has its default.
    /// A field that is not shared has to be named here, or it is lost. `NoteFieldsTests` finds one that is not.
    mutating func apply(_ values: [SyncField: String]) {
        var json = Dictionary(uniqueKeysWithValues: syncFields.map { ($0.key.rawValue, $0.value) })
        for (field, value) in values where field != .removed { json[field.rawValue] = value }
        var state = json.compactMapValues(jsonValue).filter { !($0.value is NSNull) }
        state["snoozed"] = (state["reminder"] as? [String: Any])?["snoozed"]
        guard let data = try? JSONSerialization.data(withJSONObject: state) else { return }
        var plain = Note(stateFile: data, fallback: Note(
            id: id, created: created, modified: modified, layer: layer, frame: frame, isOpen: isOpen, isCollapsed: isCollapsed))
        // Dates and the reminder that did not change keep what the file cannot hold.
        if values[.deleted] == nil { plain.deleted = deleted }
        if values[.reminder] == nil { (plain.reminder, plain.snoozed) = (reminder, snoozed) }
        self = plain
    }
}
