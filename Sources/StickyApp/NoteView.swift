import AppKit
import StickyCore

/// A whole note as one view: paper, header and text. Knows nothing of windows or the store, so it can also be drawn
/// without them (StickyRender).
final class NoteView: NSView {
    let header = NoteHeaderView()
    let textView: NoteTextView
    let scrollView = NSScrollView()
    private let paper = NSView()
    /// The picture of the note, under text and controls.
    let backdrop = BackdropView()
    private var given: (look: NoteLook, layer: Layer)?
    private var glass: NSVisualEffectView?
    /// The system switched between light and dark.
    var onAppearanceChange: (() -> Void)?
    private(set) var isHovered = false { didSet { stateChanged() } }
    var isFocused = false { didSet { stateChanged() } }
    private func stateChanged() {
        updateControls()
        updatePaper(animated: true)
    }
    var isCollapsed = false {
        didSet { if isCollapsed != oldValue { updateHeaderText() } }
    }
    private var progress: String = ""
    /// The chip or the banner of a reminder. The text gives it room, so it never covers a line.
    var footer: (NSView & NoteFooter)? {
        didSet {
            guard footer !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let footer {
                footer.apply(textView.look)
                addSubview(footer)
                if window != nil, !Motion.isReduced { footer.fadeIn() }
            }
            updatePaper(animated: true)
            needsLayout = true
            layoutSubtreeIfNeeded()
            // Only for somebody who is writing: a note that is read stays where it was scrolled to.
            if isFocused { textView.scrollRangeToVisible(textView.selectedRange()) }
        }
    }
    func isFooter(at point: NSPoint) -> Bool { footer.map { $0.frame.contains(convert(point, from: nil)) } ?? false }
    private(set) var title = ""

    init(look: NoteLook, imageURL: @escaping (String) -> URL, addImage: @escaping (Data) -> String?,
         addFile: @escaping (URL) -> String? = { _ in nil }) {
        textView = NoteTextView(look: look, imageURL: imageURL, addImage: addImage, addFile: addFile)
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
        for view in [backdrop, paper, scrollView, header] { addSubview(view) }
        backdrop.isHidden = true
        backdrop.onChange = { [weak self] in
            guard let self, let given else { return }
            apply(given.look, layer: given.layer)
        }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    /// The veil in `look` is set here, because it depends on the picture. Until that is read, the note is plain paper.
    func apply(_ look: NoteLook, layer: Layer) {
        given = (look, layer)
        var look = look
        var waiting = look
        waiting.veil = textView.look.veil
        if textView.hasMarkedText(), waiting == textView.look {
            // A new look would end the word that is being composed (F-20), and a picture can wait for it.
            look = waiting
            textView.whenComposed = { [weak self] in
                guard let self, let given else { return }
                apply(given.look, layer: given.layer)
            }
        } else {
            textView.whenComposed = nil
            look.veil = backdrop.picture.map { look.tone.veil(over: $0) }
        }
        textView.look = look
        header.apply(look, layer: layer)
        footer?.apply(look)
        let isGlass = look.veil == nil && look.isTranslucent && (isPicture || !reducesTransparency())
        setGlass(isGlass && !isPicture)
        self.isGlass = isGlass
        // With a picture the paper lies at the very bottom and the picture on it, as faint as the veil makes it. The colours are
        // the same as with the paper on top, whose soft corners would let the bare picture shine out as a rim.
        self.layer?.backgroundColor = look.veil == nil ? nil : look.background.cgColor
        backdrop.alphaValue = 1 - (look.veil ?? 0)
        backdrop.isHidden = look.veil == nil
        updatePaper(animated: false)
        paper.layer?.borderWidth = 0.5
        paper.layer?.borderColor = look.ink.withAlphaComponent(look.isDark ? 0.16 : 0.1).cgColor
        // A light scroller on dark paper, and the other way round.
        scrollView.scrollerKnobStyle = look.isDark ? .light : .dark
    }

    /// How much paper is left when it is translucent: enough to read on any wallpaper.
    static let glassTint: CGFloat = 0.62
    private var isGlass = false
    /// Tests set this: it is a setting of the Mac they run on.
    var reducesTransparency: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }
    /// Nobody uses the note, and it asks for nothing: a translucent one steps back (F-49).
    var isAtRest: Bool { !isHovered && !isFocused && footer == nil }

    /// The one place that says how solid the paper is.
    private func updatePaper(animated: Bool) {
        guard let layer = paper.layer else { return }
        let look = textView.look
        let color = look.veil == nil ? look.background.withAlphaComponent(isGlass && isAtRest ? Self.glassTint : 1).cgColor : nil
        guard layer.backgroundColor != color else { return }
        if animated, window != nil, !Motion.isReduced {
            let fade = CABasicAnimation(keyPath: "backgroundColor")
            fade.fromValue = layer.presentation()?.backgroundColor ?? layer.backgroundColor
            // Quick to read, slow to step back: the pointer often only crosses the note.
            fade.duration = isAtRest ? Metrics.stepBack : Metrics.animation
            // Stepping back begins gently too, so that a pointer that slips out and in again leaves no flicker.
            fade.timingFunction = CAMediaTimingFunction(name: isAtRest ? .easeInEaseOut : .easeOut)
            layer.add(fade, forKey: "paper")
        } else if !animated { layer.removeAnimation(forKey: "paper") }
        layer.backgroundColor = color
    }

    /// Pictures look the same on every Mac, and leave out the blur: only the window server can draw it.
    var isPicture = false

    private func setGlass(_ on: Bool) {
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
        backdrop.frame = bounds
        header.frame = NSRect(x: 0, y: 0, width: bounds.width, height: Metrics.headerHeight)
        scrollView.frame = NSRect(x: 0, y: Metrics.headerHeight, width: bounds.width, height: max(0, bounds.height - Metrics.headerHeight))
        guard let footer else { return }
        let height = footer.height(in: NSSize(width: bounds.width, height: scrollView.frame.height))
        footer.isHidden = isCollapsed
        footer.frame = NSRect(x: 0, y: bounds.height - height, width: bounds.width, height: height)
        scrollView.frame.size.height = max(0, scrollView.frame.height - height)
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }
    func pointerLeft() { if isHovered { isHovered = false } }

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
