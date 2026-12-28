import AppKit
import StickyCore

/// Answers what other programs ask through `sticky` (F-35 to F-37, ADR 0010). The only door they have.
@MainActor
final class AgentDesk {
    private let notes: NotesController
    private var store: NoteStore { notes.store }
    private var listener: AgentListener?
    /// Texts that came from here. Replacing one of these needs no copy of its own, or an assistant that rewrites its note
    /// twenty times would push out every version a person wrote.
    private var written: [UUID: RichText] = [:]
    /// Why the door cannot be opened although it should be.
    private(set) var problem: String?

    init(notes: NotesController) {
        self.notes = notes
        NotificationCenter.default.addObserver(self, selector: #selector(update), name: Preferences.didChange, object: notes.preferences)
        update()
    }

    /// Opens or closes the door as the settings say.
    @objc private func update() {
        guard notes.preferences.agentAccess != .off else {
            stop()
            // Left from a crash. Off means that there is no door.
            AgentListener.removeLeftover(AgentWire.socket(in: store.home))
            problem = nil
            return
        }
        guard listener == nil else { return }
        do {
            listener = try AgentListener(AgentWire.socket(in: store.home)) { [weak self] line in
                let answer = self?.answer(line) ?? .failure("Sticky Note is quitting.")
                // Text, numbers and dates: nothing in it can fail.
                return (try? AgentWire.encode(answer)) ?? Data()
            }
            problem = nil
        } catch {
            let code = (error as? AgentSocket.Failure)?.code ?? EIO
            problem = code == ENAMETOOLONG ? L("The path of the notes folder is too long for this.") : String(cString: strerror(code))
        }
    }

    func stop() {
        listener?.stop()
        listener = nil
    }

    private func answer(_ line: Data) -> AgentAnswer {
        guard line.count <= AgentWire.limit else { return .failure("The text is too long for a note.") }
        guard let request = try? AgentWire.decode(AgentRequest.self, from: line) else {
            return .failure("Sticky Note does not know this request. Is the command newer than the app?")
        }
        return answer(request)
    }

    func answer(_ request: AgentRequest) -> AgentAnswer {
        let access = notes.preferences.agentAccess
        guard access.allows(request.action) else {
            return .failure("The user allows adding notes only. Settings > Assistants in Sticky Note can allow more.")
        }
        // `sticky` and the MCP tools never send these; another program could.
        guard request.limit ?? 1 > 0, request.item ?? 1 > 0 else { return .failure("Numbers begin with 1.") }
        switch request.action {
        case .add: return add(request)
        case .list: return list(store.notes, request.limit, none: "There are no notes.")
        case .search: return list(store.search(request.text ?? ""), request.limit, none: "No note has all of these words.")
        case .status:
            return AgentAnswer(access == .full ? "Sticky Note is running and allows adding, reading and changing notes."
                               : "Sticky Note is running and allows adding notes only.")
        case .append, .replace, .tick, .untick, .remind, .show, .open, .delete: break
        }

        let code = request.note ?? "", ids = store.ids(withCode: code)
        guard let id = ids.first, let note = store[id] else { return .failure("There is no note \(code).") }
        guard ids.count == 1 else { return .failure("Several notes begin with \(code). Give more of the code.") }
        let name = NoteStore.code(of: id)
        guard note.deleted == nil else { return .failure("Note \(name) is in Recently Deleted. The user can restore it in the Library.") }
        switch request.action {
        case .show: return AgentAnswer(Markdown.write(store.body(of: id)), notes: [describe(note, withText: true)])
        case .open:
            notes.present(id)
            return AgentAnswer("Note \(name) is in front.", notes: [describe(note)])
        case .remind: return remind(id, request.when ?? "")
        default: break
        }

        guard !note.isLocked else { return .failure("Note \(name) is locked. The user can unlock it.") }
        // Not only while a word is being composed: OpenKey and EVKey leave no trace of that (F-20).
        guard notes.window(for: id)?.isFocused != true else {
            return .failure("The user is typing in note \(name). Try again in a moment.")
        }
        let body = store.body(of: id)
        switch request.action {
        case .append:
            let text = Markdown.read(request.text ?? "")
            guard !text.string.allSatisfy(\.isWhitespace) else { return .failure("There is no text.") }
            change(id, to: body.appending(text))
            if written[id] == body { written[id] = store.body(of: id) }
            return AgentAnswer("Added to note \(name).")
        case .replace:
            let text = Markdown.read(request.text ?? "")
            guard !text.string.allSatisfy(\.isWhitespace) else { return .failure("There is no text. To delete the note, use delete.") }
            // Unchanged text stays the text of whoever wrote it.
            guard text != body else { return AgentAnswer("Note \(name) has this text already.") }
            let isOwn = written[id] == body
            if isOwn { store.setBody(text, of: id) } else if !store.replaceBody(text, of: id) {
                return .failure("The old text could not be kept among the earlier versions, so note \(name) stays as it is.")
            }
            written[id] = text
            return AgentAnswer("Note \(name) has the new text." + (isOwn || body.isBlank ? "" : " The old one is among its earlier versions."), notes: store[id].map { [describe($0)] })
        case .tick, .untick:
            let number = request.item ?? 0
            guard let text = ListEditing.setItem(number, done: request.action == .tick, in: body.string) else {
                return .failure("Note \(name) has \(ListEditing.progress(in: body.string)?.total ?? 0) items to tick, and no number \(number).")
            }
            change(id, to: RichText(text, spans: body.spans))
            if written[id] == body { written[id] = store.body(of: id) }
            return AgentAnswer("Item \(number) of note \(name) is \(request.action == .tick ? "ticked" : "open").", notes: store[id].map { [describe($0)] })
        default:
            // As the user does it: a recording goes into the text first.
            notes.window(for: id)?.finishText()
            // Not one of the user's own deletions, which they can undo (F-50).
            store.delete(id)
            written[id] = nil
            return AgentAnswer("Note \(name) is in Recently Deleted for 30 days.")
        }
    }

    /// As an edit in the note, when it has a window: what the user can undo there stays (F-35).
    private func change(_ id: UUID, to text: RichText) {
        if notes.window(for: id)?.textView.absorb(text) != true { store.setBody(text, of: id) }
    }

    // MARK: - One by one

    private func add(_ request: AgentRequest) -> AgentAnswer {
        let text = Markdown.read(request.text ?? "")
        guard !text.string.allSatisfy(\.isWhitespace) else { return .failure("There is no text.") }
        var paper: Paper?
        if let name = request.paper {
            guard let known = Paper(rawValue: name.lowercased()) else {
                return .failure("There is no paper \(name). There are \(Paper.allCases.map(\.rawValue).joined(separator: ", ")).")
            }
            paper = known
        }
        // Before the note is made: a wrong time must not leave a note behind that is then added again.
        var reading: ReminderReading?
        if let when = request.when, !when.isEmpty {
            switch read(when) {
            case .success(let known): reading = known
            case .failure(let problem): return problem.answer
            }
        } else {
            // The lines that would offer themselves with a chip (F-21).
            reading = text.string.split(whereSeparator: \.isNewline).lazy.map(String.init).filter(ReminderParser.asksToBeReminded)
                .compactMap { [system] in system.parse($0).map(ReminderReading.init) }.first { !$0.isPast }
        }
        let id = notes.present(text, paper: paper)
        written[id] = text
        var message = "Added note \(NoteStore.code(of: id))."
        if let reading {
            set(reading, for: id)
            message += " It reminds the user \(words(for: reading.reminder))."
        }
        return AgentAnswer(message, notes: store[id].map { [describe($0)] })
    }

    private struct Problem: Error { var answer: AgentAnswer }
    private var system: ReminderSystem { notes.reminders?.system ?? ReminderSystem() }

    private func read(_ when: String) -> Result<ReminderReading, Problem> {
        // Some words speak of a time only in a text that asks to be reminded.
        guard let match = system.parse(when) ?? system.parse("nhắc tôi " + when) ?? system.parse("remind me " + when) else {
            return .failure(Problem(answer: .failure("No time could be read in “\(when)”. Try “tomorrow at 9” or “9h tối mai”.")))
        }
        let reading = ReminderReading(match)
        guard !reading.isPast, reading.due > system.now() else {
            let other = reading.alternative.map { " The next such time is \(words(for: Reminder(due: $0)))." } ?? ""
            return .failure(Problem(answer: .failure("“\(when)” has passed.\(other)")))
        }
        return .success(reading)
    }

    private func remind(_ id: UUID, _ when: String) -> AgentAnswer {
        let name = NoteStore.code(of: id)
        guard !when.isEmpty else {
            notes.reminders?.remove(id)
            return AgentAnswer("Note \(name) has no reminder.")
        }
        switch read(when) {
        case .failure(let problem): return problem.answer
        case .success(let reading):
            set(reading, for: id)
            return AgentAnswer("Note \(name) reminds the user \(words(for: reading.reminder)).", notes: store[id].map { [describe($0)] })
        }
    }

    private func set(_ reading: ReminderReading, for id: UUID) { notes.reminders?.set(reading.reminder, for: id) }

    private func list(_ all: [Note], _ limit: Int?, none: String) -> AgentAnswer {
        let shown = all.prefix(limit ?? 50).map { describe($0) }
        guard !shown.isEmpty else { return AgentAnswer(none, notes: []) }
        let rest = all.count > shown.count ? "\n\(shown.count) of \(all.count) notes." : ""
        return AgentAnswer(AgentAnswer.listing(shown) + rest, notes: shown)
    }

    private func describe(_ note: Note, withText: Bool = false) -> AgentNote {
        let body = store.body(of: note.id), progress = ListEditing.progress(in: body.string)
        return AgentNote(
            code: NoteStore.code(of: note.id), title: store.title(of: note.id), modified: note.modified, paper: note.paper.rawValue,
            isOpen: note.isOpen, isLocked: note.isLocked, reminder: note.remindsAt.map { words(for: Reminder(due: $0, recurrence: note.reminder?.recurrence, early: note.reminder?.early)) },
            done: progress?.done, total: progress?.total, text: withText ? Markdown.write(body) : nil)
    }

    /// The same in every language and region, because programs read it: 2026-12-27 21:00, weekly, 3d before.
    private func words(for reminder: Reminder) -> String {
        let format = Date.VerbatimFormatStyle(
            format: "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
            timeZone: notes.reminders?.system.calendar().timeZone ?? .autoupdatingCurrent, calendar: Calendar(identifier: .gregorian))
        return ([reminder.due.formatted(format)] + (reminder.recurrence.map { [$0.rawValue] } ?? [])
            + (reminder.early.map { [$0.rawValue + " before"] } ?? [])).joined(separator: ", ")
    }
}
