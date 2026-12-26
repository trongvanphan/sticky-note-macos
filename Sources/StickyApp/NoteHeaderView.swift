import AppKit
import StickyCore

/// The top of a note: the place to grab it, with controls that show only when they are wanted.
final class NoteHeaderView: NSView {
    let closeButton = HeaderButton(symbol: "xmark", label: L("Close"))
    let paperButton = HeaderButton(symbol: "paintpalette", label: L("Paper"))
    let layerButton = HeaderButton(symbol: "square.3.layers.3d.bottom.filled", label: L("Layer"))
    let moreButton = HeaderButton(symbol: "ellipsis", label: L("More"))
    /// Shown only on a locked note, also at rest: it says why typing does nothing. Unlocks.
    let lockButton = HeaderButton(symbol: "lock.fill", label: L("Unlock"))
    /// The app the note shows with, also at rest: it says why the note comes and goes. Opens the choice of apps.
    let appButton = HeaderButton(symbol: "app.dashed", label: "")
    private let label = NSTextField(labelWithString: "")
    let reminderBadge = ReminderBadge()
    private var buttons: [HeaderButton] { [closeButton, paperButton, layerButton, moreButton] }
    /// The note window moves itself.
    weak var mover: NoteMover?

    /// The title of a collapsed note, or the count of its checklist.
    var text = "" {
        didSet { if text != oldValue { label.stringValue = text; needsLayout = true } }
    }
    private(set) var showsControls = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.cell?.truncatesLastVisibleLine = true
        addSubview(label)
        reminderBadge.isHidden = true
        addSubview(reminderBadge)
        for button in buttons {
            button.alphaValue = 0
            addSubview(button)
        }
        for button in [lockButton, appButton] {
            button.isHidden = true
            addSubview(button)
        }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func apply(_ look: NoteLook, layer: Layer) {
        label.textColor = look.secondaryInk
        reminderBadge.look = look
        for button in buttons + [lockButton] { button.tint = look.secondaryInk }
        layerButton.setSymbol(layer.symbol)
        layerButton.setAccessibilityValue(layer.title)
    }

    var app: String? {
        didSet {
            guard app != oldValue else { return }
            appButton.isHidden = app == nil
            if let other = app.map(OtherApp.init) {
                let label = String(format: L("Shows only with %@"), other.name)
                appButton.picture = other.icon(14)
                appButton.toolTip = label
                appButton.setAccessibilityLabel(label)
            }
            needsLayout = true
        }
    }
    /// What stands on the left also at rest, from the edge.
    private var resting: [HeaderButton] { [lockButton, appButton].filter { !$0.isHidden } }

    var isLocked: Bool {
        get { !lockButton.isHidden }
        set {
            guard newValue != isLocked else { return }
            lockButton.isHidden = !newValue
            needsLayout = true
        }
    }

    /// The time of the reminder, or nil without one.
    func setReminder(_ time: String?, isDue: Bool) {
        reminderBadge.isHidden = time == nil
        reminderBadge.isDue = isDue
        reminderBadge.time = time ?? ""
        needsLayout = true
    }

    func setControls(visible: Bool, animated: Bool) {
        guard visible != showsControls else { return }
        showsControls = visible
        needsLayout = true
        guard animated else { return buttons.forEach { $0.alphaValue = visible ? 1 : 0 } }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Metrics.animation
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for button in buttons { button.animator().alphaValue = visible ? 1 : 0 }
        }
    }

    override func layout() {
        super.layout()
        let side = HeaderButton.side
        let y = (Metrics.headerHeight - side) / 2
        // The icons, not their larger click areas, line up with the text.
        let edge = Metrics.textInset.width - (side - 11) / 2
        // Lock and app stay where they are when the controls come and go.
        for (index, button) in (resting + [closeButton]).enumerated() {
            button.frame = NSRect(x: edge + side * CGFloat(index), y: y, width: side, height: side)
        }
        for (index, button) in [moreButton, layerButton, paperButton].enumerated() {
            button.frame = NSRect(x: bounds.width - edge - side * CGFloat(index + 1), y: y, width: side, height: side)
        }
        // Centred on the note, so that it stays where it is when the controls come and go.
        let taken = showsControls ? max(bounds.width - paperButton.frame.minX + 4, closeButton.frame.maxX + 2) : resting.last.map { $0.frame.maxX + 2 } ?? Metrics.textInset.width
        let width = max(0, bounds.width - 2 * taken)
        let height = label.intrinsicContentSize.height
        label.isHidden = width < 24
        label.frame = NSRect(x: taken, y: ((Metrics.headerHeight - height) / 2).rounded(), width: width, height: height)
        if !reminderBadge.isHidden { layOutReminder() }
    }

    /// Count or title, and the bell beside it. Together they stay in the middle as long as the controls leave them there.
    private func layOutReminder() {
        let left = showsControls ? closeButton.frame.maxX + 2 : resting.last.map { $0.frame.maxX + 2 } ?? Metrics.textInset.width - ReminderBadge.padding
        let right = showsControls ? paperButton.frame.minX - 2 : bounds.width - Metrics.textInset.width + ReminderBadge.padding
        let room = right - left, words = text.isEmpty ? 0 : ceil(label.intrinsicContentSize.width) + 4, gap: CGFloat = 1
        // A title can be cut, a count has to be whole; 48 is enough to know a title by.
        let leastWords = min(words, 48), full = reminderBadge.fullWidth, bell = ReminderBadge.bellWidth
        reminderBadge.showsTime = leastWords + gap + full <= room || words == 0 && full <= room
        let badge = reminderBadge.showsTime ? full : bell
        let shown = words > 0 && leastWords + gap + badge <= room ? min(words, room - gap - badge) : 0
        let total = badge + (shown > 0 ? shown + gap : 0)
        let x = max(left, min(right - total, ((bounds.width - total) / 2).rounded()))
        label.isHidden = shown == 0
        label.frame.origin.x = x
        label.frame.size.width = shown
        // A locked note with an app has no room for it at the least width while the pointer is on it.
        reminderBadge.alphaValue = bell <= room ? 1 : 0
        reminderBadge.frame = bell > room ? .zero : NSRect(x: x + total - badge, y: (Metrics.headerHeight - 22) / 2, width: badge, height: 22)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === label ? self : hit
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { mover?.toggleCollapsed(nil) } else { mover?.beginMove(at: NSEvent.mouseLocation) }
    }
    override func mouseDragged(with event: NSEvent) {
        mover?.move(to: NSEvent.mouseLocation, snaps: !event.modifierFlags.contains(.command))
    }
    override func mouseUp(with event: NSEvent) { mover?.endMove() }
}

@MainActor protocol NoteMover: AnyObject {
    /// Points are in screen coordinates.
    func beginMove(at mouse: NSPoint)
    func move(to mouse: NSPoint, snaps: Bool)
    func endMove()
    func toggleCollapsed(_ sender: Any?)
}

/// A small icon in secondary ink, with a soft spot behind it while the pointer is on it.
final class HeaderButton: NSButton {
    static let side: CGFloat = 22
    private var symbol = ""
    private var isHovered = false { didSet { needsDisplay = true } }

    init(symbol: String, label: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))
        isBordered = false
        imagePosition = .imageOnly
        toolTip = label
        setAccessibilityLabel(label)
        setSymbol(symbol)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    var tint: NSColor = .secondaryLabelColor {
        didSet { if tint != oldValue { drawSymbol() } }
    }

    /// In its own colours, instead of a symbol.
    var picture: NSImage? { didSet { if let picture { image = picture } } }

    func setSymbol(_ name: String) {
        guard name != symbol else { return }
        symbol = name
        drawSymbol()
    }

    private func drawSymbol() {
        guard picture == nil else { return }
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .medium).applying(.init(paletteColors: [tint])))
    }

    override func draw(_ dirtyRect: NSRect) {
        if isHovered || isHighlighted {
            tint.withAlphaComponent(isHighlighted ? 0.24 : 0.14).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        }
        guard let image else { return }
        let place = NSRect(x: (bounds.width - image.size.width) / 2, y: (bounds.height - image.size.height) / 2,
                           width: image.size.width, height: image.size.height)
        image.draw(in: place, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }
}

extension Layer {
    var title: String {
        switch self {
        case .desktop: L("Desktop")
        case .normal: L("Normal")
        case .floating: L("Floating")
        }
    }
    var symbol: String {
        switch self {
        case .desktop: "square.3.layers.3d.bottom.filled"
        case .normal: "square.3.layers.3d.middle.filled"
        case .floating: "square.3.layers.3d.top.filled"
        }
    }
}

extension Paper {
    var title: String {
        switch self {
        case .yellow: L("Yellow")
        case .peach: L("Peach")
        case .pink: L("Pink")
        case .lilac: L("Lilac")
        case .sky: L("Sky")
        case .mint: L("Mint")
        case .sand: L("Sand")
        case .graphite: L("Graphite")
        }
    }
}
