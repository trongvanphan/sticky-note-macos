import Foundation

/// `sync.json`: what was last the same here and there (ADR 0012).
struct SyncMemory: Equatable, Sendable, Codable {
    struct Entry: Equatable, Sendable {
        /// The whole SHA-256 of the text as we write it here, and as it was there. Two versions of the app may write one text differently.
        var here: String
        var there: String
        var history: [String]
        var created: Int
        var modified: Int
        /// As they were there. A value that this version does not understand differs from what it is here.
        var fields: [SyncField: SyncValue]
        var fieldsHere: [SyncField: String]
        /// The note was removed for good here.
        var isGone = false
    }
    /// When this Mac joined the folder. Notes made after that are new here too.
    var joined: Int
    var notes: [UUID: Entry] = [:]
}

extension SyncMemory.Entry {
    /// After both sides are as `record` says.
    init(_ record: SyncRecord, here: String, fieldsHere: [SyncField: String]) {
        self.init(here: here, there: record.text, history: record.history, created: record.created, modified: record.modified,
                  fields: record.fields, fieldsHere: fieldsHere)
    }
}

extension SyncMemory.Entry: Codable {
    private enum CodingKeys: String, CodingKey { case here, there, history, created, modified, values, stamps, valuesHere, isGone }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        let values = try box.decode([String: String].self, forKey: .values), stamps = try box.decode([String: Int].self, forKey: .stamps)
        var fields: [SyncField: SyncValue] = [:]
        for field in SyncField.allCases {
            if let json = values[field.rawValue], let stamp = stamps[field.rawValue] { fields[field] = SyncValue(json: json, stamp: stamp) }
        }
        var valuesHere = try box.decode([String: String].self, forKey: .valuesHere)
        // Until the two became one value.
        if let reminder = fields[.reminder], let snoozed = values["snoozed"] {
            fields[.reminder] = SyncValue(json: joinedReminder(reminder.json, snoozed: snoozed), stamp: max(reminder.stamp, stamps["snoozed"] ?? .min))
        }
        if let reminder = valuesHere["reminder"] { valuesHere["reminder"] = joinedReminder(reminder, snoozed: valuesHere["snoozed"]) }
        self.init(
            here: try box.decode(String.self, forKey: .here), there: try box.decode(String.self, forKey: .there),
            history: try box.decode([String].self, forKey: .history), created: try box.decode(Int.self, forKey: .created),
            modified: try box.decode(Int.self, forKey: .modified), fields: fields,
            fieldsHere: Dictionary(uniqueKeysWithValues: valuesHere.compactMap { key, value in SyncField(rawValue: key).map { ($0, value) } }),
            isGone: try box.decode(Bool.self, forKey: .isGone))
    }

    func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        func named<T>(_ fields: [SyncField: T]) -> [String: T] { Dictionary(uniqueKeysWithValues: fields.map { ($0.key.rawValue, $0.value) }) }
        try box.encode(here, forKey: .here)
        try box.encode(there, forKey: .there)
        try box.encode(history, forKey: .history)
        try box.encode(created, forKey: .created)
        try box.encode(modified, forKey: .modified)
        try box.encode(named(fields.mapValues(\.json)), forKey: .values)
        try box.encode(named(fields.mapValues(\.stamp)), forKey: .stamps)
        try box.encode(named(fieldsHere), forKey: .valuesHere)
        try box.encode(isGone, forKey: .isGone)
    }
}
