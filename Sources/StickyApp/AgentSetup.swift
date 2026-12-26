import AppKit
import StickyCore

/// What the user gives to another program so that it finds `sticky` (F-37). We change no file of another program.
enum AgentSetup: CaseIterable {
    case claudeCode, claudeDesktop, terminal

    static var command: URL {
        let helper = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/sticky")
        // Without a bundle, in development, it lies beside this program.
        if !FileManager.default.fileExists(atPath: helper.path), let own = Bundle.main.executableURL {
            return own.deletingLastPathComponent().appendingPathComponent("StickyCommand")
        }
        return helper
    }

    func text(command: String = AgentSetup.command.path) -> String {
        // In single quotes a shell changes nothing; the quote itself has to leave them.
        let quoted = "'" + command.replacingOccurrences(of: "'", with: "'\\''") + "'"
        switch self {
        case .claudeCode: return "claude mcp add --scope user sticky-note -- \(quoted) mcp"
        case .claudeDesktop:
            let server = ["mcpServers": ["sticky-note": ["command": command, "args": ["mcp"]] as [String: Any]]]
            // Made of text only.
            let data = try! JSONSerialization.data(withJSONObject: server, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            return String(decoding: data, as: UTF8.self)
        case .terminal: return "sudo mkdir -p /usr/local/bin && sudo ln -sf \(quoted) /usr/local/bin/sticky"
        }
    }

    @MainActor var title: String {
        switch self {
        case .claudeCode: L("Copy Command for Claude Code")
        case .claudeDesktop: L("Copy Setup for Claude Desktop")
        case .terminal: L("Copy Command for Terminal")
        }
    }
    /// What to do with it.
    @MainActor var hint: String {
        switch self {
        case .claudeCode: L("Copied. Paste it in Terminal and press Return.")
        case .claudeDesktop: L("Copied. Paste it into the file that Claude opens with Settings, Developer, Edit Config.")
        case .terminal: L("Copied. Paste it in Terminal and press Return. Then “sticky --help” works everywhere.")
        }
    }
}

extension AgentAccess {
    @MainActor var title: String {
        switch self {
        case .off: L("Off")
        case .add: L("Add notes only")
        case .full: L("Add, read and change notes")
        }
    }
    @MainActor var explanation: String {
        switch self {
        case .off: L("Lets Claude and other programs on this Mac write notes for you.")
        case .add: L("Programs on this Mac can add notes. They get no text of yours.")
        case .full: L("What an assistant reads leaves this Mac if the assistant does, as Claude does.")
        }
    }
}
