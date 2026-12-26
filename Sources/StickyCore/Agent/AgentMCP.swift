import Foundation

/// An MCP server without its input and output: one message in, at most one out (ADR 0010).
///
/// Speaks the protocol of 2026-07-28, where each request names its version, and those before, which begin with `initialize`.
public struct AgentMCP {
    static let modern = "2026-07-28"
    static let legacy = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
    private typealias Object = [String: Any]

    private struct Refusal: Error {
        var code: Int
        var message: String
        /// The version that was asked for and is not spoken here.
        var requested: String?
    }

    let version: String
    let ask: (AgentRequest) -> AgentAnswer

    public init(version: String, ask: @escaping (AgentRequest) -> AgentAnswer) {
        self.version = version
        self.ask = ask
    }

    /// `nil` for what needs no answer.
    public func answer(_ line: Data) -> Data? {
        guard let message = try? JSONSerialization.jsonObject(with: line) else {
            return encode(failure(NSNull(), Refusal(code: -32700, message: "Not JSON")))
        }
        // Several messages at once: only in 2025-03-26.
        if let batch = message as? [Any], !batch.isEmpty {
            let answers = batch.compactMap(answer(to:))
            return answers.isEmpty ? nil : encode(answers)
        }
        return answer(to: message).flatMap(encode)
    }

    private func encode(_ object: Any) -> Data? {
        // Only values that came from JSON or are written below, so this cannot fail.
        try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
    }

    private func failure(_ id: Any, _ refusal: Refusal) -> Object {
        var error: Object = ["code": refusal.code, "message": refusal.message]
        if let requested = refusal.requested { error["data"] = ["supported": [Self.modern], "requested": requested] as Object }
        return ["jsonrpc": "2.0", "id": id, "error": error]
    }

    private func answer(to message: Any) -> Object? {
        guard let message = message as? Object, let method = message["method"] as? String else {
            // An answer to something we never asked is nobody's request.
            if let object = message as? Object, object["result"] != nil || object["error"] != nil { return nil }
            return failure(NSNull(), Refusal(code: -32600, message: "Not a request"))
        }
        // A notification.
        guard let id = message["id"], !(id is NSNull) else { return nil }
        do {
            return ["jsonrpc": "2.0", "id": id, "result": try result(of: method, message["params"] as? Object ?? [:])]
        } catch let refusal as Refusal {
            return failure(id, refusal)
        } catch { return failure(id, Refusal(code: -32603, message: "\(error)")) }
    }

    private var info: Object { ["name": "sticky-note", "title": "Sticky Note", "version": version] }
    private static let instructions = """
        Sticky notes on the user's Mac desktop. Write short notes: the first line is the title. Text is Markdown; "- [ ] item" can be \
        ticked by the user. A note you add appears on the screen at once. Notes are named by an eight-character code.
        """

    private func result(of method: String, _ params: Object) throws -> Object {
        let meta = params["_meta"] as? Object
        let asked = meta?["io.modelcontextprotocol/protocolVersion"] as? String
        if let asked {
            guard asked == Self.modern else {
                throw Refusal(code: -32022, message: "Unsupported protocol version", requested: asked)
            }
            guard meta?["io.modelcontextprotocol/clientCapabilities"] is Object else {
                throw Refusal(code: -32602, message: "_meta has no io.modelcontextprotocol/clientCapabilities")
            }
        }
        /// What every result has since 2026-07-28, and what those that may be kept have.
        func complete(_ result: Object, isKept: Bool = false) -> Object {
            guard asked != nil else { return result }
            var result = result
            result["resultType"] = "complete"
            result["_meta"] = ["io.modelcontextprotocol/serverInfo": info]
            if isKept { result.merge(["ttlMs": 3_600_000, "cacheScope": "public"]) { $1 } }
            return result
        }
        switch method {
        case "initialize":
            let version = (params["protocolVersion"] as? String).flatMap { Self.legacy.contains($0) ? $0 : nil } ?? Self.legacy[0]
            return ["protocolVersion": version, "capabilities": ["tools": Object()], "serverInfo": info, "instructions": Self.instructions]
        case "server/discover":
            guard asked != nil else { throw Refusal(code: -32602, message: "_meta has no io.modelcontextprotocol/protocolVersion") }
            return complete(["supportedVersions": [Self.modern], "capabilities": ["tools": Object()], "instructions": Self.instructions], isKept: true)
        case "ping": return complete([:])
        case "tools/list": return complete(["tools": Self.tools.map(\.description)], isKept: true)
        case "tools/call":
            guard let tool = Self.tools.first(where: { $0.name == params["name"] as? String }) else {
                throw Refusal(code: -32602, message: "Unknown tool: \(params["name"] ?? "none")")
            }
            // Wrong arguments are told to the assistant, which can do better the next time.
            let answer: AgentAnswer
            switch tool.request(params["arguments"] as? Object ?? [:]) {
            case .success(let request): answer = ask(request)
            case .failure(let problem): answer = .failure(problem.text)
            }
            return complete(["content": [["type": "text", "text": answer.message]], "isError": answer.isError])
        default: throw Refusal(code: -32601, message: "Method not found: \(method)")
        }
    }

    // MARK: Tools

    private struct Problem: Error { var text: String }

    private struct Tool {
        enum Hint { case reads, adds, changes }
        var name: String, title: String, about: String
        var action: AgentRequest.Action
        var hint: Hint
        /// Name, whether it is required, and what it is.
        var fields: [(name: String, isRequired: Bool, about: String)]

        private static func type(of field: String) -> String {
            switch field {
            case "item", "limit": "integer"
            case "done": "boolean"
            default: "string"
            }
        }

        var description: Object {
            var properties: Object = [:]
            for field in fields {
                var property: Object = ["type": Self.type(of: field.name), "description": field.about]
                if field.name == "paper" { property["enum"] = Paper.allCases.map(\.rawValue) }
                if Self.type(of: field.name) == "integer" { property["minimum"] = 1 }
                properties[field.name] = property
            }
            return [
                "name": name, "title": title, "description": about,
                "inputSchema": ["type": "object", "properties": properties, "required": fields.filter(\.isRequired).map(\.name),
                                "additionalProperties": false] as Object,
                "annotations": ["readOnlyHint": hint == .reads, "destructiveHint": hint == .changes, "openWorldHint": false],
            ]
        }

        func request(_ arguments: Object) -> Result<AgentRequest, Problem> {
            // Some clients send null for what they leave out.
            let arguments = arguments.filter { !($0.value is NSNull) }
            for name in arguments.keys where !fields.contains(where: { $0.name == name }) {
                return .failure(Problem(text: "\(self.name) has no argument “\(name)”."))
            }
            for field in fields where arguments[field.name] != nil || field.isRequired {
                let value = arguments[field.name]
                let fits = switch Self.type(of: field.name) {
                case "integer": value as? Int ?? 0 > 0
                case "boolean": value is Bool
                default: value is String
                }
                guard fits else { return .failure(Problem(text: "\(name) needs “\(field.name)”: \(field.about)")) }
            }
            func text(_ name: String) -> String? { arguments[name] as? String }
            var request = AgentRequest(
                action, note: text("note"), text: text("text") ?? text("words"), paper: text("paper"),
                when: text("when") ?? text("remind"), item: arguments["item"] as? Int, limit: arguments["limit"] as? Int)
            if arguments["done"] as? Bool == false { request.action = .untick }
            return .success(request)
        }
    }

    private static let note = (name: "note", isRequired: true, about: "The code of the note, such as 3f2a9c1e.")
    private static let limit = (name: "limit", isRequired: false, about: "At most this many notes; 50 if left out.")

    private static let tools: [Tool] = [
        Tool(name: "add_note", title: "Add a note", about: "Puts a new sticky note on the user's desktop and returns its code.", action: .add, hint: .adds, fields: [
            ("text", true, "Markdown. The first line is the title. \"- [ ] item\" is an item to tick."),
            ("paper", false, "The colour of the paper. Leave it out unless the user names one."),
            ("remind", false, "When to remind the user, in English or Vietnamese words: \"tomorrow at 9\", \"9h tối mai\", \"every Monday at 8\".")]),
        Tool(name: "append_to_note", title: "Add to a note", about: "Adds lines at the end of a note.", action: .append, hint: .adds, fields: [
            note, ("text", true, "Markdown.")]),
        Tool(name: "replace_note", title: "Rewrite a note", about: "Puts another text in place of the whole text of a note. Read the note first. "
             + "The old text stays among the note's earlier versions.", action: .replace, hint: .changes, fields: [note, ("text", true, "The whole new text, in Markdown.")]),
        Tool(name: "tick_item", title: "Tick an item", about: "Ticks or unticks one item of a note's checklist.", action: .tick, hint: .adds, fields: [
            note, ("item", true, "Which item, counted from 1 over the whole note."), ("done", false, "false takes the tick away.")]),
        Tool(name: "set_reminder", title: "Set a reminder", about: "Sets or replaces the reminder of a note.", action: .remind, hint: .adds, fields: [
            note, ("when", true, "English or Vietnamese words: \"tomorrow at 9\", \"9h tối mai\". Empty takes the reminder away.")]),
        Tool(name: "list_notes", title: "List notes", about: "Codes and titles of the notes, newest edit first.", action: .list, hint: .reads, fields: [limit]),
        Tool(name: "search_notes", title: "Search notes", about: "Notes that contain all of the words. Case and accents do not matter.", action: .search, hint: .reads, fields: [
            ("words", true, "The words."), limit]),
        Tool(name: "read_note", title: "Read a note", about: "The text of a note, in Markdown.", action: .show, hint: .reads, fields: [note]),
        Tool(name: "open_note", title: "Show a note", about: "Brings a note to the front on the user's screen.", action: .open, hint: .adds, fields: [note]),
        Tool(name: "delete_note", title: "Delete a note", about: "Moves a note to Recently Deleted, where the user can restore it for 30 days.", action: .delete, hint: .changes, fields: [note]),
    ]
}
