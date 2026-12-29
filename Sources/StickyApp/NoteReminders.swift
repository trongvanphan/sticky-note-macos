import AppKit
import StickyCore

/// A time that was understood, as it is shown before it is set.
struct ReminderReading: Equatable {
    var due: Date
    var recurrence: Recurrence?
    var early: EarlyNotice?
    var isLunar = false
    var isPast = false
    /// What else the words can mean.
    var alternative: Date?
    var isAlternativeLunar = false

    init(due: Date) { self.due = due }

    init(_ match: ReminderMatch) {
        due = match.reminder.due
        recurrence = match.reminder.recurrence
        early = match.reminder.early
        isLunar = match.isLunar
        isPast = match.isPast
        alternative = match.alternative
        isAlternativeLunar = match.isAlternativeLunar
    }

    /// With the other meaning in front. One that has passed is of no use any more.
    var swapped: ReminderReading {
        guard let alternative else { return self }
        var other = self
        (other.due, other.alternative) = (alternative, isPast ? nil : due)
        (other.isLunar, other.isAlternativeLunar) = (isAlternativeLunar, isLunar)
        other.isPast = false
        return other
    }

    var reminder: Reminder { Reminder(due: due, recurrence: recurrence, early: early) }

    /// What can still be promised: "họp 3h, nhắc trước 2 tiếng", said at two, has no early notice, and its other reading at night has one.
    @MainActor func early(_ system: ReminderSystem) -> EarlyNotice? {
        guard recurrence == nil, let notice = reminder.notice(calendar: system.calendar()) else { return early }
        return notice > system.now() ? early : nil
    }
}

/// Everything about reminders in one note window: the bell in the header, the chip that offers to set one, the banner of
/// one that is due, and the form.
@MainActor
final class NoteReminders: NSObject {
    /// What the line with the cursor asks for.
    private struct Offer {
        /// Where its line starts.
        var line: Int
        var phrase: String
        var reading: ReminderReading
    }

    private unowned let window: NoteWindow
    /// Due, and not looked at yet: above every window, on every space.
    var isCalling = false
    /// Due, and on the screen though the notes are hidden.
    var isSummoned = false
    /// It takes the keyboard from the note, which must not sink under other windows for that.
    private(set) var panel: ReminderPanel?
    private var offer: Offer?
    /// Phrases that were set or dismissed, and on which day: tomorrow, "9h mai" is another time.
    private var settled: [String: Date] = [:]

    init(window: NoteWindow) {
        self.window = window
        super.init()
        let badge = window.noteView.header.reminderBadge
        badge.target = window
        badge.action = #selector(NoteWindow.remindMe(_:))
        NotificationCenter.default.addObserver(
            self, selector: #selector(selectionChanged), name: NSTextView.didChangeSelectionNotification, object: window.textView)
    }

    private var center: ReminderCenter? { window.reminderCenter }
    private var system: ReminderSystem { center?.system ?? ReminderSystem() }
    /// Draws what the store and the clock say.
    func refresh() {
        guard let note = window.note else { return }
        let view = window.noteView, text = system.text, ring = center?.ringing[window.id]
        view.header.setReminder(note.remindsAt.map(text.short), isDue: ring != nil)
        if let activity = window.controller?.voice.activity(in: window.id) {
            let bar = view.footer as? VoiceBar ?? VoiceBar()
            bar.button.target = window
            bar.button.action = #selector(NoteWindow.stopVoice)
            bar.activity = activity
            view.footer = bar
        } else if let ring {
            let banner = view.footer as? ReminderBanner ?? makeBanner()
            banner.text = ring.notice.map { String(format: L("Coming up · %@"), text.short($0)) } ?? (ring.isLate ? String(format: L("Late · %@"), text.short(ring.moment)) : text.time(ring.moment))
            view.footer = banner
        } else if let state = window.controller?.pictures.copy(in: window.id) {
            let bar = view.footer as? PictureBar ?? PictureBar()
            bar.button.target = window
            bar.button.action = #selector(NoteWindow.dismissPictureCopy)
            bar.state = state
            view.footer = bar
        } else if let offer, window.isFocused, offer.line == window.textView.currentLine.range.location {
            let chip = view.footer as? ReminderChip ?? makeChip()
            chip.show(offer.reading.due, early: offer.reading.early(system), text)
            view.footer = chip
        } else {
            view.footer = nil
        }
    }

    // MARK: - When it is due

    private func makeBanner() -> ReminderBanner {
        let banner = ReminderBanner()
        banner.doneButton.target = window
        banner.doneButton.action = #selector(NoteWindow.finishReminder)
        banner.snoozeButton.target = self
        banner.snoozeButton.action = #selector(showSnoozeMenu)
        return banner
    }

    var isDue: Bool { center?.ringing[window.id] != nil }

    @objc private func showSnoozeMenu(_ sender: NSButton) {
        snoozeMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 4), in: sender)
    }

    func snoozeMenu() -> NSMenu { Snooze.menu(target: window) }

    func finish() { if isDue { center?.done(window.id) } }

    func remove() { center?.remove(window.id) }

    func snooze(_ snooze: Snooze) {
        if isDue, let date = snooze.date(system.times) { center?.snooze(window.id, until: date) }
    }

    // MARK: - The chip

    /// Looks at the line with the cursor, when the user has changed the text.
    func textChanged() {
        // In the middle of a word that an input method is putting together, nothing is known yet.
        guard !window.textView.hasMarkedText() else { return }
        let had = offer != nil
        offer = findOffer()
        if had || offer != nil { refresh() }
    }

    /// By an earlier version, or by another program: nobody asked for a reminder in this text.
    func textReplaced() {
        offer = nil
        refresh()
    }

    private func findOffer() -> Offer? {
        guard center != nil else { return nil }
        let line = window.textView.currentLine
        // A line is read in 0.03 ms, a very long one in more; nobody asks for a reminder in a pasted page.
        guard line.kind != .done, line.range.length <= 400 else { return nil }
        let words = (window.textView.string as NSString).substring(with: line.range)
        guard ReminderParser.asksToBeReminded(words), let match = system.parse(words) else { return nil }
        var reading = ReminderReading(match)
        if reading.isPast { reading = reading.swapped }
        let phrase = Self.phrase(match, in: words)
        guard !reading.isPast, !isSettled(phrase), !isSet(reading.reminder, namesDay: match.namesDay) else { return nil }
        return Offer(line: line.range.location, phrase: phrase, reading: reading)
    }

    /// Whether the note's reminder has all that `new` says.
    private func isSet(_ new: Reminder, namesDay: Bool) -> Bool {
        guard let old = window.note?.reminder else { return false }
        // "Cách ngày 8h", read again on the day between: today's words do not know which days it counts.
        if !namesDay, case .everyDays = new.recurrence, new.recurrence == old.recurrence, [nil, old.early].contains(new.early), old.due > new.due,
           system.calendar().dateComponents([.hour, .minute], from: old.due) == system.calendar().dateComponents([.hour, .minute], from: new.due) {
            return true
        }
        return old.due == new.due && [nil, old.recurrence].contains(new.recurrence) && [nil, old.early].contains(new.early)
    }

    private static func phrase(_ match: ReminderMatch, in text: String) -> String { (text as NSString).substring(with: match.range) }

    private func isSettled(_ phrase: String) -> Bool {
        settled[phrase.lowercased()].map { system.calendar().isDate($0, inSameDayAs: system.now()) } ?? false
    }
    private func settle(_ phrase: String) {
        settled[phrase.lowercased()] = system.now()
        offer = nil
    }

    private func makeChip() -> ReminderChip {
        let chip = ReminderChip()
        chip.button.target = self
        chip.button.action = #selector(takeOffer)
        chip.dismissButton.target = self
        chip.dismissButton.action = #selector(dismissOffer)
        return chip
    }

    @objc func takeOffer() {
        guard let offer else { return }
        // "In 15 minutes" was clicked half an hour later: the new time is shown first.
        guard offer.reading.due > system.now() else { return textChanged() }
        // A note has one reminder. The form shows the one that would be replaced.
        guard window.note?.reminder == nil else { return openForm(phrase: offer.phrase, reading: offer.reading) }
        set(offer.reading, phrase: offer.phrase)
    }

    @objc func dismissOffer() {
        guard let offer else { return }
        settle(offer.phrase)
        refresh()
    }

    @objc private func selectionChanged() { if offer != nil { refresh() } }

    private func set(_ reading: ReminderReading, phrase: String?) {
        if let phrase { settle(phrase) }
        center?.set(reading.reminder, for: window.id)
        refresh()
    }

    // MARK: - The form

    /// From the bell, about the reminder there is; from a menu or the keyboard, about the line with the cursor.
    func openForm(fromBell: Bool) {
        if let offer, !fromBell { return openForm(phrase: offer.phrase, reading: offer.reading) }
        guard !fromBell, window.note?.isCollapsed == false else { return openForm(phrase: nil, reading: nil) }
        let text = window.textView.string as NSString, selection = window.textView.selectedRange()
        let range = selection.length > 0 ? selection : window.textView.currentLine.range
        let words = range.length <= 400 ? text.substring(with: range) : ""
        let match = system.parse(words)
        // The line this reminder was made from has nothing new to say.
        let isKnown = match.map { isSet($0.reminder, namesDay: $0.namesDay) } ?? true
        openForm(phrase: isKnown ? nil : match.map { Self.phrase($0, in: words) }, reading: nil)
    }

    private func openForm(phrase: String?, reading: ReminderReading?) {
        guard panel == nil, let center, let note = window.note, let desktop = window.desktop else { return }
        window.textView.commitComposition()
        let form = ReminderForm(system: system, look: window.textView.look, current: note)
        form.onSet = { [weak self, weak form] reading in
            let words = form?.phrase
            self?.closeForm(returnsFocus: true)
            self?.set(reading, phrase: words)
        }
        form.onRemove = { [weak self] in
            guard let self else { return }
            closeForm(returnsFocus: true)
            center.remove(window.id)
        }
        form.fill(phrase ?? "", reading: reading)
        let panel = ReminderPanel(form: form)
        panel.onClose = { [weak self] in self?.closeForm(returnsFocus: $0) }
        self.panel = panel
        window.updateLevel()
        let anchor = NSPoint(x: window.frame.minX + 8, y: window.frame.maxY - Metrics.headerHeight - 2)
        panel.place(at: anchor, in: desktop.screens().first { $0.contains(anchor) })
        desktop.focus(panel)
        panel.makeFirstResponder(form.field)
        form.field.currentEditor()?.selectAll(nil)
        system.announcer.isDenied { [weak form] in form?.isDenied = $0 }
    }

    /// `returnsFocus` false is for a click elsewhere, or a note that goes.
    func closeForm(returnsFocus: Bool) {
        guard let panel else { return }
        self.panel = nil
        window.desktop?.hide(panel)
        panel.close()
        if returnsFocus, window.isShown {
            window.controller?.focus(window)
        } else {
            // After this click: it may have been one on the note itself.
            DispatchQueue.main.async { [weak window] in
                if let window, !window.isFocused { window.controller?.keyboardLeft(window) }
            }
        }
        window.updateLevel()
    }
}

extension NoteWindow {
    func remindMe(_ sender: Any?) { reminders.openForm(fromBell: sender is ReminderBadge) }
    func finishReminder(_ sender: Any?) { reminders.finish() }
    func removeReminder(_ sender: Any?) { reminders.remove() }
    func snoozeReminder(_ sender: NSMenuItem) { Snooze(rawValue: sender.tag).map(reminders.snooze) }
}

/// How long a reminder that is due can be put off.
enum Snooze: Int, CaseIterable {
    case tenMinutes, oneHour, tomorrow

    func date(_ times: ReminderTimes) -> Date? {
        switch self {
        case .tenMinutes: times.inTenMinutes
        case .oneHour: times.inOneHour
        case .tomorrow: times.tomorrow
        }
    }

    /// Without a target it is for the focused note.
    @MainActor static func menu(target: AnyObject?) -> NSMenu {
        let menu = NSMenu(title: L("Snooze"))
        let nine = ReminderText.nineOClock
        for (snooze, title) in [(tenMinutes, L("10 Minutes")), (oneHour, L("1 Hour")), (tomorrow, String(format: L("Tomorrow, %@"), nine))] {
            menu.add(title, #selector(NoteActions.snoozeReminder), target: target).tag = snooze.rawValue
        }
        return menu
    }
}
