import AppKit
import StickyCore

/// A strip at the bottom edge of a note.
@MainActor protocol NoteFooter: AnyObject {
    func apply(_ look: NoteLook)
    /// `size` is the width of the note and the height there is for text and footer together.
    func height(in size: NSSize) -> CGFloat
}

extension NSView {
    @MainActor func fadeIn() {
        alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Metrics.animation
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
        }
    }
}

extension NSImage {
    static func symbol(_ name: String, _ size: CGFloat, _ color: NSColor, weight: NSFont.Weight = .medium) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: weight).applying(.init(paletteColors: [color])))
    }

    /// Centred on a point of a flipped view, on whole points.
    func draw(centredAt point: NSPoint) {
        draw(in: NSRect(x: (point.x - size.width / 2).rounded(), y: (point.y - size.height / 2).rounded(), width: size.width, height: size.height),
             from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

/// A button in ink on paper. Works in a note that has no keyboard and does not ask for it.
class PaperButton: NSButton {
    enum Style { case filled, soft, quiet }

    var style: Style { didSet { needsDisplay = true } }
    var look = NoteLook() { didSet { if look != oldValue { needsDisplay = true } } }
    var symbol: String? { didSet { needsDisplay = true } }
    /// Behind the words, such as the arrow of a menu.
    var trailingSymbol: String?
    var detail = "" { didSet { needsDisplay = true } }
    var isChosen = false { didSet { if isChosen != oldValue { needsDisplay = true } } }
    var padding: CGFloat = 10
    var isLeading = false
    private(set) var isHovered = false { didSet { needsDisplay = true } }

    init(_ title: String, style: Style = .soft, size: CGFloat = 12, weight: NSFont.Weight = .medium) {
        self.style = style
        super.init(frame: .zero)
        isBordered = false
        refusesFirstResponder = true
        self.title = title
        font = .systemFont(ofSize: size, weight: weight)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    private func words(_ text: String, _ color: NSColor) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        return NSAttributedString(string: text, attributes: [
            .font: font ?? .systemFont(ofSize: 12), .foregroundColor: color, .paragraphStyle: style])
    }

    static func width(of text: String, size: CGFloat, weight: NSFont.Weight = .medium) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]).width)
    }

    private static let symbolWidth: CGFloat = 17
    var fittingWidth: CGFloat {
        ceil(words(title, .black).size().width) + 2 * padding + (symbol == nil ? 0 : Self.symbolWidth)
            + (trailingSymbol == nil ? 0 : 13)
    }

    override func draw(_ dirtyRect: NSRect) {
        let ink = look.ink, front = style == .filled ? look.background : ink
        let shape = NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7)
        let strength: CGFloat = isHighlighted ? 0.2 : isHovered || isChosen ? 0.13 : style == .soft ? 0.08 : 0
        if style == .filled {
            ink.withAlphaComponent(isHighlighted ? 0.75 : isHovered ? 0.88 : 1).setFill()
        } else {
            ink.withAlphaComponent(strength).setFill()
        }
        shape.fill()

        let text = words(title, front), size = text.size()
        let leading = symbol == nil ? 0 : Self.symbolWidth, trailing: CGFloat = trailingSymbol == nil ? 0 : 13
        let room = bounds.width - 2 * padding - leading - trailing
        let width = min(ceil(size.width), room)
        var x = isLeading ? padding : max(padding, ((bounds.width - width - leading - trailing) / 2).rounded())
        if let symbol {
            NSImage.symbol(symbol, 11, front)?.draw(centredAt: NSPoint(x: x + 6, y: bounds.midY))
            x += leading
        }
        let y = ((bounds.height - size.height) / 2).rounded(.down)
        text.draw(with: NSRect(x: x, y: y, width: width, height: size.height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        if let trailingSymbol {
            NSImage.symbol(trailingSymbol, 8, front, weight: .semibold)?.draw(centredAt: NSPoint(x: x + width + 8, y: bounds.midY))
        }
        guard !detail.isEmpty else { return }
        let more = words(detail, look.secondaryInk), length = ceil(more.size().width)
        more.draw(with: NSRect(x: bounds.width - padding - length, y: y, width: length, height: size.height), options: .usesLineFragmentOrigin)
    }
}

/// The bell in the header. A click opens the form.
final class ReminderBadge: NSButton {
    static let padding: CGFloat = 5
    static let bellWidth = 11 + 2 * padding
    static let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)

    var look = NoteLook() { didSet { needsDisplay = true } }
    var isDue = false { didSet { needsDisplay = true } }
    var showsTime = true { didSet { needsDisplay = true } }
    var time = "" {
        didSet {
            needsDisplay = true
            setAccessibilityValue(time)
            toolTip = L("Reminder")
        }
    }
    private var isHovered = false { didSet { needsDisplay = true } }

    init() {
        super.init(frame: .zero)
        isBordered = false
        title = ""
        refusesFirstResponder = true
        setAccessibilityLabel(L("Reminder"))
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    var fullWidth: CGFloat { Self.bellWidth + 3 + ceil((time as NSString).size(withAttributes: [.font: Self.font]).width) }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    override func draw(_ dirtyRect: NSRect) {
        // Secondary ink is made for this size; one that is due stands out in full ink.
        let ink = isDue ? look.ink : look.secondaryInk
        if isHovered || isHighlighted {
            ink.withAlphaComponent(isHighlighted ? 0.24 : 0.14).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        }
        Self.drawBell(isDue ? "bell.fill" : "bell", showsTime ? time : "", ink, at: NSPoint(x: Self.padding, y: bounds.midY))
    }

    /// `point` is the left end, half way up. Also on the cards of the Library.
    static func drawBell(_ symbol: String, _ time: String, _ ink: NSColor, at point: NSPoint, font: NSFont = font) {
        NSImage.symbol(symbol, 10, ink)?.draw(centredAt: NSPoint(x: point.x + 5.5, y: point.y))
        let words = NSAttributedString(string: time, attributes: [.font: font, .foregroundColor: ink])
        words.draw(at: NSPoint(x: point.x + 14, y: (point.y - words.size().height / 2).rounded()))
    }
    static func width(of time: String) -> CGFloat { 14 + ceil((time as NSString).size(withAttributes: [.font: font]).width) }
}

/// Offers to set the reminder that the line with the cursor speaks of. Nothing happens until it is clicked.
final class ReminderChip: NSView, NoteFooter {
    let button = PaperButton("", style: .quiet)
    let dismissButton = HeaderButton(symbol: "xmark", label: L("Dismiss"))
    private var look = NoteLook()
    /// The date, from the longest form to the shortest.
    private var texts: [String] = []

    init() {
        super.init(frame: .zero)
        button.symbol = "bell"
        button.isLeading = true
        button.padding = 9
        button.toolTip = L("Set this reminder")
        dismissButton.refusesFirstResponder = true
        for view in [button, dismissButton] { addSubview(view) }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    func show(_ date: Date, early: EarlyNotice?, _ text: ReminderText) {
        // Nobody should set what they have not seen, so the notice is in every form.
        let notice = early.map(text.before)
        texts = [text.full(date), text.abbreviated(date), text.medium(date), text.short(date)].map { [$0, notice].compactMap(\.self).joined(separator: " · ") }
        button.setAccessibilityLabel([String(format: L("Remind me on %@"), text.fullInSentence(date)), notice].compactMap(\.self).joined(separator: ", "))
        needsLayout = true
        needsDisplay = true
    }
    func apply(_ look: NoteLook) {
        self.look = look
        button.look = look
        dismissButton.tint = look.secondaryInk
        needsDisplay = true
    }
    func height(in size: NSSize) -> CGFloat { min(38, max(28, size.height - look.lineHeight)) }

    private var capsule: NSRect {
        NSRect(x: 10, y: bounds.height - 34, width: min(button.fittingWidth + 24, bounds.width - 20), height: 26)
    }

    override func layout() {
        super.layout()
        let room = bounds.width - 20 - 24
        for text in texts {
            button.title = text
            if button.fittingWidth <= room { break }
        }
        let capsule = capsule
        button.frame = NSRect(x: capsule.minX, y: capsule.minY, width: capsule.width - 24, height: capsule.height)
        dismissButton.frame = NSRect(x: capsule.maxX - 24, y: capsule.minY + 2, width: 22, height: 22)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        // The marker of the note, as if somebody had marked the time.
        look.highlight.withAlphaComponent(look.isDark ? 0.75 : 0.6).setFill()
        NSBezierPath(roundedRect: capsule, xRadius: 7, yRadius: 7).fill()
    }
}

/// A reminder that is due: when it was, and what to do about it.
final class ReminderBanner: NSView, NoteFooter {
    let doneButton = PaperButton(L("Done"), style: .filled)
    let snoozeButton = PaperButton(L("Snooze"))
    private var look = NoteLook()
    var text = "" {
        didSet {
            guard text != oldValue else { return }
            needsDisplay = true
            needsLayout = true
            setAccessibilityLabel(String(format: L("Reminder, %@"), text))
        }
    }

    init() {
        super.init(frame: .zero)
        snoozeButton.trailingSymbol = "chevron.down"
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        for view in [doneButton, snoozeButton] { addSubview(view) }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    func apply(_ look: NoteLook) {
        self.look = look
        for button in [doneButton, snoozeButton] { button.look = look }
        needsDisplay = true
    }

    private var words: NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold), .foregroundColor: look.ink])
    }
    private var buttonsWidth: CGFloat { doneButton.fittingWidth + snoozeButton.fittingWidth + 6 }

    private enum Rows { case one, two, buttonsOnly }
    /// Two rows when the note is narrow. In one that is small as well there are only the buttons: the time is in the header.
    private func rows(in size: NSSize) -> Rows {
        if 27 + ceil(words.size().width) + 8 + buttonsWidth + 6 <= size.width - 16 { return size.height < 70 ? .buttonsOnly : .one }
        return size.height >= 96 ? .two : .buttonsOnly
    }
    private var rows = Rows.one

    func height(in size: NSSize) -> CGFloat {
        for padding: CGFloat in [10, 7] {
            for button in [doneButton, snoozeButton] { button.padding = padding }
            rows = rows(in: size)
            if rows == .one { break }
        }
        needsLayout = true
        // The smallest note keeps room for one line of its text.
        return switch rows { case .one: 42; case .two: 66; case .buttonsOnly: 40 }
    }

    private var box: NSRect {
        rows == .buttonsOnly ? NSRect(x: 6, y: bounds.height - 36, width: bounds.width - 12, height: 30)
            : NSRect(x: 8, y: 0, width: bounds.width - 16, height: bounds.height - 8)
    }

    override func layout() {
        super.layout()
        let box = box, height: CGFloat = 24, edge: CGFloat = rows == .buttonsOnly ? 3 : 5
        let room = box.width - 2 * edge - 6
        if buttonsWidth - 6 > room { for button in [doneButton, snoozeButton] { button.padding = 6 } }
        var (done, snooze) = (doneButton.fittingWidth, snoozeButton.fittingWidth)
        if rows != .one, room < 200 {
            // A narrow row is shared out.
            done = (room * done / (done + snooze)).rounded()
            snooze = room - done
        }
        let y = box.maxY - height - edge
        doneButton.frame = NSRect(x: box.maxX - edge - done, y: y, width: done, height: height)
        snoozeButton.frame = NSRect(x: doneButton.frame.minX - 6 - snooze, y: y, width: snooze, height: height)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let box = box
        look.highlight.withAlphaComponent(look.isDark ? 0.75 : 0.6).setFill()
        NSBezierPath(roundedRect: box, xRadius: 9, yRadius: 9).fill()
        guard rows != .buttonsOnly else { return }
        let y = rows == .two ? box.minY + 16 : box.midY, words = words
        NSImage.symbol("bell.fill", 11, look.ink)?.draw(centredAt: NSPoint(x: box.minX + 16, y: y))
        words.draw(at: NSPoint(x: box.minX + 27, y: (y - words.size().height / 2).rounded()))
    }
}
