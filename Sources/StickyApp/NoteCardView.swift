import AppKit
import StickyCore

@MainActor
final class NoteCardItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("card")
    let card = NoteCardView()
    override func loadView() { view = card }
    override var isSelected: Bool { didSet { updateSelection() } }
    override var highlightState: NSCollectionViewItem.HighlightState { didSet { updateSelection() } }
    private func updateSelection() {
        card.isSelected = isSelected && highlightState != .forDeselection || highlightState == .forSelection
    }
}

/// A note as a small paper: its first lines in its own look, and when it was edited.
@MainActor
final class NoteCardView: NSView {
    struct Content: Equatable {
        var title = "", body = RichText(), paper = Paper.yellow, picture: String?, design = TextDesign.system
        var footer = "", isOpen = false, isLocked = false
        /// When the note reminds of itself, or empty.
        var reminder = ""
        /// For VoiceOver in place of a `footer` that says when, because the heading above gives the day.
        var spokenReminder = ""
    }

    var content = Content() { didSet { if content != oldValue { contentChanged() } } }
    var image: (String) -> NSImage? = { _ in nil }
    var backdrop: (String) -> BackdropImage? = { _ in nil }
    var picture: BackdropImage? { didSet { needsDisplay = true; updateColors() } }
    var isSelected = false { didSet { updateColors() } }
    /// VoiceOver presses the card. Says whether that did something.
    var onPress: () -> Bool = { false }
    override func accessibilityPerformPress() -> Bool { onPress() }

    private let storage = NSTextStorage()
    private let layoutManager = NoteLayoutManager()
    private let container = NSTextContainer()
    /// What the text is laid out for; `nil` when the text itself changed.
    private var laidOut: (look: NoteLook, size: NSSize)?
    private static let inset: CGFloat = 14
    private static let footerHeight: CGFloat = 34

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        layer?.cornerRadius = Metrics.cornerRadius
        layer?.cornerCurve = .continuous
        layer?.shadowOpacity = 0.16
        layer?.shadowRadius = 4
        layer?.shadowOffset = CGSize(width: 0, height: -1.5)
        storage.addLayoutManager(layoutManager)
        layoutManager.addTextContainer(container)
        container.lineFragmentPadding = 0
        layoutManager.usesFontLeading = false
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        updateColors()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    private var look: NoteLook {
        var look = NoteLook(paper: content.paper, isDark: effectiveAppearance.isDark, design: content.design, fontSize: 12)
        look.veil = picture.map { look.tone.veil(over: $0) }
        return look
    }

    private func contentChanged() {
        laidOut = nil
        picture = content.picture.flatMap(backdrop)
        needsDisplay = true
        updateColors()
        let reminder = content.spokenReminder.isEmpty ? content.reminder : content.spokenReminder
        setAccessibilityLabel([content.title, content.spokenReminder.isEmpty ? content.footer : "", content.isOpen ? L("Open on the desktop") : "", content.isLocked ? L("Locked") : "",
                               reminder.isEmpty ? "" : String(format: L("Reminder, %@"), reminder)]
            .filter { !$0.isEmpty }.joined(separator: ", "))
    }

    private func updateColors() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = look.background.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance { layer?.borderColor = NSColor.controlAccentColor.cgColor }
        layer?.borderWidth = isSelected ? 3 : 0
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.shadowPath = CGPath(roundedRect: bounds, cornerWidth: Metrics.cornerRadius, cornerHeight: Metrics.cornerRadius, transform: nil)
        CATransaction.commit()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let look = look
        let ink = look.secondaryInk
        if let picture, let veil = look.veil { draw(picture.image, strength: 1 - veil) }
        let width = bounds.width - 2 * Self.inset
        layOutText(look, NSSize(width: width, height: bounds.height - 12 - Self.footerHeight))
        let glyphs = layoutManager.glyphRange(for: container)
        layoutManager.drawBackground(forGlyphRange: glyphs, at: NSPoint(x: Self.inset, y: 12))
        layoutManager.drawGlyphs(forGlyphRange: glyphs, at: NSPoint(x: Self.inset, y: 12))

        let footer = NSAttributedString(string: content.footer, attributes: [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: ink,
        ])
        let baseline = bounds.height - 12
        // The bell stands before the mark of an open note, and gives up its time before the date is cut.
        let right = bounds.width - Self.inset - (content.isOpen ? 22 : 0) - (content.isLocked ? 18 : 0)
        let hasTime = Self.inset + footer.size().width + 8 + ReminderBadge.width(of: content.reminder) <= right
        let reminder = content.reminder.isEmpty ? 0 : (hasTime ? ReminderBadge.width(of: content.reminder) : 12) + 6
        if reminder > 0 {
            ReminderBadge.drawBell("bell", hasTime ? content.reminder : "", ink, at: NSPoint(x: right - reminder + 6, y: baseline - 7),
                                   font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular))
        }
        footer.draw(with: NSRect(x: Self.inset, y: baseline - 14, width: right - reminder - Self.inset, height: 16),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        let configuration = NSImage.SymbolConfiguration(pointSize: 11, weight: .regular).applying(.init(paletteColors: [ink]))
        func drawMark(_ symbol: String, endingAt x: CGFloat) {
            guard let mark = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) else { return }
            mark.draw(in: NSRect(x: x - mark.size.width, y: baseline - 6 - mark.size.height / 2, width: mark.size.width, height: mark.size.height),
                      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        if content.isOpen { drawMark("macwindow", endingAt: bounds.width - Self.inset) }
        if content.isLocked { drawMark("lock.fill", endingAt: bounds.width - Self.inset - (content.isOpen ? 22 : 0)) }
    }

    /// On the paper that the layer has drawn, as on the note.
    private func draw(_ picture: CGImage, strength: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(roundedRect: bounds, xRadius: Metrics.cornerRadius, yRadius: Metrics.cornerRadius).addClip()
        let natural = NSSize(width: picture.width, height: picture.height)
        let scale = max(bounds.width / natural.width, bounds.height / natural.height)
        let size = NSSize(width: natural.width * scale, height: natural.height * scale)
        NSImage(cgImage: picture, size: size).draw(
            in: NSRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height),
            from: .zero, operation: .sourceOver, fraction: strength, respectFlipped: true, hints: nil)
    }

    // MARK: Text

    /// Lays the text out with the styler and layout manager of the notes, so that a card looks like its note.
    private func layOutText(_ look: NoteLook, _ size: NSSize) {
        guard laidOut?.look != look || laidOut?.size != size else { return }
        laidOut = (look, size)
        let excerpt = Self.excerpt(of: content.body)
        let text = RichTextBridge.attributed(excerpt, imageURL: { URL(fileURLWithPath: $0) })
        for span in excerpt.spans {
            guard let name = span.image, let picture = image(name) else { continue }
            text.addAttribute(.attachment, value: Self.attachment(picture, width: size.width), range: span.range)
        }
        if ListEditing.title(of: excerpt.string).isEmpty, excerpt.spans.isEmpty { text.mutableString.setString(content.title) }

        storage.setAttributedString(text)
        layoutManager.look = look
        container.size = size
        var styler = NoteStyler(look: look)
        styler.setTextWidth(size.width)
        styler.style(storage, in: NSRange(location: 0, length: storage.length))
        // The first line with words is what the note is called everywhere else.
        for line in ListEditing.lines(in: storage.string, covering: NSRange(location: 0, length: storage.length))
        where !ListEditing.title(of: (storage.string as NSString).substring(with: line.range)).isEmpty {
            let title = NSRange(location: line.range.location + line.prefixLength, length: line.range.length - line.prefixLength)
            storage.addAttribute(.font, value: look.font(.bold).font, range: title)
            break
        }
        // A text view would replace AppKit's blue with ink; here nothing does. The underline stays.
        storage.removeAttribute(.link, range: NSRange(location: 0, length: storage.length))
        shorten()
    }

    /// Ends the text with "…" where the card is full.
    private func shorten() {
        // AppKit counts lines that did not fit as part of the container, but gives them no room.
        func visibleLength() -> Int {
            var end = 0
            layoutManager.enumerateLineFragments(forGlyphRange: layoutManager.glyphRange(for: container)) { rect, _, _, glyphs, _ in
                if rect.height > 0 { end = max(end, NSMaxRange(glyphs)) }
            }
            return NSMaxRange(layoutManager.characterRange(forGlyphRange: NSRange(location: 0, length: end), actualGlyphRange: nil))
        }
        var end = visibleLength()
        guard end < storage.length else { return }
        storage.deleteCharacters(in: NSRange(location: end, length: storage.length - end))
        while end > 0, (storage.string as NSString).character(at: end - 1) == 0x0A { end -= 1 }
        storage.replaceCharacters(in: NSRange(location: end, length: storage.length - end), with: "…")
        // The last line may have been full already.
        while visibleLength() < storage.length, end > 0 {
            let last = (storage.string as NSString).rangeOfComposedCharacterSequence(at: end - 1)
            storage.deleteCharacters(in: last)
            end = last.location
        }
    }

    /// The first lines that have something in them. More than a card can hold is never looked at.
    static func excerpt(of body: RichText, maximumLines: Int = 9) -> RichText {
        let source = body.string as NSString
        var result = RichText()
        var count = 0
        for line in ListEditing.lines(in: body.string, covering: NSRange(location: 0, length: min(source.length, 2000))) {
            let words = source.substring(with: NSRange(location: line.range.location + line.prefixLength,
                                                       length: line.range.length - line.prefixLength))
            guard !words.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            if count > 0 { result.string += "\n" }
            let offset = (result.string as NSString).length - line.range.location
            result.string += source.substring(with: line.range)
            for span in body.spans {
                guard let part = span.range.intersection(line.range), part.length > 0 else { continue }
                var span = span
                span.range = NSRange(location: part.location + offset, length: part.length)
                result.spans.append(span)
            }
            count += 1
            if count == maximumLines { break }
        }
        return result
    }

    private static func attachment(_ picture: NSImage, width: CGFloat) -> NSTextAttachment {
        let scale = min(1, width / picture.size.width, 84 / picture.size.height)
        let size = NSSize(width: (picture.size.width * scale).rounded(), height: (picture.size.height * scale).rounded())
        let attachment = NSTextAttachment()
        attachment.image = NSImage(size: size, flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).addClip()
            picture.draw(in: rect)
            return true
        }
        attachment.bounds = NSRect(origin: .zero, size: size)
        return attachment
    }
}
