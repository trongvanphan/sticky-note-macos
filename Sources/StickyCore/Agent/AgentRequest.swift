import Foundation

/// What another program may do with the notes (F-37, ADR 0010).
public enum AgentAccess: String, CaseIterable, Sendable {
    case off
    /// Adds notes, and lines to a note whose code it has. Gets no text back.
    case add
    case full

    public func allows(_ action: AgentRequest.Action) -> Bool {
        switch self {
        case .off: false
        case .add: [.add, .append, .status].contains(action)
        case .full: true
        }
    }
}

/// One thing that `sticky` asks of the running app. Travels as one line of JSON.
public struct AgentRequest: Codable, Equatable, Sendable {
    public enum Action: String, Codable, CaseIterable, Sendable {
        case add, append, replace, tick, untick, remind, list, search, show, open, delete, status
    }

    public var action: Action
    /// The code of a note: the beginning of its id.
    public var note: String?
    /// Markdown, or the words to search for.
    public var text: String?
    public var paper: String?
    /// "9h tối mai", "every Monday at 9". Empty takes the reminder away.
    public var when: String?
    /// Which item of a checklist, from 1.
    public var item: Int?
    public var limit: Int?

    public init(
        _ action: Action, note: String? = nil, text: String? = nil, paper: String? = nil, when: String? = nil,
        item: Int? = nil, limit: Int? = nil
    ) {
        (self.action, self.note, self.text, self.paper) = (action, note, text, paper)
        (self.when, self.item, self.limit) = (when, item, limit)
    }
}

/// A note as another program sees it.
public struct AgentNote: Codable, Equatable, Sendable {
    public var code: String
    public var title: String
    public var modified: Date
    public var paper: String
    public var isOpen: Bool
    public var isLocked: Bool
    public var reminder: String?
    /// Ticked and total items of its checklists.
    public var done: Int?
    public var total: Int?
    /// Markdown. Only when one note was asked for.
    public var text: String?

    public init(
        code: String, title: String, modified: Date, paper: String, isOpen: Bool, isLocked: Bool, reminder: String? = nil,
        done: Int? = nil, total: Int? = nil, text: String? = nil
    ) {
        (self.code, self.title, self.modified, self.paper) = (code, title, modified, paper)
        (self.isOpen, self.isLocked, self.reminder) = (isOpen, isLocked, reminder)
        (self.done, self.total, self.text) = (done, total, text)
    }
}

public struct AgentAnswer: Codable, Equatable, Sendable {
    /// What was done or asked for, as text, or why it was not.
    public var message: String
    public var isError: Bool
    /// The same as data.
    public var notes: [AgentNote]?

    public init(_ message: String, isError: Bool = false, notes: [AgentNote]? = nil) {
        (self.message, self.isError, self.notes) = (message, isError, notes)
    }
    public static func failure(_ message: String) -> AgentAnswer { AgentAnswer(message, isError: true) }

    /// One line per note, for a terminal and for an assistant.
    public static func listing(_ notes: [AgentNote]) -> String {
        notes.map { note in
            var parts = [note.code, note.title]
            if let done = note.done, let total = note.total { parts.append("[\(done)/\(total)]") }
            if let reminder = note.reminder { parts.append("(reminder \(reminder))") }
            if note.isLocked { parts.append("(locked)") }
            return parts.joined(separator: "  ")
        }.joined(separator: "\n")
    }
}

/// How requests and answers are written.
public enum AgentWire {
    /// Of a request or an answer, in bytes.
    public static let limit = 1_000_000

    public static func encode(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: data)
    }

    /// The socket of the app that holds this folder.
    public static func socket(in home: URL) -> URL { home.appendingPathComponent("control") }
}

extension NoteStore {
    /// Characters of an id that name a note in a command.
    public static let codeLength = 8
    public static func code(of id: UUID) -> String { String(id.uuidString.prefix(codeLength)).lowercased() }

    /// The notes, also deleted ones, whose id begins like this. Fewer than four characters name nothing.
    public func ids(withCode code: String) -> [UUID] {
        let code = code.uppercased()
        guard code.count >= 4 else { return [] }
        return (notes + deletedNotes).map(\.id).filter { $0.uuidString.hasPrefix(code) }
    }
}

extension RichText {
    /// With `other` on lines of its own at the end.
    public func appending(_ other: RichText) -> RichText {
        guard !string.isEmpty else { return other }
        let start = string + (string.hasSuffix("\n") ? "" : "\n")
        let offset = (start as NSString).length
        return RichText(start + other.string, spans: spans + other.spans.map {
            var span = $0
            span.range.location += offset
            return span
        })
    }
}
