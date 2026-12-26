import AppKit
import StickyCore

/// Connects the daily copies (F-47) with the settings, and asks what to bring back.
@MainActor
final class CopiesDesk {
    let copies: DailyCopies
    private let preferences: Preferences
    private let home: URL
    /// For Settings.
    var onChange: (() -> Void)?
    /// Why the last folder could not be chosen.
    private(set) var problem: String?

    /// Before the windows and anything else that changes notes.
    init(store: NoteStore, preferences: Preferences) {
        self.preferences = preferences
        home = store.home
        copies = DailyCopies(store: store, chosen: preferences.copiesFolder)
        copies.onChange = { [weak self] in self?.onChange?() }
    }

    // MARK: The second place

    var folder: URL? { preferences.copiesFolder }

    func choose(_ folder: URL?) async {
        // Somebody who sees "Sticky Note Copies" there takes it for the folder to choose.
        let folder = folder.map { $0.lastPathComponent == DailyCopies.folderName ? $0.deletingLastPathComponent() : $0 }
        do {
            guard try await copies.choose(folder) else { return }
            preferences.copiesFolder = folder
            problem = nil
        } catch { problem = L("Choose a folder outside the notes folder.") }
        onChange?()
    }

    /// About the copies beside the notes. `last` is the newest one.
    func summary(last: DailyCopies.Day?) -> String {
        switch copies.problem {
        case .failed(let text): return text
        case .incomplete(let count): return Self.incomplete(count)
        case .folderMissing, nil: break
        }
        guard let date = last?.date else { return L("The first copy is made when a note changes.") }
        return String(format: L("Last copy: %@. The last 14 are kept."), Self.text(date))
    }
    /// About the folder the user chose.
    var folderSummary: String {
        if let problem { return problem }
        guard let folder else { return L("Puts them on another disk or in iCloud Drive too.") }
        return switch copies.chosenProblem {
        case nil: String(format: L("Also in “%@”."), folder.lastPathComponent)
        case .folderMissing: String(format: L("“%@” is not there. Copies go only beside the notes until it is back."), folder.lastPathComponent)
        case .incomplete(let count): Self.incomplete(count)
        case .failed(let text): text
        }
    }
    private static func incomplete(_ count: Int) -> String {
        String(format: L("Files that could not be read and are not in the last copy: %ld. No old copy is removed."), count)
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        formatter.doesRelativeDateFormatting = true
        return formatter
    }()
    static func text(_ date: Date) -> String { formatter.string(from: date) }

    // MARK: Bringing back

    /// A folder that is slow to answer gives time for a second click.
    private var isAsking = false

    /// `finished` when notes came back.
    func askAndBringBack(finished: @escaping () -> Void) async {
        guard !isAsking else { return }
        isAsking = true
        let days = await copies.days()
        let silence = copies.isSecondSilent ? L("The second folder does not answer, so its copies are missing here.") : nil
        guard !days.isEmpty else {
            await tell(L("There is no copy yet"), silence ?? L("The first copy is made when a note changes."))
            isAsking = false
            return
        }
        let (alert, menu) = Self.question(days)
        if let silence { alert.informativeText += "\n\n" + silence }
        NSApp.activate(ignoringOtherApps: true)
        let answer = await Self.run(alert)
        // Not later: a folder that hangs while notes come back must not lock the command.
        isAsking = false
        let day = days[max(0, menu.indexOfSelectedItem)]
        switch answer {
        case .alertFirstButtonReturn: await bringBack(day, reopens: false, finished: finished)
        case .alertSecondButtonReturn: NSWorkspace.shared.activateFileViewerSelecting([day.folder])
        default: Activation.shared.giveBack(closing: alert.window)
        }
    }

    static func question(_ days: [DailyCopies.Day]) -> (NSAlert, NSPopUpButton) {
        let alert = NSAlert()
        alert.messageText = L("Bring back notes from which day?")
        alert.informativeText = L("Notes that are gone come back into the Library. Notes you still have, also in Recently Deleted, stay as they are.")
        let menu = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 230, height: 25))
        for day in days {
            // Not `addItem(withTitle:)`, which removes one with the same title.
            menu.menu?.addItem(NSMenuItem(title: (day.date.map(text) ?? day.name) + (day.mac.map { " (\($0))" } ?? ""), action: nil, keyEquivalent: ""))
        }
        menu.setAccessibilityLabel(L("Day"))
        alert.accessoryView = menu
        alert.addButton(withTitle: L("Bring Back"))
        alert.addButton(withTitle: L("Show in Finder"))
        // AppKit gives Escape only to a button that is called "Cancel" in English.
        alert.addButton(withTitle: L("Cancel")).keyEquivalent = "\u{1b}"
        return (alert, menu)
    }

    /// Names the day that was offered, until the user answers: the store has made a new notes folder by then, and the Mac may be
    /// restarted first. A newer copy could be one of the new folder.
    static func offerMark(in home: URL) -> URL { home.appendingPathComponent("offer-copy") }

    /// The notes folder is not there, but copies of it are. `otherwise` when the user starts with nothing.
    func offerNewest(_ day: DailyCopies.Day, otherwise: @escaping () -> Void) async {
        let mark = Self.offerMark(in: home)
        // Without it the offer is made only once.
        try? Data(day.name.utf8).write(to: mark)
        let alert = NSAlert()
        alert.messageText = L("Your notes are gone, but there is a copy")
        alert.informativeText = String(format: L("The notes folder is missing. The newest copy is from %@."), day.date.map(Self.text) ?? day.name)
        alert.addButton(withTitle: L("Bring Back"))
        alert.addButton(withTitle: L("Start Without Them")).keyEquivalent = "\u{1b}"
        NSApp.activate(ignoringOtherApps: true)
        guard await Self.run(alert) == .alertFirstButtonReturn else {
            try? FileManager.default.removeItem(at: mark) // At worst it asks again.
            Activation.shared.giveBack(closing: alert.window)
            return otherwise()
        }
        await bringBack(day, reopens: true, finished: {})
        // It said what is missing, and the command in the menu stays.
        try? FileManager.default.removeItem(at: mark)
        Activation.shared.giveBack(closing: alert.window)
    }

    private func bringBack(_ day: DailyCopies.Day, reopens: Bool, finished: () -> Void) async {
        do {
            let outcome = try await copies.bringBack(day, reopens: reopens)
            if outcome.restored > 0 { finished() }
            // They are on the screen.
            if reopens, outcome.unreadable == 0, outcome.restored > 0 { return }
            let (title, text) = Self.report(outcome)
            await tell(title, text)
        } catch { await tell(L("The notes could not be brought back"), error.localizedDescription) }
    }

    static func report(_ outcome: DailyCopies.Outcome) -> (title: String, text: String) {
        let title = switch (outcome.restored, outcome.unreadable) {
        case (0, 0): L("No note is missing")
        case (0, _): L("The notes could not be brought back")
        case (1, _): L("1 note is back")
        case (let count, _): String(format: L("%ld notes are back"), count)
        }
        var text = outcome.restored > 0 ? [L("You find them in the Library.")] : []
        if outcome == .init() { text = [L("Every note in this copy is still here, or in Recently Deleted.")] }
        if outcome.unreadable > 0 {
            text.append(String(format: L("Notes that could not be read: %ld. They stay in the copy, and you can try again or choose another day."), outcome.unreadable))
        }
        return (title, text.joined(separator: "\n"))
    }

    /// From the run loop: inside a task, nothing else on the main thread would go on while the alert is up, such as saving.
    private static func run(_ alert: NSAlert) async -> NSApplication.ModalResponse {
        await withCheckedContinuation { done in
            RunLoop.main.perform { MainActor.assumeIsolated { done.resume(returning: alert.runModal()) } }
        }
    }

    private func tell(_ title: String, _ text: String) async {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        NSApp.activate(ignoringOtherApps: true)
        _ = await Self.run(alert)
        Activation.shared.giveBack(closing: alert.window)
    }
}
