import AppKit
import StickyCore

/// What reminders need from the system. Tests put a clock and a timer of their own in its place.
@MainActor
struct ReminderSystem {
    var now: () -> Date = { Date() }
    var calendar: () -> Calendar = { .autoupdatingCurrent }
    /// Runs the action once, at that time or shortly after, never before. Returns how to call it off.
    var wake: @MainActor (Date, @escaping @MainActor () -> Void) -> @MainActor () -> Void = Self.timer
    var announcer = ReminderAnnouncer.none
    var isMonthFirst = ReminderText.regionIsMonthFirst
    var uses24Hours = ReminderText.regionUses24Hours

    /// Dates in words, as of now.
    var text: ReminderText {
        ReminderText(now: now(), calendar: calendar(), isMonthFirst: isMonthFirst, uses24Hours: uses24Hours)
    }
    var times: ReminderTimes { ReminderTimes(now: now(), calendar: calendar()) }
    func parse(_ text: String) -> ReminderMatch? {
        ReminderParser.parse(text, now: now(), calendar: calendar(), monthFirst: isMonthFirst)
    }

    private static func timer(_ date: Date, _ action: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
        let timer = Timer(fire: date, interval: 0, repeats: false) { _ in MainActor.assumeIsolated(action) }
        timer.tolerance = 1
        // Also while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        return { timer.invalidate() }
    }
}

/// Watches the reminders of all notes and brings a note forward when its time has come (F-21, ADR 0006).
///
/// The files hold what is still to be done: a reminder stays in its note until somebody answers it. What is on the screen
/// follows from that and the clock, so a restart in the middle of it, or a Mac that slept, needs no code of its own.
@MainActor
final class ReminderCenter {
    /// A reminder that is due and has no answer yet.
    struct Ring: Equatable {
        var moment: Date
        /// It came more than a minute after its time: the app was closed, or the Mac slept.
        var isLate: Bool
        /// When it repeats, the time after this one. Without an answer until then, it asks again.
        var again: Date?
    }
    private struct Announcement: Equatable { var date: Date, title: String }

    let system: ReminderSystem
    private weak var notes: NotesController?
    private(set) var ringing: [UUID: Ring] = [:]
    private var announced: [UUID: Announcement] = [:]
    private var timer: (date: Date, cancel: @MainActor () -> Void)?
    private var isUpdating = false

    /// The controller keeps it. Nothing rings before `start`.
    init(notes: NotesController, system: ReminderSystem = ReminderSystem()) {
        self.notes = notes
        self.system = system
        notes.reminders = self
    }

    /// Called once, when the notes are on the screen.
    func start() {
        notes?.store.observe(self) { [weak self] in self?.storeChanged($0) }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(clockMoved), name: NSWorkspace.didWakeNotification, object: nil)
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange, .NSCalendarDayChanged] {
            NotificationCenter.default.addObserver(self, selector: #selector(clockMoved), name: name, object: nil)
        }
        timeChanged()
    }

    /// Some of these notifications come on another thread.
    @objc private nonisolated func clockMoved() { Task { @MainActor in timeChanged() } }

    /// The clock is not where the timer thinks it is, or a day is over and "Sat 21:00" has become "21:00".
    func timeChanged() {
        timer?.cancel()
        timer = nil
        update()
        for note in notes?.store.notes ?? [] where note.reminder != nil { notes?.window(for: note.id)?.reminders.refresh() }
    }

    private func storeChanged(_ change: NoteStore.Change) {
        switch change {
        // Its title may be another one. Typing in a note without a reminder costs nothing here.
        case .body(let id): announce(id)
        case .created, .state, .removed: update()
        }
    }

    // MARK: - Answers

    func set(_ reminder: Reminder, for id: UUID) {
        // The file holds whole seconds.
        let due = Date(timeIntervalSince1970: reminder.due.timeIntervalSince1970.rounded(.down))
        notes?.store.update(id) {
            $0.reminder = Reminder(due: due, recurrence: reminder.recurrence)
            $0.snoozed = nil
        }
        system.announcer.askPermission { [weak self] in
            // What was handed over before the answer was refused.
            self?.announced = [:]
            self?.update()
        }
    }

    func remove(_ id: UUID) {
        notes?.store.update(id) {
            $0.reminder = nil
            $0.snoozed = nil
        }
    }

    /// The next time of one that repeats; another one goes.
    func done(_ id: UUID) {
        guard let reminder = notes?.store[id]?.reminder else { return }
        let next = reminder.next(after: max(system.now(), reminder.due), calendar: system.calendar())
        notes?.store.update(id) {
            $0.reminder = next.map { Reminder(due: $0, recurrence: reminder.recurrence) }
            $0.snoozed = nil
        }
    }

    func snooze(_ id: UUID, until date: Date) { notes?.store.update(id) { $0.snoozed = date } }

    // MARK: - The clock

    /// Rings what is due, quiets what is not, and sets the one timer for what comes next.
    private func update() {
        guard !isUpdating, let notes else { return }
        isUpdating = true
        defer { isUpdating = false }
        let now = system.now()
        var times: [Date] = []
        for note in notes.store.notes.reversed() {
            guard var moment = note.remindsAt else { continue }
            if moment <= now, let again = ringing[note.id]?.again, again <= now {
                notes.store.update(note.id) {
                    $0.reminder?.due = again
                    $0.snoozed = nil
                }
                moment = again
            }
            if moment <= now { ring(note.id, moment, now) } else { times.append(moment) }
            if let again = ringing[note.id]?.again { times.append(again) }
        }
        for id in ringing.keys where notes.store[id]?.remindsAt.map({ $0 > now }) ?? true { quiet(id) }
        for id in Set(notes.store.notes.map(\.id)).union(announced.keys) { announce(id) }

        let next = times.min()
        guard next != timer?.date else { return }
        timer?.cancel()
        timer = next.map { date in
            (date, system.wake(date) { [weak self] in
                self?.timer = nil
                self?.update()
            })
        }
    }

    private func ring(_ id: UUID, _ moment: Date, _ now: Date) {
        guard ringing[id]?.moment != moment, let notes, let reminder = notes.store[id]?.reminder else { return }
        ringing[id] = Ring(moment: moment, isLate: now.timeIntervalSince(moment) > 60,
                           again: reminder.next(after: now, calendar: system.calendar()))
        announced[id] = nil
        system.announcer.withdraw(id)
        system.announcer.playSound()
        notes.summon(id)
        notes.window(for: id)?.reminders.refresh()
    }

    private func quiet(_ id: UUID) {
        ringing[id] = nil
        notes?.dismiss(id)
        notes?.window(for: id)?.reminders.refresh()
    }

    /// Tells the system what it has to announce if this app is not running by then.
    private func announce(_ id: UUID) {
        guard let store = notes?.store else { return }
        let date = store[id]?.remindsAt.flatMap { $0 > system.now() ? $0 : nil }
        guard date != nil || announced[id] != nil else { return }
        let new = date.map { Announcement(date: $0, title: store.title(of: id)) }
        guard new != announced[id] else { return }
        announced[id] = new
        if let new { system.announcer.schedule(id, new.date, new.title) } else { system.announcer.withdraw(id) }
    }
}
