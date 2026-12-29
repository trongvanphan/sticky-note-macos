import AppKit
import Testing
@testable import StickyCore
@testable import StickyApp

/// A test desk with a clock that moves only when told, and a record of what the system was asked to announce.
@MainActor
final class ReminderDesk {
    @MainActor final class State {
        var now = at("2026-12-25 22:00")
        var timer: (date: Date, action: @MainActor () -> Void)?
        var timersSet = 0
        var scheduled: [UUID: String] = [:]
        var asked = 0
        var isAllowed = true
        var sounds = 0
    }
    let desk: TestDesk
    let state = State()
    let center: ReminderCenter
    var store: NoteStore { desk.store }

    init(_ prepare: (NoteStore) -> Void = { _ in }) throws {
        desk = try TestDesk()
        let state = state
        prepare(desk.store)
        desk.notes.start()
        var system = ReminderSystem(now: { state.now }, calendar: { hanoi }, isMonthFirst: false, uses24Hours: true)
        system.wake = { date, action in
            state.timer = (date, action)
            state.timersSet += 1
            return { state.timer = nil }
        }
        system.announcer = ReminderAnnouncer(
            schedule: { state.scheduled[$0] = $1.map { "\($0.title) \(ReminderDesk.clock($0.date) ?? "")" + ($0.isNotice ? " for \($0.body)" : "") }.joined(separator: " | ") },
            withdraw: { state.scheduled[$0] = nil },
            askPermission: { state.asked += 1; if state.isAllowed { $0() } },
            isDenied: { $0(!state.isAllowed) },
            playSound: { state.sounds += 1 })
        center = ReminderCenter(notes: desk.notes, system: system)
        center.start()
    }

    static func clock(_ date: Date?) -> String? {
        date.map { ($0 + 7 * 3600).formatted(.iso8601).replacingOccurrences(of: "T", with: " ").dropLast(4).description }
    }
    /// What the timer waits for.
    var next: String? { Self.clock(state.timer?.date) }

    /// Time passes; the timer goes off when it is reached.
    func wait(until time: String) {
        state.now = at(time)
        while let timer = state.timer, timer.date <= state.now {
            state.timer = nil
            timer.action()
        }
    }
    /// Time passes while the Mac sleeps.
    func sleep(until time: String) {
        state.now = at(time)
        center.timeChanged()
    }

    func note(_ text: String = "Họp", due: String? = nil, repeats: Recurrence? = nil, layer: Layer = .desktop,
              isOpen: Bool = true, isCollapsed: Bool = false) -> UUID {
        store.create(Note(layer: layer, isOpen: isOpen, isCollapsed: isCollapsed,
                          reminder: due.map { Reminder(due: at($0), recurrence: repeats) }), body: RichText(text)).id
    }
    func due(_ id: UUID) -> String? { Self.clock(store[id]?.reminder?.due) }
    func banner(_ id: UUID) -> ReminderBanner? { desk.notes.window(for: id)?.noteView.footer as? ReminderBanner }
    func chip(_ id: UUID) -> ReminderChip? { desk.notes.window(for: id)?.noteView.footer as? ReminderChip }
}

@MainActor @Suite struct ReminderCenterTests {
    /// ADR 0015: the next time is the same reminder.
    @Test func doneKeepsWhatOnlyALaterVersionReads() throws {
        let desk = try ReminderDesk()
        let id = desk.note()
        desk.store.update(id) { $0.reminder = Reminder(json: ["due": at("2026-12-26 09:00").formatted(.iso8601), "repeat": "daily", "sound": "bell"]) }
        desk.wait(until: "2026-12-26 09:00")
        desk.center.done(id)
        #expect(desk.due(id) == "2026-12-27 09:00" && desk.store[id]?.reminder?.json["sound"] as? String == "bell")
    }

    private let desktopLevel = Int(CGWindowLevelForKey(.desktopIconWindow)) + 1

    @Test func thereIsOneTimerForTheNextTime() throws {
        let desk = try ReminderDesk()
        #expect(desk.next == nil)
        let first = desk.note(due: "2026-12-26 21:00")
        #expect(desk.next == "2026-12-26 21:00")
        let second = desk.note(due: "2026-12-26 09:00")
        #expect(desk.next == "2026-12-26 09:00")
        // What does not change the next time leaves the timer alone.
        let count = desk.state.timersSet
        desk.store.update(first) { $0.paper = .sky }
        desk.store.setBody(RichText("khác"), of: first)
        #expect(desk.state.timersSet == count)
        desk.store.delete(second)
        #expect(desk.next == "2026-12-26 21:00")
        desk.center.remove(first)
        #expect(desk.next == nil)
    }

    @Test func aDueNoteComesForwardWithoutTheKeyboard() throws {
        let desk = try ReminderDesk()
        let writing = try desk.desk.window(desk.desk.notes.newNote())
        let id = desk.note(due: "2026-12-25 22:30")
        let window = try desk.desk.window(id)
        #expect(window.level.rawValue == desktopLevel && window.collectionBehavior.contains(.stationary))
        desk.wait(until: "2026-12-25 22:30:01")
        #expect(window.level == .floating && !window.collectionBehavior.contains(.stationary))
        #expect(desk.desk.frontWindow == ObjectIdentifier(window))
        #expect(!window.isFocused && writing.isFocused)
        #expect(!window.canBecomeKey)
        #expect(desk.banner(id)?.text == "22:30")
        #expect(desk.state.sounds == 1)
        #expect(window.noteView.header.reminderBadge.isDue)

        desk.banner(id)?.doneButton.performClick(nil)
        #expect(desk.store[id]?.reminder == nil)
        #expect(desk.banner(id) == nil)
        #expect(window.level.rawValue == desktopLevel)
        #expect(window.noteView.header.reminderBadge.isHidden)
        #expect(!window.isFocused)
    }

    @Test func itStaysLiftedUntilTheUserClicksIntoIt() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-25 22:30"), window = try desk.desk.window(id)
        desk.wait(until: "2026-12-25 22:30")
        desk.desk.clickElsewhere()
        #expect(window.level == .floating)
        desk.desk.click(window)
        desk.desk.clickElsewhere()
        #expect(window.level.rawValue == desktopLevel)
        // Looking is no answer.
        #expect(desk.banner(id) != nil)
        #expect(desk.due(id) == "2026-12-25 22:30")
    }

    @Test func aClosedCollapsedNoteOpensAndExpands() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-25 22:30", isOpen: false, isCollapsed: true)
        #expect(desk.desk.notes.window(for: id) == nil)
        desk.wait(until: "2026-12-25 22:30")
        #expect(desk.desk.isVisible(try desk.desk.window(id)))
        #expect(desk.store[id]?.isCollapsed == false)
        #expect(desk.banner(id) != nil)
    }

    @Test func aDeletedNoteIsSilent() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-25 22:30")
        desk.store.delete(id)
        #expect(desk.next == nil && desk.state.scheduled.isEmpty)
        desk.sleep(until: "2026-12-25 23:00")
        #expect(desk.state.sounds == 0)
        #expect(desk.store[id]?.isOpen == false)
    }

    @Test func itShowsThoughAllNotesAreHidden() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-25 22:30"), other = desk.note()
        desk.desk.notes.hideAll()
        desk.wait(until: "2026-12-25 22:30")
        #expect(desk.desk.isVisible(try desk.desk.window(id)))
        #expect(!desk.desk.isVisible(try desk.desk.window(other)))
        desk.center.done(id)
        #expect(!desk.desk.isVisible(try desk.desk.window(id)))
    }

    @Test func aNoteAmongTheWindowsOfOneSpaceShowsOnAll() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-25 22:30", layer: .normal), window = try desk.desk.window(id)
        #expect(!window.collectionBehavior.contains(.canJoinAllSpaces))
        desk.wait(until: "2026-12-25 22:30")
        #expect(window.collectionBehavior.contains(.canJoinAllSpaces))
        desk.center.done(id)
        #expect(!window.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(window.level == .normal)
    }

    /// Peek in between, which takes the keyboard to the note, changes nothing.
    @Test(arguments: [false, true]) func aNoteThatWasCoveredIsCoveredAgainAfterTheAnswer(peeks: Bool) throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-25 22:30", layer: .normal), window = try desk.desk.window(id), other = 7
        let note = desk.desk.number(window)
        desk.desk.raiseOther(other)
        #expect(desk.desk.normalWindows == [other, note])
        desk.wait(until: "2026-12-25 22:30")
        #expect(window.level == .floating)
        if peeks {
            desk.desk.notes.togglePeek()
            desk.desk.notes.togglePeek()
        }
        desk.center.done(id)
        #expect(window.level == .normal)
        #expect(desk.desk.normalWindows == [other, note])
    }

    @Test func severalAtOnceAllComeForward() throws {
        let desk = try ReminderDesk()
        let ids = [desk.note(due: "2026-12-25 22:30"), desk.note(due: "2026-12-25 22:30"), desk.note(due: "2026-12-25 22:31")]
        desk.wait(until: "2026-12-25 22:31")
        for id in ids {
            #expect(try desk.desk.window(id).level == .floating)
            #expect(desk.banner(id) != nil)
        }
    }

    // MARK: Closing, hiding, Peek

    @Test func closingANoteWithoutTextKeepsItsReminder() throws {
        let desk = try ReminderDesk()
        let id = desk.note("", due: "2026-12-25 23:00")
        try desk.desk.window(id).closeNote(nil)
        #expect(desk.store[id]?.isOpen == false && desk.store[id]?.deleted == nil)
        #expect(desk.next == "2026-12-25 23:00" && desk.state.scheduled[id] != nil)
        desk.wait(until: "2026-12-25 23:00")
        #expect(desk.banner(id) != nil)
    }

    @Test func closingADueNoteAnswersIt() throws {
        let desk = try ReminderDesk()
        let once = desk.note(due: "2026-12-25 22:30"), daily = desk.note(due: "2026-12-25 22:30", repeats: .daily)
        desk.wait(until: "2026-12-25 22:30")
        for id in [once, daily] { try desk.desk.window(id).closeNote(nil) }
        #expect(desk.store[once]?.reminder == nil && desk.store[once]?.isOpen == false)
        #expect(desk.due(daily) == "2026-12-26 22:30")
        desk.center.timeChanged()
        #expect(desk.desk.notes.window(for: once) == nil && desk.desk.notes.window(for: daily) == nil)
    }

    @Test(arguments: [false, true]) func theFormGoesWithTheNotes(peeks: Bool) throws {
        let desk = try ReminderDesk()
        let id = desk.note(), window = try desk.desk.window(id)
        if peeks { desk.desk.notes.togglePeek() } else { desk.desk.click(window) }
        window.remindMe(nil)
        let panel = try #require(window.reminders.panel)
        if peeks { desk.desk.notes.togglePeek() } else { desk.desk.notes.hideAll() }
        #expect(window.reminders.panel == nil && !desk.desk.isVisible(panel))
        #expect(!window.isFocused)
        #expect(window.level.rawValue == desktopLevel)
    }

    @Test func theFormStaysInFrontOfItsNoteWhenThatIsDue() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-25 22:30"), window = try desk.desk.window(id)
        window.remindMe(nil)
        let panel = try #require(window.reminders.panel)
        desk.wait(until: "2026-12-25 22:30")
        #expect(desk.desk.frontWindow == ObjectIdentifier(panel))
    }

    @Test func aReminderCanBeRemovedFromTheMenu() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-26 09:00"), window = try desk.desk.window(id)
        let item = try #require(window.moreMenu().items.first { $0.title == "Remove Reminder" })
        #expect(window.validateMenuItem(item))
        window.removeReminder(item)
        #expect(desk.store[id]?.reminder == nil)
        #expect(!window.validateMenuItem(item))
        #expect(!window.moreMenu().items.contains { $0.title == "Remove Reminder" })
    }

    @Test func anOldReminderDoesNotMoveANoteAfterPeek() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-25 22:30", layer: .normal), window = try desk.desk.window(id), other = 7
        let note = desk.desk.number(window)
        desk.desk.raiseOther(other)
        desk.wait(until: "2026-12-25 22:30")
        #expect(desk.desk.normalWindows == [other])
        desk.desk.click(window)
        desk.desk.clickElsewhere()
        #expect(desk.desk.normalWindows == [note, other])
        desk.desk.notes.togglePeek()
        desk.desk.notes.togglePeek()
        #expect(desk.desk.normalWindows == [note, other])
    }

    @Test func aNoteFromAServiceIsOnItsLayerWhileInUse() throws {
        let desk = try TestDesk()
        desk.preferences.newNoteLayer = .normal
        desk.notes.present(RichText("chọn"))
        let window = try desk.window(try #require(desk.store.notes.first).id)
        #expect(window.level == .floating)
        desk.click(window)
        #expect(window.level == .normal, "lowered later, it would land in front of the app the user went to")
    }

    @Test func anOfferGoesWithTheTextItWasReadFrom() throws {
        let desk = try ReminderDesk()
        let id = desk.note(), window = try desk.desk.window(id)
        desk.desk.click(window)
        window.textView.selectAll(nil)
        window.textView.insertText("nhắc tôi 9h tối mai", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(desk.chip(id) != nil)
        desk.store.setBody(RichText("bản cũ"), of: id)
        #expect(desk.chip(id) == nil)
        window.reminders.takeOffer()
        #expect(desk.store[id]?.reminder == nil)
    }

    @Test func anEarlyNoticeAddedToALineThatIsSetIsOffered() throws {
        let desk = try ReminderDesk()
        let id = desk.note(), window = try desk.desk.window(id)
        desk.desk.click(window)
        window.textView.selectAll(nil)
        window.textView.insertText("nhắc tôi 9h tối mai họp", replacementRange: NSRange(location: NSNotFound, length: 0))
        window.reminders.takeOffer()
        #expect(desk.store[id]?.reminder?.early == nil && desk.chip(id) == nil)
        window.textView.insertText(", nhắc trước 30 phút", replacementRange: NSRange(location: NSNotFound, length: 0))
        let chip = try #require(desk.chip(id))
        chip.layoutSubtreeIfNeeded()
        #expect(chip.button.title.hasSuffix(" · 30 minutes before"), "nobody sets what they have not seen")
        #expect(chip.button.accessibilityLabel()?.hasSuffix(", 30 minutes before") == true)
        // What the note has already, and more, is nothing new.
        desk.store.update(id) { $0.reminder?.early = .minutes(30); $0.reminder?.recurrence = .daily }
        window.textView.insertText(" nhé", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(desk.chip(id) == nil)
    }

    // MARK: Missed

    @Test func whatWasMissedWhileTheMacSleptShowsOnceAndLate() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-26 08:00", repeats: .daily)
        desk.sleep(until: "2026-12-28 10:00")
        #expect(desk.banner(id)?.text == "Late · Sat 08:00")
        #expect(desk.state.sounds == 1)
        desk.center.timeChanged()
        #expect(desk.state.sounds == 1)
        desk.center.done(id)
        #expect(desk.due(id) == "2026-12-29 08:00")
        #expect(desk.banner(id) == nil)
        #expect(desk.next == "2026-12-29 08:00")
    }

    @Test func whatWasMissedWhileTheAppWasClosedShowsAtLaunch() throws {
        let desk = try ReminderDesk { store in
            store.create(Note(isOpen: false, reminder: Reminder(due: at("2026-12-25 21:58"))), body: RichText("Họp"))
        }
        let id = try #require(desk.store.notes.first?.id)
        #expect(desk.banner(id)?.text == "Late · 21:58")
        #expect(desk.state.scheduled.isEmpty)
    }

    @Test func aMinuteIsNotLate() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-25 22:30")
        desk.sleep(until: "2026-12-25 22:31")
        #expect(desk.banner(id)?.text == "22:30")
    }

    @Test func oneThatGotNoAnswerAsksAgainTheNextTime() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-26 08:00", repeats: .daily), window = try desk.desk.window(id)
        desk.wait(until: "2026-12-26 08:00")
        desk.desk.click(window)
        desk.desk.clickElsewhere()
        #expect(desk.next == "2026-12-27 08:00")
        desk.wait(until: "2026-12-27 08:00")
        #expect(desk.due(id) == "2026-12-27 08:00")
        #expect(window.level == .floating)
        #expect(desk.banner(id)?.text == "08:00")
        #expect(desk.state.sounds == 2)
    }

    /// Sync tells the two apart (ADR 0012).
    @Test func onlyTheAppsOwnStepIsMarkedAsOne() throws {
        let desk = try ReminderDesk(), store = desk.store
        let id = desk.note(due: "2026-12-26 08:00", repeats: .daily)
        desk.wait(until: "2026-12-26 08:00")
        var isStep: [Bool] = []
        store.observe(desk) { [unowned store] in
            if case .state = $0 { isStep.append(store.steppedFrom != nil) }
        }
        desk.wait(until: "2026-12-27 08:00")
        #expect(isStep.contains(true))
        isStep = []
        desk.center.done(id)
        #expect(!isStep.isEmpty && !isStep.contains(true))
    }

    @Test func aClockThatIsPutBackSetsTheTimerAgain() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-25 22:30")
        // The timer goes off, but the clock now shows an earlier time.
        let timer = try #require(desk.state.timer)
        desk.state.timer = nil
        desk.state.now = at("2026-12-25 21:30")
        timer.action()
        #expect(desk.banner(id) == nil)
        #expect(desk.next == "2026-12-25 22:30")
    }

    // MARK: Answers

    @Test func snoozeKeepsTheClockTimeOfTheRepetition() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-26 08:00", repeats: .daily)
        desk.wait(until: "2026-12-26 08:00")
        let menu = try desk.desk.window(id).reminders.snoozeMenu()
        #expect(menu.items.map(\.title) == ["10 Minutes", "1 Hour", "Tomorrow, \(ReminderText.nineOClock)"])
        menu.performActionForItem(at: 0)
        #expect(desk.banner(id) == nil)
        #expect(desk.due(id) == "2026-12-26 08:00")
        #expect(desk.next == "2026-12-26 08:10")
        #expect(try desk.desk.window(id).noteView.header.reminderBadge.time == "08:10")
        #expect(desk.state.scheduled[id] == "Họp 2026-12-26 08:10")
        desk.wait(until: "2026-12-26 08:10")
        #expect(desk.banner(id)?.text == "08:10")
        desk.center.done(id)
        #expect(desk.due(id) == "2026-12-27 08:00")
        #expect(desk.store[id]?.snoozed == nil)
    }

    @Test func snoozeOffersTomorrowMorning() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-25 22:05")
        desk.wait(until: "2026-12-25 22:05")
        let menu = try desk.desk.window(id).reminders.snoozeMenu()
        menu.performActionForItem(at: 2)
        #expect(desk.next == "2026-12-26 09:00")
    }

    /// Every action is in a menu (N-30).
    @Test func theAnswersAreInTheMenusWhileItIsDue() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-25 22:30"), window = try desk.desk.window(id)
        let done = NSMenuItem(title: "", action: #selector(NoteActions.finishReminder), keyEquivalent: "")
        #expect(!window.validateMenuItem(done))
        #expect(!window.moreMenu().items.contains { $0.action == done.action })
        desk.wait(until: "2026-12-25 22:30")
        #expect(window.validateMenuItem(done))
        let snooze = try #require(window.moreMenu().items.first { $0.title == "Snooze" }?.submenu)
        #expect(snooze.items.map(\.title) == ["10 Minutes", "1 Hour", "Tomorrow, \(ReminderText.nineOClock)"])
        snooze.performActionForItem(at: 1)
        #expect(desk.next == "2026-12-25 23:30")
        desk.wait(until: "2026-12-25 23:30")
        window.finishReminder(nil)
        #expect(desk.store[id]?.reminder == nil)
    }

    @Test func anotherTimeQuietsTheOldOne() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-25 22:30")
        desk.wait(until: "2026-12-25 22:30")
        desk.center.set(Reminder(due: at("2026-12-27 09:00")), for: id)
        #expect(desk.banner(id) == nil)
        #expect(try desk.desk.window(id).level.rawValue == desktopLevel)
    }

    // MARK: The system's notifications

    @Test func theSystemIsToldWhenTheReminderIsSetMovedAndRemoved() throws {
        let desk = try ReminderDesk()
        let id = desk.note("Họp nhóm\nmang hợp đồng")
        #expect(desk.state.asked == 0)
        desk.center.set(Reminder(due: at("2026-12-26 21:00")), for: id)
        #expect(desk.state.asked == 1)
        #expect(desk.state.scheduled == [id: "Họp nhóm 2026-12-26 21:00"])
        desk.store.setBody(RichText("Họp gia đình"), of: id)
        #expect(desk.state.scheduled == [id: "Họp gia đình 2026-12-26 21:00"])
        desk.center.set(Reminder(due: at("2026-12-27 21:00")), for: id)
        #expect(desk.state.scheduled == [id: "Họp gia đình 2026-12-27 21:00"])
        desk.center.remove(id)
        #expect(desk.state.scheduled.isEmpty)
    }

    @Test func theAppTakesTheNotificationBackWhenItShowsTheNote() throws {
        let desk = try ReminderDesk()
        let id = desk.note(due: "2026-12-26 08:00", repeats: .weekdays)
        #expect(desk.state.scheduled.count == 1)
        desk.wait(until: "2026-12-26 08:00")
        #expect(desk.state.scheduled.isEmpty)
        desk.center.done(id)
        #expect(desk.state.scheduled == [id: "Họp 2026-12-28 08:00"])
    }

    @Test func nobodyIsAskedForPermissionAtLaunch() throws {
        let desk = try ReminderDesk { $0.create(Note(reminder: Reminder(due: at("2026-12-26 21:00"))), body: RichText("Họp")) }
        #expect(desk.state.asked == 0)
        #expect(desk.state.scheduled.count == 1)
    }

    // MARK: Early notice (F-52)

    private func early(_ desk: ReminderDesk, _ due: String, _ early: EarlyNotice, repeats: Recurrence? = nil) -> UUID {
        let id = desk.note("Giỗ ông")
        desk.center.set(Reminder(due: at(due), recurrence: repeats, early: early), for: id)
        return id
    }

    @Test func anEarlyNoticeRingsTwice() throws {
        let desk = try ReminderDesk()
        let id = early(desk, "2026-12-30 09:00", .days(3))
        #expect(desk.next == "2026-12-27 09:00")
        #expect(desk.state.scheduled[id] == "Giỗ ông 2026-12-27 09:00 for Wednesday, 30 December, 09:00 | Giỗ ông 2026-12-30 09:00")
        desk.wait(until: "2026-12-27 09:00")
        #expect(desk.banner(id)?.text == "Coming up · Wed 09:00", "it stays true for as long as it stands there")
        // If the app is quit now, the system still says it on the day.
        #expect(desk.state.scheduled[id] == "Giỗ ông 2026-12-30 09:00")

        desk.banner(id)?.doneButton.performClick(nil)
        #expect(desk.banner(id) == nil && desk.due(id) == "2026-12-30 09:00")
        #expect(desk.next == "2026-12-30 09:00")
        desk.wait(until: "2026-12-30 09:00")
        #expect(desk.banner(id)?.text == "09:00" && desk.state.sounds == 2)
        desk.center.done(id)
        #expect(desk.store[id]?.reminder == nil)
    }

    @Test func withoutAnAnswerTheTimeItselfRingsAndNothingIsWritten() throws {
        let desk = try ReminderDesk()
        let id = early(desk, "2026-12-30 09:00", .days(3)), note = desk.store[id]
        desk.wait(until: "2026-12-27 09:00")
        desk.wait(until: "2026-12-30 09:00")
        #expect(desk.banner(id)?.text == "09:00" && desk.state.sounds == 2)
        #expect(desk.store[id]?.reminder == note?.reminder && desk.store[id]?.snoozed == nil)
    }

    @Test func aSnoozedEarlyNoticeDoesNotPassItsTime() throws {
        let desk = try ReminderDesk()
        let id = early(desk, "2026-12-26 09:00", .minutes(30))
        desk.wait(until: "2026-12-26 08:30")
        desk.center.snooze(id, until: at("2026-12-26 08:40"))
        #expect(desk.next == "2026-12-26 08:40" && desk.banner(id) == nil)
        desk.wait(until: "2026-12-26 08:40")
        #expect(desk.banner(id)?.text == "Coming up · 09:00")
        desk.center.snooze(id, until: at("2026-12-27 09:00"))
        #expect(desk.next == "2026-12-26 09:00")
    }

    @Test func theNextTimeOfARepetitionHasItsEarlyNoticeAgain() throws {
        let desk = try ReminderDesk()
        let id = early(desk, "2026-12-28 08:00", .days(1), repeats: .weekly(interval: 1))
        desk.wait(until: "2026-12-28 08:00")
        desk.center.done(id)
        #expect(desk.due(id) == "2027-01-04 08:00" && desk.next == "2027-01-03 08:00")
        // Every day, and a day before: that moment is over when today's is done.
        let daily = early(desk, "2026-12-29 07:00", .days(1), repeats: .daily)
        #expect(desk.next == "2026-12-29 07:00")
        desk.wait(until: "2026-12-29 07:00")
        desk.center.done(daily)
        #expect(desk.due(daily) == "2026-12-30 07:00" && desk.next == "2026-12-30 07:00" && desk.banner(daily) == nil)
    }

    /// The meeting took place, and nobody pressed Done.
    @Test func aRepetitionNobodyAnswersStillComesEarlyTheNextTime() throws {
        let desk = try ReminderDesk()
        let id = early(desk, "2026-12-28 08:00", .days(1), repeats: .weekly(interval: 1))
        for time in ["2026-12-27 08:00", "2026-12-28 08:00"] { desk.wait(until: time) }
        #expect(desk.state.sounds == 2 && desk.next == "2027-01-03 08:00")
        desk.wait(until: "2027-01-03 08:00")
        #expect(desk.banner(id)?.text == "Coming up · Mon 08:00" && desk.state.sounds == 3 && desk.due(id) == "2027-01-04 08:00")
        #expect(desk.store[id]?.snoozed == nil, "the step wrote nothing else")
        desk.wait(until: "2027-01-04 08:00")
        #expect(desk.banner(id)?.text == "08:00" && desk.state.sounds == 4 && desk.due(id) == "2027-01-04 08:00")
        // Longer than the notice asleep: the time itself is what counts then.
        desk.sleep(until: "2027-01-11 08:30")
        #expect(desk.banner(id)?.text.contains("08:00") == true && desk.due(id) == "2027-01-11 08:00")
    }

    /// The notice of tomorrow lies before today's time.
    @Test func aNoticeLongerThanTheRepetitionDoesNotEndTheRingEarly() throws {
        let desk = try ReminderDesk()
        let id = early(desk, "2026-12-26 08:00", .days(2), repeats: .daily)
        desk.wait(until: "2026-12-26 08:00")
        #expect(desk.due(id) == "2026-12-26 08:00" && desk.next == "2026-12-27 08:00")
        desk.wait(until: "2026-12-27 08:00")
        #expect(desk.due(id) == "2026-12-27 08:00" && desk.banner(id)?.text == "08:00")
    }

    @Test func aRepetitionNobodyAnswersKeepsItsEarlyNotice() throws {
        let desk = try ReminderDesk()
        let id = early(desk, "2026-12-26 08:00", .minutes(60), repeats: .daily)
        for time in ["07:00", "08:00"] { desk.wait(until: "2026-12-26 " + time) }
        #expect(desk.state.sounds == 2)
        desk.wait(until: "2026-12-27 08:00")
        #expect(desk.due(id) == "2026-12-27 08:00" && desk.banner(id)?.text == "08:00" && desk.store[id]?.reminder?.early == .minutes(60))
    }

    @Test func aNoticeOfTwoKindsIsTwoNotifications() {
        let id = UUID(), names = ReminderAnnouncer.identifiers(id)
        let notice = ReminderAnnouncer.request(id, .init(date: Date(), title: "Giỗ ông", body: "Wednesday"))
        #expect(notice.identifier == names[1] && notice.content.body == "Wednesday")
        #expect(names.map(ReminderAnnouncer.note) == [id, id])
    }

    @Test func outsideAnAppBundleThereAreNoNotifications() {
        // Would stop the process if it asked the system.
        ReminderAnnouncer.system { _ in }.schedule(UUID(), [.init(date: Date(), title: "x")])
    }

    @Test func theNotificationComesShortlyAfterTheNoteWould() throws {
        let id = UUID()
        let request = ReminderAnnouncer.request(id, .init(date: at("2026-12-26 21:00"), title: ""))
        #expect(request.identifier == "reminder.\(id.uuidString)")
        #expect(request.content.title == "Reminder" && request.content.body.isEmpty)
        let parts = try #require(request.trigger?.value(forKey: "dateComponents") as? DateComponents)
        #expect(Calendar(identifier: .gregorian).date(from: parts) == at("2026-12-26 21:00:05"))
    }
}

/// Setting a reminder from the note: chip, form and bell.
@MainActor @Suite struct ReminderSettingTests {
    let desk: ReminderDesk
    let id: UUID
    let window: NoteWindow
    init() throws {
        desk = try ReminderDesk()
        id = desk.note("")
        window = try desk.desk.window(id)
        desk.desk.click(window)
        window.makeFirstResponder(window.textView)
    }
    private var text: NoteTextView { window.textView }
    private var form: ReminderForm { get throws { try #require(window.reminders.panel?.contentView as? ReminderForm) } }
    private func write(_ words: String) throws {
        try form.field.stringValue = words
        try form.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
    }
    private func press(_ command: Selector) throws { _ = try form.control(form.field, textView: NSTextView(), doCommandBy: command) }

    // MARK: Chip

    @Test func aLineThatAsksOffersAChip() throws {
        text.type("Gọi mẹ 9h tối mai\n")
        #expect(desk.chip(id) == nil, "only a time is no request")
        text.type("nhắc tôi")
        #expect(desk.chip(id) == nil, "no time yet")
        text.type(" 9h tối mai gọi mẹ")
        let chip = try #require(desk.chip(id))
        window.noteView.layoutSubtreeIfNeeded()
        chip.layoutSubtreeIfNeeded()
        #expect(chip.button.title == "Saturday, 26 December, 21:00")
        #expect(desk.store[id]?.reminder == nil, "nothing is set without a confirmation")
        #expect(window.firstResponder === text)

        chip.button.performClick(nil)
        #expect(desk.due(id) == "2026-12-26 21:00")
        #expect(desk.chip(id) == nil)
        #expect(window.noteView.header.reminderBadge.time == "Sat 21:00")
        text.type(" nhé")
        #expect(desk.chip(id) == nil, "this line was set")
    }

    @Test func theChipComesInVietnamese() throws {
        try inVietnamese {
            text.type("nhắc tôi 9h tối mai")
            let chip = try #require(desk.chip(id))
            chip.layoutSubtreeIfNeeded()
            #expect(chip.button.title == "Thứ Bảy, 26 tháng 12, 21:00")
        }
    }

    @Test func theChipNeverCoversTheLineBeingWritten() throws {
        text.type((1...12).map { "dòng \($0)\n" }.joined() + "nhắc tôi 9h tối mai")
        let view = window.noteView, chip = try #require(desk.chip(id))
        view.layoutSubtreeIfNeeded()
        #expect(view.scrollView.frame.maxY <= chip.frame.minY)
        let layout = try #require(text.layoutManager)
        let glyph = layout.glyphIndexForCharacter(at: (text.string as NSString).length - 1)
        let line = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            .offsetBy(dx: 0, dy: text.textContainerOrigin.y)
        #expect(text.visibleRect.maxY >= line.maxY - 1)
    }

    @Test func aDismissedChipStaysAwayUntilTheTimeIsAnother() throws {
        text.type("nhắc tôi 9h tối mai")
        desk.chip(id)?.dismissButton.performClick(nil)
        #expect(desk.chip(id) == nil)
        text.type(" gọi mẹ")
        #expect(desk.chip(id) == nil)
        text.type("\nnhắc tôi 8h sáng mai")
        #expect(desk.chip(id) != nil)
    }

    @Test func theChipFollowsTheLine() throws {
        text.type("một\nnhắc tôi 9h tối mai")
        #expect(desk.chip(id) != nil)
        text.setSelectedRange(NSRange(location: 1, length: 0))
        #expect(desk.chip(id) == nil)
        text.setSelectedRange(NSRange(location: text.string.utf16.count, length: 0))
        #expect(desk.chip(id) != nil)
        desk.desk.clickElsewhere()
        #expect(desk.chip(id) == nil)
        desk.desk.click(window)
        #expect(desk.chip(id) != nil)
        text.select("nhắc")
        text.type("gọi")
        #expect(desk.chip(id) == nil, "the line no longer asks")
    }

    @Test func nothingIsReadInTheMiddleOfAComposition() {
        text.type("nhắc tôi 9h tối ")
        desk.chip(id)?.dismissButton.performClick(nil)
        text.setMarkedText("mai", selectedRange: NSRange(location: 3, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(desk.chip(id) == nil)
        text.unmarkText()
        #expect(desk.chip(id) != nil)
    }

    @Test func aTimeThatHasPassedOffersTheNextOne() throws {
        text.type("nhắc tôi 9h tối nay")
        let chip = try #require(desk.chip(id))
        chip.layoutSubtreeIfNeeded()
        #expect(chip.button.title == "Saturday, 26 December, 21:00")
    }

    @Test func anotherReminderIsNotReplacedByOneClick() throws {
        desk.center.set(Reminder(due: at("2026-12-28 09:00")), for: id)
        text.type("nhắc tôi 9h tối mai")
        desk.chip(id)?.button.performClick(nil)
        #expect(desk.due(id) == "2026-12-28 09:00")
        #expect(try form.removeButton != nil)
        try press(#selector(NSResponder.insertNewline))
        #expect(desk.due(id) == "2026-12-26 21:00")
    }

    @Test func aChipThatWaitedTooLongDoesNotSetThePast() throws {
        text.type("nhắc tôi 15 phút nữa")
        desk.state.now = at("2026-12-25 22:20")
        desk.chip(id)?.button.performClick(nil)
        #expect(desk.store[id]?.reminder == nil)
        let chip = try #require(desk.chip(id))
        chip.layoutSubtreeIfNeeded()
        #expect(chip.button.title == "Friday, 25 December, 22:35")
        chip.button.performClick(nil)
        #expect(desk.due(id) == "2026-12-25 22:35")
    }

    // MARK: Form

    @Test func commandAndReturnSetWhatTheLineSays() throws {
        text.type("họp với chị Lan mai 9h")
        window.remindMe(nil)
        #expect(try form.field.stringValue == "mai 9h")
        #expect(try form.reading?.alternative == at("2026-12-26 21:00"))
        #expect(window.level == .floating, "the note stays above other windows while the form has the keyboard")
        #expect(!window.isFocused)
        try press(#selector(NSResponder.insertNewline))
        #expect(desk.due(id) == "2026-12-26 09:00")
        #expect(window.reminders.panel == nil)
        #expect(window.isFocused)
    }

    @Test func theSelectionCountsBeforeTheLine() throws {
        text.type("mai 9h hoặc thứ hai 8h")
        text.select("thứ hai 8h")
        window.remindMe(nil)
        #expect(try form.field.stringValue == "thứ hai 8h")
    }

    @Test func theAlternativeIsAKeyAway() throws {
        window.remindMe(nil)
        try write("mùng 5")
        try inVietnamese {
            try write("mùng 5")
            #expect(try form.alternativeButton?.title == "Hoặc mùng 5 tháng Chạp, T3 12/1, 09:00")
        }
        try press(#selector(NSResponder.moveDown))
        #expect(try form.reading?.isLunar == true)
        try press(#selector(NSResponder.insertNewline))
        #expect(desk.due(id) == "2027-01-12 09:00")
    }

    @Test func thePastIsNeverSet() throws {
        window.remindMe(nil)
        try write("9h tối nay")
        #expect(try form.setButton == nil)
        try press(#selector(NSResponder.insertNewline))
        #expect(desk.store[id]?.reminder == nil, "first the other time is shown")
        try press(#selector(NSResponder.insertNewline))
        #expect(desk.due(id) == "2026-12-26 21:00")
    }

    @Test func aFormThatWaitedTooLongReadsAgain() throws {
        window.remindMe(nil)
        try write("15 phút nữa")
        desk.state.now = at("2026-12-25 22:20")
        try press(#selector(NSResponder.insertNewline))
        #expect(desk.store[id]?.reminder == nil)
        try press(#selector(NSResponder.insertNewline))
        #expect(desk.due(id) == "2026-12-25 22:35")
    }

    @Test func aRepetitionIsSetWithItsTime() throws {
        window.remindMe(nil)
        try write("mỗi sáng thứ 2")
        try form.setButton?.performClick(nil)
        #expect(desk.store[id]?.reminder == Reminder(due: at("2026-12-28 09:00"), recurrence: .weekly(interval: 1)))
    }

    @Test func anEarlyNoticeIsShownSetAndShownAgain() throws {
        window.reminders.openForm(fromBell: true)
        let form = try #require(window.reminders.panel?.contentView as? ReminderForm)
        form.fill("30/12 9h sáng, nhắc trước 3 ngày")
        func lines() -> [String] { form.subviews.compactMap { ($0 as? NSTextField)?.stringValue } }
        #expect(lines().contains("Also 3 days before"))
        form.confirm()
        #expect(desk.store[id]?.reminder?.early == .days(3))
        window.reminders.openForm(fromBell: true)
        let again = try #require(window.reminders.panel?.contentView as? ReminderForm)
        let shown = again.subviews.compactMap { ($0 as? NSTextField)?.stringValue }
        #expect(shown.contains("Set for") && shown.contains("Also 3 days before"))
    }

    @Test func aLineThatBeginsWithTheEarlyNoticeKeepsItInTheForm() throws {
        text.type("remind me 30 minutes before 3pm tomorrow")
        desk.chip(id)?.dismissButton.performClick(nil)
        window.remindMe(nil)
        #expect(try form.field.stringValue == "remind me 30 minutes before 3pm tomorrow")
        try press(#selector(NSResponder.insertNewline))
        #expect(desk.store[id]?.reminder == Reminder(due: at("2026-12-26 15:00"), early: .minutes(30)))
    }

    /// 22:00, and "11h" is tonight or tomorrow morning.
    @Test func aNoticeThatIsOverIsNotPromised() throws {
        window.remindMe(nil)
        try write("họp 11h, nhắc trước 2 tiếng")
        func lines() throws -> [String] { try form.subviews.compactMap { ($0 as? NSTextField)?.stringValue } }
        for _ in 0..<2 {
            let due = try #require(try form.reading?.due), isTonight = due == at("2026-12-25 23:00")
            #expect(isTonight || due == at("2026-12-26 11:00"))
            #expect(try lines().contains { $0.hasPrefix("Also") } == !isTonight)
            #expect(try form.reading?.alternative != nil)
            try form.takeAlternative()
        }
    }

    @Test func aLineSetForEveryOtherDayIsNotOfferedForTheDayBetween() throws {
        text.type("nhắc tôi uống thuốc cách ngày 8h sáng")
        desk.chip(id)?.button.performClick(nil)
        #expect(desk.due(id) == "2026-12-26 08:00")
        desk.wait(until: "2026-12-26 08:00")
        desk.center.done(id)
        #expect(desk.due(id) == "2026-12-28 08:00")
        text.type(" nhé")
        #expect(desk.chip(id) == nil)
        text.select("8h")
        text.type("9h")
        #expect(desk.chip(id) != nil, "another time is news")
        text.select("9h sáng")
        text.type("8h sáng từ ngày mai")
        #expect(desk.chip(id) != nil, "and so is another first day")
    }

    @Test func severalWeekdaysAreShownSetAndShownAgain() throws {
        func line(_ text: String) throws -> NSTextField {
            try #require(try form.subviews.compactMap { $0 as? NSTextField }.first { $0.stringValue == text })
        }
        window.remindMe(nil)
        try write("mỗi thứ 2, 3, 4, 5, 6, 7")
        let longest = try line("Every Mon, Tue, Wed, Thu, Fri and Sat")
        #expect(longest.attributedStringValue.size().width + 4 <= longest.frame.width, "nothing is cut off")
        try write("mỗi thứ 2, 4, 6")
        _ = try line("Every Mon, Wed and Fri")
        try form.setButton?.performClick(nil)
        #expect(desk.store[id]?.reminder == Reminder(due: at("2026-12-28 09:00"), recurrence: .weeklyOn([1, 3, 5])))

        window.remindMe(nil)
        #expect(try form.field.stringValue.isEmpty)
        _ = try line("Every Mon, Wed and Fri")
    }

    @Test func quickChoicesWithTheKeyboard() throws {
        window.remindMe(nil)
        #expect(try form.choices.map { "\($0.button.title) \($0.button.detail)" } == ["In 1 Hour 23:00", "Tomorrow Sat 09:00", "Next Monday Mon 09:00"])
        try press(#selector(NSResponder.moveDown))
        try press(#selector(NSResponder.moveDown))
        try press(#selector(NSResponder.insertNewline))
        #expect(desk.due(id) == "2026-12-26 09:00")
    }

    @Test func nothingUnderstoodSetsNothing() throws {
        window.remindMe(nil)
        try write("mua sữa")
        #expect(try form.reading == nil && form.setButton == nil)
        try press(#selector(NSResponder.cancelOperation))
        #expect(window.reminders.panel == nil)
        #expect(desk.store[id]?.reminder == nil)
        #expect(window.isFocused)
    }

    @Test func theBellShowsAndRemovesWhatIsSet() throws {
        text.type("mai 9h")
        desk.center.set(Reminder(due: at("2026-12-28 09:00")), for: id)
        window.noteView.header.reminderBadge.performClick(nil)
        #expect(try form.field.stringValue.isEmpty)
        try form.removeButton?.performClick(nil)
        #expect(desk.store[id]?.reminder == nil)
        #expect(window.reminders.panel == nil)
        #expect(desk.next == nil)
    }

    @Test func aClickElsewhereClosesTheFormAndTakesNoKeyboard() throws {
        window.remindMe(nil)
        desk.desk.clickElsewhere()
        #expect(window.reminders.panel == nil)
        #expect(!window.isFocused)
        #expect(window.level != .floating)
    }

    @Test func theFormGoesWithItsNote() throws {
        text.type("x")
        window.remindMe(nil)
        desk.store.delete(id)
        #expect(window.reminders.panel == nil)
    }

    @Test func theFormSaysWhenNotificationsAreOff() throws {
        desk.state.isAllowed = false
        window.remindMe(nil)
        #expect(try form.isDenied)
        try write("mai 9h")
        try press(#selector(NSResponder.insertNewline))
        desk.wait(until: "2026-12-26 09:00")
        #expect(desk.banner(id) != nil, "the note comes forward all the same")
    }

    @Test func theFormStaysOnTheScreen() throws {
        desk.store.update(id) { $0.frame = CGRect(x: 1300, y: 10, width: 160, height: 90) }
        window.remindMe(nil)
        let panel = try #require(window.reminders.panel)
        #expect(TestDesk.main.contains(panel.frame))
        try write("mỗi sáng thứ 2")
        #expect(TestDesk.main.contains(panel.frame))
    }

    // MARK: Header

    @Test func theDayGoesFromTheHeaderWhenItComes() throws {
        desk.center.set(Reminder(due: at("2026-12-26 21:00")), for: id)
        #expect(window.noteView.header.reminderBadge.time == "Sat 21:00")
        desk.sleep(until: "2026-12-26 07:00")
        #expect(window.noteView.header.reminderBadge.time == "21:00")
    }
}
