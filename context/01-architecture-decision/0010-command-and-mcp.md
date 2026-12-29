# 0010. A command and an MCP server ask the running app, over a socket in the notes folder

- Status: Accepted
- Date: 2026-12-26

## Context
The owner wants Claude Code and similar programs to write notes for them. Such a program works in a terminal, or speaks MCP
(Model Context Protocol) over standard input and output. The app holds every note in memory, holds the folder (N-13), and does
not look at files that others change. So a program that wrote files itself would be seen at the next launch, and could be
overwritten. N-20 says no network code.

## Decision
The bundle has a second small program, `Contents/Helpers/sticky`. It knows no note. It sends one request to the running app over
a Unix socket and prints the answer. `sticky mcp` is the same thing as an MCP server on standard input and output.

- **One implementation.** Words on a command line and a tool call of MCP both become an `AgentRequest` in `StickyCore`; the app
  answers it in one place (`AgentDesk`). `StickyCore` does not import AppKit, so the program is small and starts at once.
- **Off by default.** Settings has one choice: Off, Add notes only, Add, read and change notes. While it is off there is no
  socket at all. With "add only", a program can add a note, add lines to a note whose code it has, and nothing else: it gets
  no text back.
- **Nobody is identified.** The socket is `<home>/control`, mode 0600, so only programs of this user reach it. Those can read the
  notes folder without us, so the setting is about what an assistant is *offered*, not a wall. Documents say so.
- **Nothing is lost.** Before `replace` puts another text in place of one that a person wrote or changed, the present text goes to the
  earlier versions (ADR 0007), whatever their age. Everything else, and an assistant that replaces its own text again, follows the
  ordinary rules there: twenty copies are kept, and twenty-one commands must not push out what a person wrote. Deleting means
  Recently Deleted. There is no command that deletes for good, unlocks, or changes settings. A locked note is refused.
- **A note that has the keyboard is refused** for every change of its text: "try again in a moment". Asking only whether a word is being
  composed is not enough, because OpenKey and EVKey take letters back with Backspaces and leave no trace of that (F-20).
- **The keyboard stays** where it is. A new note comes in front as one from Services does (F-25). `open` shows a note the same way.
- **What it prints is English**, like every command line, and dates are `2026-12-27 21:00`. Settings and the guides are in both languages.
- **Notes are named by code**: the first eight characters of the id. Any unique beginning of four or more works. No match and
  several matches are errors.
- **Text is our Markdown**, in both directions, so a checklist is `- [ ] item`. With `add`, a text that asks for a reminder gets
  it, by the same rules as the chip (F-21), and the answer says for when. A time that has passed is not set, and is said.
- **A request is one line of JSON**, at most 1 MB, and so is the answer; one request per connection. A connection that says
  nothing for five seconds is closed. The app waits with a dispatch source: no polling (N-06).
- **MCP by hand.** JSON-RPC, one message per line, tools only. It speaks 2026-07-28, where every request carries its version, and
  the versions before it, which begin with `initialize` (2025-11-25, 2025-06-18, 2025-03-26, 2024-11-05). A refused request
  is a tool result with `isError`, so that the assistant can read why.
- **The app changes no file of another program.** Settings has buttons that copy the line to set up Claude Code, Claude Desktop or
  the terminal.
- **A second task since version 1.8: `sticky --read-pictures <file>…`** (F-55). It returns the text in the pictures it is given, for the app
  itself. It opens no socket, knows no note and does not depend on the setting above, because no assistant takes part. Vision runs
  here and not in the app because what macOS loads for it takes 50 MB (N-02), which goes away with this program.

## Alternatives considered
| Option | For | Against |
|---|---|---|
| Socket to the running app (chosen) | Seen at once; one writer; every rule of the app holds | Works only while the app runs |
| The program writes files | Works without the app | Two writers; not seen until the next launch; every rule twice |
| Localhost HTTP | MCP knows it | Network code; every web page can try the port |
| URL scheme `sticky://` | Little code | No answer comes back, so no list and no search; web pages can call it |
| AppleScript, App Intents | System-wide | macOS asks for permission per caller; App Intents need Xcode |
| The MCP SDK for Swift | Less to write | A dependency (ADR 0001) for five methods |

## Consequences
- **N-20 stays true, but what an assistant reads leaves the Mac**: it goes to whoever runs the assistant. Settings and the guide say
  that next to the choice.
- Shortcuts of macOS can use it with "Run Shell Script", which is what we offer instead of App Intents.
- A home folder with a very long path has no room for a socket (104 bytes); then the choice cannot be turned on and says why.
- The bundle has two binaries to sign, and `VERSION` is read by both.
