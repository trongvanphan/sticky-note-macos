import Foundation

/// The words after `sticky` on a command line.
public enum AgentCommand: Equatable, Sendable {
    case ask(AgentRequest, json: Bool)
    case mcp, help, version
    /// What is wrong with it.
    case wrong(String)

    public static let usage = """
    sticky writes and reads notes of the Sticky Note app, which has to be running.

      sticky add <text>              a new note; "remind me at 9 tomorrow" in it sets a reminder
      sticky append <note> <text>    adds lines to a note
      sticky replace <note> <text>   puts another text in its place; the old one stays among its earlier versions
      sticky tick <note> <n>         ticks the nth item of its checklist; untick takes it back
      sticky remind <note> <when>    "9h tối mai", "every Monday at 9"; "none" takes the reminder away
      sticky list                    all notes, newest edit first
      sticky search <words>          notes with all of these words, in any case, with or without accents
      sticky show <note>             its text
      sticky open <note>             puts it in front on the screen
      sticky delete <note>           to Recently Deleted, where it stays for 30 days
      sticky status                  whether the app answers, and what it allows
      sticky mcp                     serves these commands to an assistant (Model Context Protocol)

    <note> is the code in front of its title in a list. <text> is Markdown: "- [ ] milk" is an item to tick.
    Without <text>, or with "-", it is read from standard input.

      --paper <name>   \(Paper.allCases.map(\.rawValue).joined(separator: ", "))
      --remind <when>  with add
      --limit <n>      with list and search
      --json           data instead of text
      --               what follows is text, also when it begins with a dash

    Settings > Assistants in the app says what this command may do.
    """

    /// `input` reads standard input; `nil` when a person sits at it.
    public static func parse(_ arguments: [String], input: () -> String?) -> AgentCommand {
        var words: [String] = [], options: [String: String] = [:], json = false
        var rest = arguments[...]
        while let word = rest.popFirst() {
            switch word {
            case "--": words += rest; rest = []
            case "--json": json = true
            case "--help", "-h": return .help
            case "--version": return .version
            case "--paper", "--remind", "--limit":
                guard let value = rest.popFirst() else { return .wrong("\(word) needs a value.") }
                options[word] = value
            // A dash and a space begin a list item, not an option.
            case _ where word.hasPrefix("--") && !word.contains(" "): return .wrong("There is no option \(word). See sticky --help.")
            default: words.append(word)
            }
        }
        guard !words.isEmpty else { return .help }
        let name = words.removeFirst()
        switch name {
        case "help": return .help
        case "version": return .version
        case "mcp": return .mcp
        default: break
        }
        guard let action = AgentRequest.Action(rawValue: name) else { return .wrong("There is no command \(name). See sticky --help.") }
        for option in options.keys {
            let fits = switch option {
            case "--limit": action == .list || action == .search
            default: action == .add
            }
            guard fits else { return .wrong("\(option) does not go with \(name).") }
        }

        var request = AgentRequest(action)
        if [.append, .replace, .tick, .untick, .remind, .show, .open, .delete].contains(action) {
            guard !words.isEmpty else { return .wrong("Which note? sticky list shows their codes.") }
            request.note = words.removeFirst()
        }
        var text: String? = words.isEmpty ? nil : words.joined(separator: " ")
        switch action {
        case .add, .append, .replace:
            if text == nil || text == "-" { text = input() }
            guard let text, !text.allSatisfy(\.isWhitespace) else { return .wrong("There is no text.") }
            // Standard input ends with a line break that nobody means.
            request.text = text.hasSuffix("\n") ? String(text.dropLast()) : text
        case .search:
            guard let text else { return .wrong("Search for what?") }
            request.text = text
        case .remind:
            guard let text else { return .wrong("When? Such as: sticky remind \(request.note ?? "") 9pm tomorrow") }
            request.when = text == "none" ? "" : text
        case .tick, .untick:
            guard let item = text.flatMap({ Int($0) }), item > 0 else { return .wrong("Which item? Count from 1.") }
            request.item = item
        case .list, .show, .open, .delete, .status:
            guard text == nil else { return .wrong("\(name) does not take “\(text ?? "")”.") }
        }
        request.paper = options["--paper"]
        request.when = options["--remind"] ?? request.when
        if let limit = options["--limit"] {
            guard let limit = Int(limit), limit > 0 else { return .wrong("--limit needs a number.") }
            request.limit = limit
        }
        return .ask(request, json: json)
    }
}
