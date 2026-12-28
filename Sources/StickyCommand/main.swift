import Foundation
import StickyCore

// `sticky`: hands one request to the running app and prints its answer (ADR 0010). Knows nothing about notes.

func ask(_ request: AgentRequest) -> AgentAnswer {
    do {
        let line = try AgentWire.encode(request)
        guard line.count <= AgentWire.limit else { return .failure("The text is too long for a note.") }
        let answer = try AgentSocket.ask(AgentWire.socket(in: NoteStore.defaultHome), line)
        return try AgentWire.decode(AgentAnswer.self, from: answer)
    } catch let failure as AgentSocket.Failure where failure.code == ENOENT || failure.code == ECONNREFUSED {
        return .failure("Sticky Note does not answer. Open the app, then choose in Settings > Assistants what other programs may do.")
    } catch let failure as AgentSocket.Failure {
        return .failure("Sticky Note does not answer: \(String(cString: strerror(failure.code))).")
    } catch {
        return .failure("The answer of Sticky Note cannot be read. Is this command as new as the app?")
    }
}

/// The one of the app this file lies in: Contents/Helpers/sticky.
let version: String = {
    let contents = Bundle.main.executableURL?.resolvingSymlinksInPath().deletingLastPathComponent().deletingLastPathComponent()
    let info = contents.flatMap { NSDictionary(contentsOf: $0.appendingPathComponent("Info.plist")) }
    return info?["CFBundleShortVersionString"] as? String ?? "development"
}()

func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

if CommandLine.arguments.dropFirst().first == "--read-pictures" {
    readPictures(CommandLine.arguments.dropFirst(2))
    exit(0)
}

let command = AgentCommand.parse(Array(CommandLine.arguments.dropFirst())) {
    isatty(STDIN_FILENO) == 1 ? nil : String(data: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8)
}
switch command {
case .help: print(AgentCommand.usage)
case .version: print(version)
case .wrong(let problem): fail(problem, code: 2)
case .mcp:
    let server = AgentMCP(version: version, ask: ask)
    while let line = readLine() {
        guard !line.isEmpty, let answer = server.answer(Data(line.utf8)) else { continue }
        FileHandle.standardOutput.write(answer + [10])
    }
case .ask(let request, let json):
    let answer = ask(request)
    if json {
        // Made of nothing but text, numbers and dates.
        let data = try! AgentWire.encode(answer)
        FileHandle.standardOutput.write(data + [10])
        exit(answer.isError ? 1 : 0)
    }
    if answer.isError { fail(answer.message, code: 1) }
    print(answer.message)
}
