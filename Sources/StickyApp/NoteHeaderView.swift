import AppKit
import StickyCore

/// The top of a note: the place to grab it, with controls that show only when they are wanted.
final class NoteHeaderView: NSView {
    let closeButton = HeaderButton(symbol: "xmark", label: L("Close"))
    let paperButton = HeaderButton(symbol: "paintpalette", label: L("Paper"))
    let layerButton = HeaderButton(symbol: "square.3.layers.3d.bottom.filled", label: L("Layer"))
    let moreButton = HeaderButton(symbol: "ellipsis", label: L("More"))
    private let label = NSTextField(labelWithString: "")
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
        for button in buttons {
            button.alphaValue = 0
            addSubview(button)
        }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func apply(_ look: NoteLook, layer: Layer) {
        label.textColor = look.secondaryInk
        for button in buttons { button.tint = look.secondaryInk }
        layerButton.setSymbol(layer.symbol)
        layerButton.setAccessibilityValue(layer.title)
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
        closeButton.frame = NSRect(x: edge, y: y, width: side, height: side)
        for (index, button) in [moreButton, layerButton, paperButton].enumerated() {
            button.frame = NSRect(x: bounds.width - edge - side * CGFloat(index + 1), y: y, width: side, height: side)
        }
        // Centred on the note, so that it stays where it is when the controls come and go.
        let taken = showsControls ? bounds.width - paperButton.frame.minX + 4 : Metrics.textInset.width
        let width = max(0, bounds.width - 2 * taken)
        let height = label.intrinsicContentSize.height
        label.isHidden = width < 24
        label.frame = NSRect(x: taken, y: ((Metrics.headerHeight - height) / 2).rounded(), width: width, height: height)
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

    func setSymbol(_ name: String) {
        guard name != symbol else { return }
        symbol = name
        drawSymbol()
    }

    private func drawSymbol() {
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
