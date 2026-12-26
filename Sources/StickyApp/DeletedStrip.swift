import AppKit
import StickyCore

/// Lies for some seconds where a note was that has just been deleted, and brings it back with a click (F-50). It never takes the
/// keyboard, which is with the app of the user again: what they type there must not get lost in a strip.
final class DeletedStrip: NSPanel {
    static let size = NSSize(width: 212, height: 36)
    static let duration: TimeInterval = 6

    let id: UUID
    let button = PaperButton(L("Undo"), style: .soft)
    private let onUndo: () -> Void

    init(id: UUID, look: NoteLook, over note: NoteWindow, onUndo: @escaping () -> Void) {
        self.id = id
        self.onUndo = onUndo
        // On the header, where the button was that deleted it.
        super.init(contentRect: NSRect(x: note.frame.midX - Self.size.width / 2, y: note.frame.maxY - Self.size.height,
                                       width: Self.size.width, height: Self.size.height),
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
        contentView = makeContent(look)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    private func makeContent(_ look: NoteLook) -> NSView {
        let content = NSView(frame: NSRect(origin: .zero, size: Self.size))
        content.wantsLayer = true
        content.layer?.cornerRadius = Metrics.cornerRadius
        content.layer?.cornerCurve = .continuous
        content.layer?.backgroundColor = look.background.cgColor
        content.layer?.borderWidth = 0.5
        content.layer?.borderColor = look.ink.withAlphaComponent(look.isDark ? 0.16 : 0.1).cgColor
        let label = NSTextField(labelWithString: L("Note deleted"))
        label.font = .systemFont(ofSize: 12)
        label.textColor = look.ink
        label.sizeToFit()
        label.setFrameOrigin(NSPoint(x: Metrics.textInset.width, y: ((Self.size.height - label.frame.height) / 2).rounded()))
        button.look = look
        button.target = self
        button.action = #selector(undoDelete)
        let width = button.fittingWidth
        button.frame = NSRect(x: Self.size.width - width - 6, y: 6, width: width, height: Self.size.height - 12)
        content.addSubview(label)
        content.addSubview(button)
        return content
    }

    @objc private func undoDelete() { onUndo() }
}
