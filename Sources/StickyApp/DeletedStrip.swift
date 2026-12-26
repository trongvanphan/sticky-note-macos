import AppKit
import StickyCore

/// Lies for some seconds where a note was that has just been deleted, and brings it back with a click (F-50). It never takes the
/// keyboard, which is with the app of the user again: what they type there must not get lost in a strip.
final class DeletedStrip: NSPanel {
    static let duration: TimeInterval = 6

    let id: UUID
    var button: PaperButton { content.button }
    private let content: DeletedStripView
    private let onUndo: () -> Void

    init(id: UUID, look: NoteLook, over note: NoteWindow, onUndo: @escaping () -> Void) {
        self.id = id
        self.onUndo = onUndo
        content = DeletedStripView(look: look, noteWidth: note.frame.width)
        // On the header, as if that were left of the note.
        let size = content.frame.size
        super.init(contentRect: NSRect(x: (note.frame.midX - size.width / 2).rounded(), y: note.frame.maxY - size.height,
                                       width: size.width, height: size.height),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        canHide = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
        isExcludedFromWindowsMenu = true
        level = note.level
        collectionBehavior = note.collectionBehavior
        contentView = content
        button.target = self
        button.action = #selector(undoDelete)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// `finished` when nothing is left to see. Undo works until then.
    func fadeOut(finished: @escaping @MainActor () -> Void) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Metrics.stepBack
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            animator().alphaValue = 0
        }, completionHandler: { MainActor.assumeIsolated(finished) })
    }

    @objc private func undoDelete() { onUndo() }
}

/// What the strip shows. Apart from the window, so that it can be drawn without one.
final class DeletedStripView: NSView {
    let button = PaperButton(L("Undo"))
    private let label = NSTextField(labelWithString: L("Note deleted"))

    /// As wide as the note was, but a wide note does not leave a bar across the screen.
    init(look: NoteLook, noteWidth: CGFloat) {
        super.init(frame: NSRect(x: 0, y: 0, width: min(noteWidth, Note.defaultSize.width), height: Metrics.strip))
        wantsLayer = true
        layer?.cornerRadius = Metrics.cornerRadius
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = look.background.cgColor
        layer?.borderWidth = 0.5
        layer?.borderColor = look.ink.withAlphaComponent(look.isDark ? 0.16 : 0.1).cgColor

        button.look = look
        button.setAccessibilityLabel(L("Undo Delete"))
        let edge = (Metrics.strip - Metrics.stripButton) / 2, width = button.fittingWidth
        button.frame = NSRect(x: bounds.width - width - edge, y: edge, width: width, height: Metrics.stripButton)

        label.font = .systemFont(ofSize: 12)
        label.textColor = look.ink
        label.sizeToFit()
        // The narrowest note has no room for the longer words, least of all in Vietnamese.
        if Metrics.textInset.width + label.frame.width + 6 > button.frame.minX {
            label.stringValue = L("Deleted")
            label.sizeToFit()
        }
        // The letters begin where those of the note did; the field has 2 points of its own before them.
        label.setFrameOrigin(NSPoint(x: Metrics.textInset.width - 2, y: ((bounds.height - label.frame.height) / 2).rounded()))
        for view in [label, button] { addSubview(view) }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
}
