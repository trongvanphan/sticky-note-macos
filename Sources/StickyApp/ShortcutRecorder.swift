import AppKit
import Carbon

/// A field that shows a global shortcut and records a new one.
/// Click or Space starts, Escape or a click elsewhere cancels, Delete clears.
@MainActor
final class ShortcutRecorder: NSView {
    var shortcut: Shortcut? { didSet { refresh() } }
    /// Asked before a combination is taken. Returns what to tell the user when it cannot be used.
    var problem: (Shortcut) -> String? = { _ in nil }
    var onChange: (Shortcut?) -> Void = { _ in }
    /// True while recording; the global shortcuts must rest then.
    var onRecording: (Bool) -> Void = { _ in }
    /// A reason why the last combination was not taken, or `nil`.
    var onMessage: (String?) -> Void = { _ in }

    private(set) var isRecording = false {
        didSet {
            guard isRecording != oldValue else { return }
            heldModifiers = []
            onRecording(isRecording)
            refresh()
        }
    }
    private var heldModifiers: NSEvent.ModifierFlags = []
    private let clearButton = NSButton()

    init(label: String) {
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(label)
        setAccessibilityHelp(L("Press to record a shortcut"))
        focusRingType = .exterior

        clearButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: nil)
        clearButton.isBordered = false
        clearButton.contentTintColor = .tertiaryLabelColor
        clearButton.target = self
        clearButton.action = #selector(clear)
        clearButton.refusesFirstResponder = true
        clearButton.setAccessibilityLabel(L("Clear Shortcut"))
        clearButton.toolTip = L("Clear Shortcut")
        clearButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(clearButton)
        NSLayoutConstraint.activate([
            clearButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            clearButton.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        refresh()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// What the field says.
    var text: String {
        if isRecording { return heldModifiers.isEmpty ? L("Type Shortcut") : heldModifiers.glyphs }
        return shortcut?.glyphs ?? L("None")
    }

    private func refresh() {
        clearButton.isHidden = shortcut == nil || isRecording
        setAccessibilityValue(text)
        needsDisplay = true
    }

    // MARK: Recording

    func startRecording() {
        guard !isRecording else { return }
        window?.makeFirstResponder(self)
        onMessage(nil)
        isRecording = true
    }

    /// Takes one key press. The window's shortcuts must not see it.
    func record(_ event: NSEvent) {
        let isPlain = event.modifierFlags.isDisjoint(with: [.control, .option, .command, .shift])
        switch Int(event.keyCode) {
        case kVK_Escape where isPlain:
            isRecording = false
        case kVK_Delete where isPlain, kVK_ForwardDelete where isPlain:
            isRecording = false
            clear()
        case kVK_Tab where event.modifierFlags.isDisjoint(with: [.control, .option, .command]):
            isRecording = false
            if event.modifierFlags.contains(.shift) { window?.selectPreviousKeyView(nil) } else { window?.selectNextKeyView(nil) }
        default:
            guard let new = Shortcut(event: event) else {
                onMessage(L("Add Control, Option or Command to the key."))
                return NSSound.beep()
            }
            if let reason = problem(new) {
                onMessage(reason)
                return NSSound.beep()
            }
            isRecording = false
            onMessage(nil)
            guard new != shortcut else { return }
            shortcut = new
            onChange(new)
        }
    }

    @objc private func clear() {
        onMessage(nil)
        guard shortcut != nil else { return }
        shortcut = nil
        onChange(nil)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording, event.type == .keyDown else { return super.performKeyEquivalent(with: event) }
        record(event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        if isRecording { return record(event) }
        guard event.modifierFlags.isDisjoint(with: [.control, .option, .command]) else { return super.keyDown(with: event) }
        switch Int(event.keyCode) {
        case kVK_Space, kVK_Return: startRecording()
        case kVK_Delete, kVK_ForwardDelete: clear()
        default: super.keyDown(with: event)
        }
    }

    override func flagsChanged(with event: NSEvent) {
        guard isRecording else { return super.flagsChanged(with: event) }
        heldModifiers = event.modifierFlags.intersection([.control, .option, .shift, .command])
        refresh()
    }

    override func mouseDown(with event: NSEvent) {
        if isRecording { isRecording = false } else { startRecording() }
    }

    override func accessibilityPerformPress() -> Bool {
        startRecording()
        return true
    }

    override var acceptsFirstResponder: Bool { true }
    override func resignFirstResponder() -> Bool {
        isRecording = false
        return super.resignFirstResponder()
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        if let newWindow {
            NotificationCenter.default.addObserver(self, selector: #selector(windowResignedKey),
                                                   name: NSWindow.didResignKeyNotification, object: newWindow)
        }
    }

    /// The global shortcuts must work again as soon as the user is somewhere else.
    @objc private func windowResignedKey() { isRecording = false }

    // MARK: Drawing

    override var intrinsicContentSize: NSSize { NSSize(width: 150, height: 24) }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { outline.fill() }
    private var outline: NSBezierPath { NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6) }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlBackgroundColor.setFill()
        outline.fill()
        (isRecording ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        outline.stroke()

        let isQuiet = isRecording ? heldModifiers.isEmpty : shortcut == nil
        let string = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
            .foregroundColor: isQuiet ? NSColor.secondaryLabelColor : NSColor.labelColor,
        ])
        let size = string.size()
        string.draw(at: NSPoint(x: ((bounds.width - size.width) / 2).rounded(), y: ((bounds.height - size.height) / 2).rounded()))
    }
}
