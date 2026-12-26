import Foundation
import Testing
@testable import StickyCore

struct AgentCommandTests {
    private func parse(_ line: String..., input: String? = nil) -> AgentCommand { AgentCommand.parse(line) { input } }

    @Test func wordsBecomeRequests() {
        #expect(parse("add", "Họp", "9h") == .ask(.init(.add, text: "Họp 9h"), json: false))
        #expect(parse("add", "Milk", "--paper", "sky", "--remind", "9pm") == .ask(.init(.add, text: "Milk", paper: "sky", when: "9pm"), json: false))
        #expect(parse("append", "3f2a", "- [ ] báo giá") == .ask(.init(.append, note: "3f2a", text: "- [ ] báo giá"), json: false))
        #expect(parse("tick", "3f2a", "2", "--json") == .ask(.init(.tick, note: "3f2a", item: 2), json: true))
        #expect(parse("remind", "3f2a", "9h", "tối", "mai") == .ask(.init(.remind, note: "3f2a", when: "9h tối mai"), json: false))
        #expect(parse("remind", "3f2a", "none") == .ask(.init(.remind, note: "3f2a", when: ""), json: false))
        #expect(parse("search", "hợp", "đồng", "--limit", "3") == .ask(.init(.search, text: "hợp đồng", limit: 3), json: false))
        #expect(parse("list") == .ask(.init(.list), json: false))
    }

    @Test func textComesFromStandardInput() {
        #expect(parse("add", input: "a\nb\n") == .ask(.init(.add, text: "a\nb"), json: false))
        #expect(parse("replace", "3f2a", "-", input: "x") == .ask(.init(.replace, note: "3f2a", text: "x"), json: false))
        #expect(parse("add") == .wrong("There is no text."))
        #expect(parse("add", input: "  \n") == .wrong("There is no text."))
    }

    @Test func aDashCanBeText() {
        #expect(parse("add", "--", "--paper") == .ask(.init(.add, text: "--paper"), json: false))
        #expect(parse("add", "- [ ] milk") == .ask(.init(.add, text: "- [ ] milk"), json: false))
        #expect(parse("add", "-- signed") == .ask(.init(.add, text: "-- signed"), json: false))
    }

    @Test(arguments: [
        ["ad", "x"], ["add", "x", "--colour", "red"], ["add", "x", "--paper"], ["append"], ["append", "3f2a"], ["tick", "3f2a"], ["tick", "3f2a", "0"],
        ["tick", "3f2a", "two"], ["remind", "3f2a"], ["search"], ["show"], ["show", "3f2a", "4b"], ["list", "--limit", "x"], ["list", "--paper", "sky"],
    ]) func whatIsWrongIsSaid(_ line: [String]) {
        guard case .wrong(let text) = AgentCommand.parse(line, input: { nil }) else { Issue.record("\(line) was accepted"); return }
        #expect(!text.isEmpty)
    }

    @Test func helpNamesEveryAction() {
        #expect(parse() == .help)
        #expect(parse("--help") == .help)
        #expect(parse("mcp") == .mcp)
        for action in AgentRequest.Action.allCases { #expect(AgentCommand.usage.contains(action.rawValue)) }
    }

    @Test func requestsSurviveTheWire() throws {
        let request = AgentRequest(.add, text: "a\n“b” 🎉", paper: "sky", when: "9h", item: 1, limit: 2)
        let line = try AgentWire.encode(request)
        #expect(!line.contains(10))
        #expect(try AgentWire.decode(AgentRequest.self, from: line) == request)
    }
}

struct AgentAccessTests {
    @Test func addingGivesNothingBack() {
        for action in AgentRequest.Action.allCases {
            #expect(!AgentAccess.off.allows(action))
            #expect(AgentAccess.full.allows(action))
        }
        #expect(AgentRequest.Action.allCases.filter(AgentAccess.add.allows) == [.add, .append, .status])
    }
}

struct AgentTextTests {
    @Test func appendedTextKeepsItsStyles() {
        let text = Markdown.read("**a**\n- [ ] b").appending(Markdown.read("*c* d"))
        #expect(Markdown.write(text) == "**a**\n- [ ] b\n*c* d")
        #expect(Markdown.write(Markdown.read("a\n").appending(Markdown.read("**b**"))) == "a\n**b**")
        #expect(RichText().appending(RichText("x")) == RichText("x"))
    }

    @Test func itemsAreCountedOverTheWholeText() {
        let text = "x\n☐ a\n\t☑ b\n• c\n☐ d"
        #expect(ListEditing.setItem(3, done: true, in: text) == "x\n☐ a\n\t☑ b\n• c\n☑ d")
        #expect(ListEditing.setItem(2, done: false, in: text) == "x\n☐ a\n\t☐ b\n• c\n☐ d")
        #expect(ListEditing.setItem(1, done: false, in: text) == text)
        #expect(ListEditing.setItem(4, done: true, in: text) == nil)
        #expect(ListEditing.setItem(0, done: true, in: text) == nil)
    }

    @Test func linksToNotesAreFileNames() {
        let id = UUID()
        #expect(Markdown.noteID(ofLink: Markdown.link(toNote: id)) == id)
        #expect(Markdown.noteID(ofLink: "../x/\(id.uuidString).md") == nil)
        #expect(Markdown.noteID(ofLink: "readme.md") == nil)
        #expect(Markdown.noteID(ofLink: "https://a.b/\(id.uuidString).md") == nil)
    }
}

@MainActor struct NoteLinkExportTests {
    @Test func linksNameTheExportedFiles() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("StickyLinks-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let store = try NoteStore(home: home.appendingPathComponent("home"))
        func link(_ text: String, _ id: UUID) -> RichText {
            RichText(text, spans: [.init(range: NSRange(location: 0, length: (text as NSString).length), link: Markdown.link(toNote: id))])
        }
        let first = store.create(Note(), body: RichText("Mua sắm (Tết)")), second = store.create(Note(), body: RichText("mua sắm (tết)"))
        let gone = store.create(Note(), body: RichText("Xoá"))
        store.delete(gone.id)
        _ = store.create(Note(), body: link("A", first.id).appending(link("B", second.id)).appending(link("C", gone.id)))
        let folder = home.appendingPathComponent("out")
        #expect(try store.export(to: folder) == 3)
        let lines = try String(contentsOf: folder.appendingPathComponent("A.md"), encoding: .utf8).components(separatedBy: "\n")
        for (line, text) in zip(lines, ["Mua sắm (Tết)", "mua sắm (tết)"]) {
            let address = try #require(line.split(separator: "(", maxSplits: 1).last?.dropLast())
            let name = try #require(String(address).removingPercentEncoding)
            #expect(try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8) == text, "\(line)")
        }
        #expect(lines[2] == "C")
    }

    /// The disk takes ß and ss for the same.
    @Test func noNoteIsWrittenOverAnother() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("StickyNames-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let store = try NoteStore(home: home.appendingPathComponent("home"))
        for title in ["Straße", "Strasse", "STRASSE", "ﬁn", "fin", "Tết", "Tết".decomposedStringWithCanonicalMapping] { _ = store.create(Note(), body: RichText(title)) }
        let folder = home.appendingPathComponent("out")
        #expect(try store.export(to: folder) == 7)
        let texts = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).map { try String(contentsOf: $0, encoding: .utf8) }
        #expect(texts.count == 7 && texts.allSatisfy { !$0.isEmpty })
    }

    @Test func stateOfVersionThreeComesBack() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("StickyState-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        var store: NoteStore? = try NoteStore(home: home)
        let id = try #require(store?.create(Note(pattern: .squares, app: "com.apple.Safari"), body: RichText("a")).id)
        store?.flush()
        store = nil
        let note = try NoteStore(home: home)[id]
        #expect(note?.pattern == .squares && note?.app == "com.apple.Safari")
    }
}

struct AgentMCPTests {
    private final class Asked: @unchecked Sendable { var requests: [AgentRequest] = [] }
    private let asked = Asked()
    private func server(_ answer: AgentAnswer = AgentAnswer("done")) -> AgentMCP {
        AgentMCP(version: "1.4.0") { [asked] in asked.requests.append($0); return answer }
    }
    private func send(_ json: String, to server: AgentMCP) throws -> [String: Any]? {
        try server.answer(Data(json.utf8)).map { try #require(try JSONSerialization.jsonObject(with: $0) as? [String: Any]) }
    }
    private static let meta = #""_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}"#

    @Test(arguments: [("2025-06-18", "2025-06-18"), ("2024-11-05", "2024-11-05"), ("2099-01-01", "2025-11-25")])
    func theHandshakeOfOlderClients(_ asked: String, _ given: String) throws {
        let server = server()
        let answer = try #require(try send(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"\#(asked)","capabilities":{}}}"#, to: server))
        let result = try #require(answer["result"] as? [String: Any])
        #expect(result["protocolVersion"] as? String == given)
        #expect((result["serverInfo"] as? [String: Any])?["version"] as? String == "1.4.0")
        #expect(result["resultType"] == nil)
        #expect(try send(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#, to: server) == nil)
    }

    @Test func aClientOfTodayDiscovers() throws {
        let answer = try #require(try send(#"{"jsonrpc":"2.0","id":"a","method":"server/discover","params":{\#(Self.meta)}}"#, to: server()))
        let result = try #require(answer["result"] as? [String: Any])
        #expect(answer["id"] as? String == "a")
        #expect(result["resultType"] as? String == "complete")
        #expect(result["supportedVersions"] as? [String] == ["2026-07-28"])
        #expect(result["ttlMs"] as? Int != nil)
        #expect(result["cacheScope"] as? String == "public")
    }

    @Test func aVersionThatIsNotSpokenIsNamed() throws {
        let line = #"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2030-01-01","io.modelcontextprotocol/clientCapabilities":{}}}}"#
        let error = try #require(try send(line, to: server())?["error"] as? [String: Any])
        #expect(error["code"] as? Int == -32022)
        #expect((error["data"] as? [String: Any])?["requested"] as? String == "2030-01-01")
    }

    @Test func everyActionHasATool() throws {
        let answer = try #require(try send(#"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#, to: server()))
        let tools = try #require((answer["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        #expect(tools.count == 10)
        for tool in tools {
            #expect((tool["inputSchema"] as? [String: Any])?["type"] as? String == "object")
            #expect((tool["description"] as? String)?.isEmpty == false)
        }
    }

    private func call(_ name: String, _ arguments: String, _ answer: AgentAnswer = AgentAnswer("done")) throws -> (text: String, isError: Bool) {
        let message = try send(#"{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"\#(name)","arguments":\#(arguments)}}"#, to: server(answer))
        let result = try #require(message?["result"] as? [String: Any])
        let content = try #require(result["content"] as? [[String: Any]])
        return (try #require(content.first?["text"] as? String), result["isError"] as? Bool == true)
    }

    @Test func callsBecomeRequests() throws {
        _ = try call("add_note", #"{"text":"Milk","paper":"sky","remind":"9pm"}"#)
        _ = try call("tick_item", #"{"note":"3f2a9c1e","item":2,"done":false}"#)
        _ = try call("search_notes", #"{"words":"hợp đồng","limit":3}"#)
        _ = try call("list_notes", "{}")
        #expect(asked.requests == [
            .init(.add, text: "Milk", paper: "sky", when: "9pm"), .init(.untick, note: "3f2a9c1e", item: 2),
            .init(.search, text: "hợp đồng", limit: 3), .init(.list),
        ])
    }

    @Test func aRefusalCanBeReadByTheAssistant() throws {
        let refused = try call("read_note", #"{"note":"3f2a"}"#, .failure("no"))
        #expect(refused.text == "no" && refused.isError)
        #expect(try call("read_note", "{}").isError)
        #expect(try call("tick_item", #"{"note":"3f2a","item":"2"}"#).isError)
        #expect(try call("add_note", #"{"text":"x","color":"red"}"#).isError)
        #expect(asked.requests == [.init(.show, note: "3f2a")])
    }

    @Test(arguments: [
        ("{", -32700), ("{}", -32600), ("[]", -32600), (#"{"jsonrpc":"2.0","id":1,"method":"resources/list"}"#, -32601),
        (#"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"rm"}}"#, -32602),
        (#"{"jsonrpc":"2.0","id":1,"method":"server/discover"}"#, -32602),
    ]) func nonsenseGetsAnError(_ line: String, _ code: Int) throws {
        #expect((try send(line, to: server())?["error"] as? [String: Any])?["code"] as? Int == code)
    }

    @Test func aBatchGetsOneAnswer() throws {
        let data = try #require(server().answer(Data(#"[{"jsonrpc":"2.0","id":1,"method":"ping"},{"jsonrpc":"2.0","method":"x"}]"#.utf8)))
        #expect((try JSONSerialization.jsonObject(with: data) as? [[String: Any]])?.count == 1)
    }
}

struct AgentSocketTests {
    private func place() -> URL { URL(fileURLWithPath: "/tmp/sticky-" + UUID().uuidString.prefix(8)) }

    @Test func asksAndIsAnswered() async throws {
        let file = place()
        let listener = try AgentListener(file) { $0 + Data("!".utf8) }
        defer { listener.stop() }
        let mode = try #require(try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int)
        #expect(mode == 0o600)
        let long = Data(repeating: 65, count: 900_000)
        for line in [Data("hello".utf8), long] {
            // The answer waits for the main thread, which other tests share: many seconds on a slow machine.
            let answer = try await Task.detached { try AgentSocket.ask(file, line, patience: 60) }.value
            #expect(answer == line + Data("!".utf8))
        }
    }

    @Test func isGoneWhenItStops() throws {
        let file = place()
        let listener = try AgentListener(file) { $0 }
        listener.stop()
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(throws: AgentSocket.Failure(code: ENOENT)) { try AgentSocket.ask(file, Data("x".utf8), patience: 1) }
    }

    @Test func replacesWhatACrashLeftButNoFile() throws {
        let file = place()
        defer { unlink(file.path) }
        // A socket nobody listens to any more.
        let first = try AgentListener(file) { $0 }
        try FileManager.default.moveItem(atPath: file.path, toPath: file.path + "x")
        first.stop()
        try FileManager.default.moveItem(atPath: file.path + "x", toPath: file.path)
        // It is closed on another thread, a while later on a slow machine. Until then a question gets no answer.
        var failure: AgentSocket.Failure?
        for _ in 0..<60 where failure?.code != ECONNREFUSED {
            failure = #expect(throws: AgentSocket.Failure.self) { try AgentSocket.ask(file, Data("x".utf8), patience: 1) }
        }
        #expect(failure?.code == ECONNREFUSED)
        try AgentListener(file) { $0 }.stop()

        try Data("mine".utf8).write(to: file)
        #expect(throws: AgentSocket.Failure(code: EEXIST)) { try AgentListener(file) { $0 } }
        #expect(try Data(contentsOf: file) == Data("mine".utf8))
    }

    @Test func aPathWithoutRoomIsRefused() {
        let file = URL(fileURLWithPath: "/tmp/" + String(repeating: "x", count: 120))
        #expect(throws: AgentSocket.Failure(code: ENAMETOOLONG)) { try AgentListener(file) { $0 } }
    }
}
