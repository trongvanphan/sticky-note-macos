import CoreGraphics
import Foundation

// The state file `<id>.json` (context/04-data/note-format.md): every save goes through here, with or without sync.

/// One value as text, always the same for the same value.
func jsonText(_ value: Any) -> String? {
    // A file may hold -1e400, which is read as infinity. Writing that stops the app, and `try?` does not catch it.
    guard JSONSerialization.isValidJSONObject([value]),
          let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys, .withoutEscapingSlashes])
    else { return nil }
    return String(decoding: data, as: UTF8.self)
}
func jsonValue(_ text: String) -> Any? { try? JSONSerialization.jsonObject(with: Data(text.utf8), options: .fragmentsAllowed) }

/// Read field by field, so that one bad value costs only itself.
extension Note {
    /// The version of the format that this app writes.
    static let stateVersion = 3
    private static let stateKeys: Set<String> = [
        "version", "id", "created", "modified", "paper", "layer", "frame", "isOpen", "isCollapsed", "isTranslucent", "fontSize", "deleted",
        "isLocked", "picture", "pattern", "app", "reminder", "snoozed",
    ]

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
        reminder = (json["reminder"] as? [String: Any]).flatMap(Reminder.init(json:))
        snoozed = reminder == nil ? nil : date("snoozed")

        // Last, because setting a field forgets what was unreadable in it. A name that we do not have comes from a later version;
        // anything else in these fields is damage, which the next save repairs.
        var others: [String: Any] = json.filter { !Self.stateKeys.contains($0.key) }
        if let name = json["paper"] as? String, Paper(rawValue: name) == nil { others["paper"] = name }
        if let name = json["layer"] as? String, Layer(rawValue: name) == nil { others["layer"] = name }
        if let name = json["pattern"] as? String, PaperPattern(rawValue: name) == nil { others["pattern"] = name }
        if let size = json["fontSize"] as? Double, size > 0, size != Double(fontSize) { others["fontSize"] = size }
        if let version = json["version"] as? Int, version > Self.stateVersion { others["version"] = version }
        self.others = others.compactMapValues(jsonText)
    }

    /// A picture, or a field of a later version, which may be all that somebody put into this note. Such a note is not empty.
    /// `null` is how the sync folder writes a field without a value.
    var hasMoreThanText: Bool { picture != nil || others.contains { !Self.stateKeys.contains($0.key) && $0.value != SyncValue.null } }

    /// With the fields that only a later version has, from the sync folder. A copy, which goes back to no other Mac: it is here so that the note
    /// does not look empty, and its images count as used.
    func keeping(_ fields: [String: String]) -> Note {
        var note = self
        note.others.merge(fields.filter { $0.key != "stamps" && $0.value != SyncValue.null && !Self.stateKeys.contains($0.key) }) { $1 }
        return note
    }

    /// Everything in here that this version cannot read, to look for the names of files in it.
    var unreadText: String { [others, reminder?.others ?? [:]].flatMap(\.values).joined(separator: "\n") }

    func stateFile() throws -> Data {
        // JSON has no infinity, and JSONSerialization would stop the app for one.
        let frame = frame.isUsable ? frame : CGRect(origin: .zero, size: Self.defaultSize)
        var json: [String: Any] = [
            "version": Self.stateVersion, "id": id.uuidString, "created": created.stateText,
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
            json["reminder"] = reminder.json
            json["snoozed"] = snoozed?.stateText
        }
        json.merge(others.compactMapValues(jsonValue)) { $1 }
        return try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
    }
}

private extension CGRect {
    var isUsable: Bool {
        origin.x.isFinite && origin.y.isFinite && size.width.isFinite && size.height.isFinite
            && size.width > 0 && size.height > 0
    }
}

// MARK: Dates

extension Date {
    private static let stateFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    var milliseconds: Int { Int((timeIntervalSince1970 * 1000).rounded()) }
    init(milliseconds: Int) { self.init(timeIntervalSince1970: Double(milliseconds) / 1000) }

    /// For a state file, also the one in the sync folder. The format cuts off, and half of all dates lie just below their millisecond
    /// after they were read: without the half they would become a millisecond earlier with every save.
    var stateText: String { (Date(milliseconds: milliseconds) + 0.0005).formatted(Self.stateFormat) }
    init?(stateText text: String) {
        guard let date = (try? Self.stateFormat.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text)) else { return nil }
        self = date
    }
}
