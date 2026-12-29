import AppKit
import StickyCore

/// Where a reminder is written, checked and set: one field, and below it what was understood.
final class ReminderForm: NSView, NSTextFieldDelegate {
    static let width: CGFloat = 300
    private static let inset: CGFloat = 14

    let field = NSTextField()
    private(set) var reading: ReminderReading?
    var onSet: (ReminderReading) -> Void = { _ in }
    var onRemove: () -> Void = {}
    var onCancel: () -> Void = {}
    var onHeightChange: () -> Void = {}
    var isDenied = false { didSet { if isDenied != oldValue { rebuild() } } }
    /// The words the reading comes from.
    private(set) var phrase: String?

    private let system: ReminderSystem
    private let look: NoteLook
    private let current: Note
    private var parts: [NSView] = []
    private(set) var choices: [(button: PaperButton, due: Date)] = []
    private(set) var alternativeButton: PaperButton?
    private(set) var setButton: PaperButton?
    private(set) var removeButton: PaperButton?
    private var fieldBox = NSRect.zero
    /// The symbols before the lines about repetition and early notice.
    private var marks: [(symbol: String, at: NSPoint)] = []

    init(system: ReminderSystem, look: NoteLook, current: Note) {
        self.system = system
        self.look = look
        self.current = current
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 100))
        wantsLayer = true
        layer?.cornerRadius = Metrics.cornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 0.5
        layer?.borderColor = look.ink.withAlphaComponent(look.isDark ? 0.22 : 0.14).cgColor
        // A lighter slip of the same paper, so that it is seen to lie on the note.
        layer?.backgroundColor = look.background.blended(withFraction: look.isDark ? 0.07 : 0.5, of: look.isDark ? look.ink : .white)?.cgColor

        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 14)
        field.textColor = look.ink
        field.lineBreakMode = .byTruncatingTail
        field.cell?.isScrollable = true
        field.cell?.usesSingleLineMode = true
        field.placeholderAttributedString = NSAttributedString(string: L("When? For example: tomorrow 9pm"), attributes: [
            .font: NSFont.systemFont(ofSize: 14), .foregroundColor: look.secondaryInk.withAlphaComponent(0.8)])
        field.setAccessibilityLabel(L("When to remind"))
        field.delegate = self
        addSubview(field)
        rebuild()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    /// `reading` is given when the user has already seen which meaning of the words is meant.
    func fill(_ text: String, reading: ReminderReading? = nil) {
        field.stringValue = text
        read()
        if let reading {
            self.reading = reading
            rebuild()
        }
    }

    private func read() {
        let match = system.parse(field.stringValue)
        reading = match.map(ReminderReading.init)
        phrase = match.map { (field.stringValue as NSString).substring(with: $0.range) }
        rebuild()
    }

    // MARK: - Keys

    func controlTextDidChange(_ notification: Notification) { read() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        switch command {
        case #selector(NSResponder.insertNewline): confirm()
        case #selector(NSResponder.cancelOperation): onCancel()
        case #selector(NSResponder.moveDown): if choices.isEmpty { takeAlternative() } else { choose(by: 1) }
        case #selector(NSResponder.moveUp) where !choices.isEmpty: choose(by: -1)
        default: return false
        }
        return true
    }

    private func choose(by step: Int) {
        let old = choices.firstIndex { $0.button.isChosen }
        let new = old.map { min(max($0 + step, 0), choices.count - 1) } ?? (step > 0 ? 0 : choices.count - 1)
        for (index, choice) in choices.enumerated() { choice.button.isChosen = index == new }
    }

    /// Return. A time that has passed is not set; its alternative comes first, to be seen and confirmed like any other.
    @objc func confirm() {
        if let choice = choices.first(where: \.button.isChosen) { return onSet(ReminderReading(due: choice.due)) }
        guard let reading else { return NSSound.beep() }
        // "In 15 minutes", confirmed half an hour later: the new time is shown first.
        if !reading.isPast, reading.due <= system.now() { return read() }
        if reading.isPast {
            if reading.alternative == nil { NSSound.beep() } else { takeAlternative() }
        } else {
            onSet(reading)
        }
    }

    @objc func takeAlternative() {
        guard let reading, reading.alternative != nil else { return }
        self.reading = reading.swapped
        rebuild()
    }
    @objc private func pick(_ sender: PaperButton) {
        if let choice = choices.first(where: { $0.button === sender }) { onSet(ReminderReading(due: choice.due)) }
    }
    @objc private func remove() { onRemove() }
    @objc private func openSettings() {
        ReminderAnnouncer.openSystemSettings()
        onCancel()
    }

    // MARK: - What it shows

    /// Everything below the field, from top to bottom.
    private func rebuild() {
        parts.forEach { $0.removeFromSuperview() }
        parts = []
        choices = []
        marks = []
        (alternativeButton, setButton, removeButton) = (nil, nil, nil)
        let inset = Self.inset, text = system.text
        fieldBox = NSRect(x: 10, y: 10, width: Self.width - 20, height: 32)
        field.frame = NSRect(x: 36, y: 17, width: Self.width - 36 - 18, height: 18)
        var y = fieldBox.maxY + 10

        if field.stringValue.trimmingCharacters(in: .whitespaces).isEmpty {
            if let reminder = current.reminder {
                y = add(label(current.snoozed ?? reminder.due <= reminder.due ? L("Set for") : L("Snoozed until"), 11, look.secondaryInk), at: y, gap: 1)
                y = describe(current.remindsAt ?? reminder.due, reminder.recurrence, reminder.early,
                             isLunar: reminder.recurrence?.isLunar == true, at: y) + 8
            }
            y = addChoices(at: y - 2)
        } else if let reading {
            y = describe(reading.due, reading.recurrence, reading.early(system), isLunar: reading.isLunar, at: y, isPast: reading.isPast) + 2
            if let alternative = reading.alternative {
                var title = text.fullInSentence(alternative)
                if reading.isAlternativeLunar { title = "\(text.lunar(alternative)), \(text.medium(alternative))" }
                let button = button(String(format: L("Or %@"), title), #selector(takeAlternative))
                button.style = reading.isPast ? .filled : .soft
                button.frame = NSRect(x: inset, y: y + 6, width: min(button.fittingWidth, Self.width - 2 * inset), height: 26)
                alternativeButton = button
                y = button.frame.maxY + 4
            }
        } else {
            y = add(label(L("No time found in this"), 13, look.ink, .medium), at: y, gap: 2)
            y = add(label(L("Try “tomorrow 9pm”, “Monday 8:30” or “every month on the 5th”."), 12, look.secondaryInk, lines: 2), at: y, gap: 4)
        }

        let canSet = reading.map { !$0.isPast } ?? false
        if canSet || current.reminder != nil {
            y += 8
            if current.reminder != nil {
                let button = button(L("Remove Reminder"), #selector(remove))
                button.style = .quiet
                button.padding = 6
                button.frame = NSRect(x: inset - 6, y: y, width: button.fittingWidth, height: 26)
                removeButton = button
            }
            if canSet {
                let button = button(L("Set Reminder"), #selector(confirm))
                button.style = .filled
                button.frame = NSRect(x: Self.width - inset - button.fittingWidth, y: y, width: button.fittingWidth, height: 26)
                setButton = button
            }
            y += 26
        }
        if isDenied {
            y += 8
            let words = label(L("System notifications are off."), 11, look.secondaryInk)
            _ = add(words, at: y + 4, gap: 0)
            let button = button(L("Open Settings…"), #selector(openSettings))
            button.font = .systemFont(ofSize: 11, weight: .medium)
            button.style = .quiet
            button.padding = 6
            button.frame = NSRect(x: Self.width - inset - button.fittingWidth + 6, y: y, width: button.fittingWidth, height: 22)
            words.frame.size.width = button.frame.minX - inset
            y += 22
        }
        let height = y + 12
        needsDisplay = true
        guard frame.height != height else { return }
        setFrameSize(NSSize(width: Self.width, height: height))
        onHeightChange()
    }

    /// The date in full, how far away it is, its lunar name, how it repeats and the early notice.
    private func describe(_ date: Date, _ recurrence: Recurrence?, _ early: EarlyNotice?, isLunar: Bool, at top: CGFloat,
                          isPast: Bool = false) -> CGFloat {
        let text = system.text
        var y = add(label(text.full(date), 14, isPast ? look.secondaryInk : look.ink, .semibold), at: top, gap: 2)
        let distance = isPast ? L("This time has passed") : text.distance(to: date)
        let details = [distance, isLunar ? text.lunar(date) : nil].compactMap(\.self)
        if !details.isEmpty { y = add(label(details.joined(separator: " · "), 12, look.secondaryInk), at: y, gap: 2) }
        for (symbol, line) in [("repeat", recurrence.map { text.repetition($0, due: date) }), ("bell.badge", early.map(text.early))] {
            guard let line else { continue }
            marks.append((symbol, NSPoint(x: Self.inset + 6, y: y + 8)))
            let words = label(line, 12, look.ink)
            y = add(words, at: y, gap: 2)
            words.frame.origin.x += 18
            words.frame.size.width -= 18
        }
        return y
    }

    private func addChoices(at top: CGFloat) -> CGFloat {
        let times = system.times, text = system.text
        var y = top
        let all: [(String, Date?)] = [
            (L("In 1 Hour"), times.inOneHour), (L("This Evening"), times.thisEvening), (L("Tomorrow"), times.tomorrow),
            (L("Next Monday"), times.nextMonday)]
        for (title, due) in all {
            guard let due else { continue }
            let button = button(title, #selector(pick))
            button.style = .quiet
            button.isLeading = true
            button.font = .systemFont(ofSize: 13)
            button.padding = 8
            button.detail = text.short(due)
            button.setAccessibilityLabel("\(title), \(text.full(due))")
            button.frame = NSRect(x: Self.inset - 8, y: y, width: Self.width - 2 * (Self.inset - 8), height: 28)
            choices.append((button, due))
            y += 28
        }
        return y
    }

    private func label(_ text: String, _ size: CGFloat, _ color: NSColor, _ weight: NSFont.Weight = .regular, lines: Int = 1) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.isSelectable = false
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.maximumNumberOfLines = lines
        label.lineBreakMode = lines == 1 ? .byTruncatingTail : .byWordWrapping
        return label
    }
    private func button(_ title: String, _ action: Selector) -> PaperButton {
        let button = PaperButton(title)
        button.look = look
        button.target = self
        button.action = action
        addPart(button)
        return button
    }
    private func addPart(_ view: NSView) {
        parts.append(view)
        addSubview(view)
    }
    /// Returns where the next one starts.
    private func add(_ label: NSTextField, at y: CGFloat, gap: CGFloat) -> CGFloat {
        let width = Self.width - 2 * Self.inset
        let height = ceil(label.sizeThatFits(NSSize(width: width, height: 200)).height)
        // A label draws its text 2 points in.
        label.frame = NSRect(x: Self.inset - 2, y: y, width: width + 4, height: height)
        addPart(label)
        return y + height + gap
    }

    override func draw(_ dirtyRect: NSRect) {
        look.ink.withAlphaComponent(look.isDark ? 0.1 : 0.07).setFill()
        NSBezierPath(roundedRect: fieldBox, xRadius: 8, yRadius: 8).fill()
        NSImage.symbol("bell", 12, look.secondaryInk)?.draw(centredAt: NSPoint(x: fieldBox.minX + 15, y: fieldBox.midY))
        for mark in marks { NSImage.symbol(mark.symbol, 10, look.secondaryInk)?.draw(centredAt: mark.at) }
    }
}

extension Recurrence {
    var isLunar: Bool {
        switch self {
        case .lunarMonthly, .lunarYearly: true
        default: false
        }
    }
}

/// Holds the form. A panel like the notes, because it needs the keyboard while another app stays the active one, which a
/// popover of the system does not promise.
final class ReminderPanel: NSPanel, KeyboardUser {
    /// Whether the note gets the keyboard back.
    var onClose: (Bool) -> Void = { _ in }
    private let form: ReminderForm

    init(form: ReminderForm) {
        self.form = form
        super.init(contentRect: form.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        canHide = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
        isExcludedFromWindowsMenu = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .fullScreenAuxiliary]
        title = L("Reminder")
        contentView = form
        initialFirstResponder = form.field
        form.onCancel = { [weak self] in self?.onClose(true) }
        form.onHeightChange = { [weak self] in self?.fit() }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// The top left corner, and the screen to stay on.
    private var place: (corner: NSPoint, screen: CGRect?) = (.zero, nil)

    func place(at corner: NSPoint, in screen: CGRect?) {
        place = (corner, screen)
        fit()
    }

    /// Grows downwards, away from the field, as long as there is room.
    private func fit() {
        let size = form.frame.size
        var frame = CGRect(x: place.corner.x, y: place.corner.y - size.height, width: size.width, height: size.height)
        if let screen = place.screen {
            frame.origin.x = max(screen.minX + 8, min(frame.minX, screen.maxX - size.width - 8))
            frame.origin.y = max(screen.minY + 8, frame.minY)
        }
        setFrame(frame, display: true)
        invalidateShadow()
    }

    override func resignKey() {
        super.resignKey()
        keyboardLeft()
    }
    func keyboardCame() {}
    /// The user went elsewhere.
    func keyboardLeft() { onClose(false) }
    override func cancelOperation(_ sender: Any?) { onClose(true) }
    /// Command-W.
    @objc func closeNote(_ sender: Any?) { onClose(true) }
}
