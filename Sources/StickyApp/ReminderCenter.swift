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
        /// The early notice of this time, which comes itself later (ADR 0016).
        var notice: Date?
        /// When it repeats, the time after this one. Without an answer until `Next.from`, the reminder moves on to it.
        var again: Next?

        struct Next: Equatable {
            var due: Date
            /// When it asks first: at its early notice if that is still to come, else at the time itself.
            var from: Date
        }
    }

    /// Posted when a note became due, was answered, or the day changed. What the store says is not in it.
    static let timeHasPassed = Notification.Name("ReminderCenter.timeHasPassed")

    let system: ReminderSystem
    private weak var notes: NotesController?
    private(set) var ringing: [UUID: Ring] = [:]
    private var announced: [UUID: [ReminderAnnouncer.Announcement]] = [:]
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
        NotificationCenter.default.post(name: Self.timeHasPassed, object: self)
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
        let new = Reminder(due: due, recurrence: reminder.recurrence, early: reminder.early)
        notes?.store.update(id) { $0.remind(new, now: system.now(), calendar: system.calendar()) }
        system.announcer.askPermission { [weak self] in
            // What was handed over before the answer was refused.
            self?.announced = [:]
            self?.update()
        }
    }

    func remove(_ id: UUID) {
        notes?.store.update(id) { $0.remind(nil, now: system.now(), calendar: system.calendar()) }
    }

    /// After an early notice, the time itself. Then the next time of one that repeats; another one goes.
    func done(_ id: UUID) {
        guard let reminder = notes?.store[id]?.reminder else { return }
        let now = system.now(), calendar = system.calendar()
        if reminder.due > now, ringing[id]?.notice != nil {
            notes?.store.update(id) { $0.snoozed = reminder.due }
            return
        }
        let next = reminder.next(after: max(now, reminder.due), calendar: calendar)
        notes?.store.update(id) { $0.remind(next.map(reminder.moved), now: now, calendar: calendar) }
    }

    /// An early notice is not put off beyond the time it is about.
    func snooze(_ id: UUID, until date: Date) {
        let notice = ringing[id]?.notice
        notes?.store.update(id) { $0.snoozed = notice.map { $0 > system.now() ? min(date, $0) : date } ?? date }
    }

    // MARK: - The clock

    /// Rings what is due, quiets what is not, and sets the one timer for what comes next.
    private func update() {
        guard !isUpdating, let notes else { return }
        isUpdating = true
        defer { isUpdating = false }
        let now = system.now(), calendar = system.calendar()
        var times: [Date] = []
        for note in notes.store.notes.reversed() {
            guard var moment = note.ringsAt(now: now, calendar: calendar) else { continue }
            if moment <= now, let again = ringing[note.id]?.again, again.from <= now {
                notes.store.stepReminder(of: note.id, to: again.due)
                moment = notes.store[note.id]?.ringsAt(now: now, calendar: calendar) ?? again.due
            }
            if moment <= now { ring(note.id, moment, now) } else { times.append(moment) }
            if let ring = ringing[note.id], let later = ring.notice ?? ring.again?.from { times.append(later) }
        }
        for id in ringing.keys where notes.store[id]?.ringsAt(now: now, calendar: calendar).map({ $0 > now }) ?? true { quiet(id) }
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
        let isNotice = moment < reminder.due, calendar = system.calendar()
        let again = isNotice ? nil : reminder.next(after: now, calendar: calendar).map { due in
            let notice = reminder.moved(to: due).notice(calendar: calendar)
            return Ring.Next(due: due, from: notice.map { $0 > now ? min($0, due) : due } ?? due)
        }
        ringing[id] = Ring(moment: moment, isLate: now.timeIntervalSince(moment) > 60, notice: isNotice ? reminder.due : nil, again: again)
        announced[id] = nil
        system.announcer.withdraw(id)
        system.announcer.playSound()
        notes.summon(id)
        notes.window(for: id)?.reminders.refresh()
        NotificationCenter.default.post(name: Self.timeHasPassed, object: self)
    }

    private func quiet(_ id: UUID) {
        ringing[id] = nil
        notes?.dismiss(id)
        notes?.window(for: id)?.reminders.refresh()
    }

    /// Tells the system what it has to announce if this app is not running by then.
    private func announce(_ id: UUID) {
        guard let store = notes?.store else { return }
        let now = system.now(), note = store[id]
        var dates: [Date] = []
        if let rings = note?.ringsAt(now: now, calendar: system.calendar()), let due = note?.remindsAt { dates = rings < due ? [rings, due] : [due] }
        dates.removeAll { $0 <= now }
        guard !dates.isEmpty || announced[id] != nil else { return }
        let new = dates.map { date in
            ReminderAnnouncer.Announcement(date: date, title: store.title(of: id),
                                           body: note?.reminder.map { date < $0.due ? system.text.full($0.due) : "" } ?? "")
        }
        guard new != announced[id] else { return }
        announced[id] = new.isEmpty ? nil : new
        if new.isEmpty { system.announcer.withdraw(id) } else { system.announcer.schedule(id, new) }
    }
}
