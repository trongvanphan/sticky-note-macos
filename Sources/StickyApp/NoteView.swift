import AppKit
import StickyCore

/// A whole note as one view: paper, header and text. Knows nothing of windows or the store, so it can also be drawn
/// without them (StickyRender).
final class NoteView: NSView {
    let header = NoteHeaderView()
    let textView: NoteTextView
    let scrollView = NSScrollView()
    private let paper = NSView()
    private var glass: NSVisualEffectView?
    /// The system switched between light and dark.
    var onAppearanceChange: (() -> Void)?
    private var isHovered = false { didSet { updateControls() } }
    var isFocused = false { didSet { updateControls() } }
    var isCollapsed = false {
        didSet { if isCollapsed != oldValue { updateHeaderText() } }
    }
    private var progress: String = ""
    private(set) var title = ""

    init(look: NoteLook, imageURL: @escaping (String) -> URL, addImage: @escaping (Data) -> String?) {
        textView = NoteTextView(look: look, imageURL: imageURL, addImage: addImage)
        super.init(frame: NSRect(origin: .zero, size: Note.defaultSize))
        wantsLayer = true
        paper.wantsLayer = true
        paper.layer?.cornerRadius = Metrics.cornerRadius
        paper.layer?.cornerCurve = .continuous
        layer?.cornerRadius = Metrics.cornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        scrollView.drawsBackground = false
        scrollView.contentView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.scrollerStyle = .overlay
        scrollView.autohidesScrollers = true
        scrollView.verticalScrollElasticity = .automatic
        scrollView.documentView = textView
        for view in [paper, scrollView, header] { addSubview(view) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    func apply(_ look: NoteLook, layer: Layer) {
        textView.look = look
        header.apply(look, layer: layer)
        let isGlass = look.isTranslucent && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        setGlass(isGlass, isDark: look.isDark)
        paper.layer?.backgroundColor = look.background.withAlphaComponent(isGlass ? Self.glassTint : 1).cgColor
        paper.layer?.borderWidth = 0.5
        paper.layer?.borderColor = look.ink.withAlphaComponent(look.isDark ? 0.16 : 0.1).cgColor
        // A light scroller on dark paper, and the other way round.
        scrollView.scrollerKnobStyle = look.isDark ? .light : .dark
    }

    /// How much paper is left when it is translucent: enough to read on any wallpaper.
    static let glassTint: CGFloat = 0.62

    /// Off for pictures: only the window server can draw what is behind a window.
    var showsGlass = true { didSet { glass?.isHidden = !showsGlass } }

    private func setGlass(_ on: Bool, isDark: Bool) {
        guard on else { glass?.removeFromSuperview(); glass = nil; return }
        let view = glass ?? {
            let view = NSVisualEffectView(frame: bounds)
            view.blendingMode = .behindWindow
            view.material = .underWindowBackground
            // Also when another app is active, which is nearly always.
            view.state = .active
            view.autoresizingMask = [.width, .height]
            view.maskImage = Self.mask
            addSubview(view, positioned: .below, relativeTo: paper)
            return view
        }()
        glass = view
    }

    /// A stretchable rounded rectangle: the blur behind a window ignores the corners of layers.
    private static let mask: NSImage = {
        let radius = Metrics.cornerRadius
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }()

    /// Takes title and count from the text.
    func updateSummary() {
        let text = textView.string
        progress = ListEditing.progress(in: text).map { "\($0.done)/\($0.total)" } ?? ""
        title = ListEditing.title(of: text)
        updateHeaderText()
    }

    private func updateHeaderText() {
        header.text = isCollapsed ? (title.isEmpty ? L("Empty Note") : title) : progress
    }

    override func layout() {
        super.layout()
        paper.frame = bounds
        header.frame = NSRect(x: 0, y: 0, width: bounds.width, height: Metrics.headerHeight)
        scrollView.frame = NSRect(x: 0, y: Metrics.headerHeight, width: bounds.width, height: max(0, bounds.height - Metrics.headerHeight))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    private func updateControls() {
        header.setControls(visible: isHovered || isFocused, animated: window != nil && !Motion.isReduced)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        onAppearanceChange?()
    }
}

@MainActor enum Motion {
    static var isReduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}
