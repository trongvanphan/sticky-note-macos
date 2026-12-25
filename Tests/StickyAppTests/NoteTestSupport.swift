import AppKit
import StickyCore
import Testing
@testable import StickyApp

/// The real controller, store and windows on a temporary folder, with a pretend desktop: no window ever shows.
@MainActor
final class TestDesk {
    static let main = CGRect(x: 0, y: 0, width: 1440, height: 860)
    static let second = CGRect(x: 1440, y: 0, width: 1920, height: 1055)

    let home: URL
    let store: NoteStore
    let preferences: Preferences
    private let defaultsName = "test." + UUID().uuidString
    private let state = State()
    private(set) var notes: NotesController!

    @MainActor final class State {
        var screens = [TestDesk.main]
        var pointer = CGPoint(x: 700, y: 400)
        var visible: [ObjectIdentifier] = []
        weak var key: NSWindow?
        var gathered: [ObjectIdentifier] = []
    }
    var screens: [CGRect] {
        get { state.screens }
        set { state.screens = newValue }
    }
    var pointer: CGPoint {
        get { state.pointer }
        set { state.pointer = newValue }
    }

    /// The windows that were brought to the space in front.
    var gathered: [ObjectIdentifier] { state.gathered }

    init() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        home = FileManager.default.temporaryDirectory.appendingPathComponent("StickyAppTests-" + UUID().uuidString)
        store = try NoteStore(home: home)
        preferences = Preferences(defaults: try #require(UserDefaults(suiteName: defaultsName)))
        let state = state
        var desktop = Desktop()
        desktop.screens = { state.screens }
        desktop.pointer = { state.pointer }
        desktop.animates = { false }
        desktop.show = { window in
            state.visible.removeAll { $0 == ObjectIdentifier(window) }
            state.visible.append(ObjectIdentifier(window))
        }
        desktop.gather = { window in
            state.gathered.append(ObjectIdentifier(window))
            desktop.show(window)
        }
        desktop.focus = { window in
            state.visible.removeAll { $0 == ObjectIdentifier(window) }
            state.visible.append(ObjectIdentifier(window))
            guard state.key !== window, window.canBecomeKey else { return }
            state.key?.resignKey()
            state.key = window
            window.becomeKey()
        }
        desktop.hide = { window in
            state.visible.removeAll { $0 == ObjectIdentifier(window) }
            guard state.key === window else { return }
            state.key = nil
            window.resignKey()
        }
        notes = NotesController(store: store, preferences: preferences, desktop: desktop)
    }

    deinit {
        UserDefaults().removePersistentDomain(forName: defaultsName)
        try? FileManager.default.removeItem(at: home) // A leftover temporary folder harms nobody.
    }

    func window(_ id: UUID) throws -> NoteWindow { try #require(notes.window(for: id)) }
    func isVisible(_ window: NSWindow) -> Bool { state.visible.contains(ObjectIdentifier(window)) }
    var frontWindow: ObjectIdentifier? { state.visible.last }
    /// The user clicks another app.
    func clickElsewhere() {
        let key = state.key
        state.key = nil
        key?.resignKey()
    }
    /// The user clicks the note.
    func click(_ window: NoteWindow) {
        window.wantsKeyboard = true
        notes.desktop.focus(window)
    }

    /// A note with this text, open, with the cursor at its end.
    func note(_ text: String = "", at frame: CGRect? = nil, layer: Layer = .desktop) throws -> NoteWindow {
        let note = store.create(
            Note(layer: layer, frame: frame ?? CGRect(x: 300, y: 300, width: 260, height: 240)), body: RichText(text))
        return try window(note.id)
    }
}

extension NoteTextView {
    /// As typed on the keyboard, one character at a time.
    func type(_ text: String) {
        for character in text {
            nextEvent()
            switch character {
            case "\n": insertNewline(nil)
            case "\t": insertTab(nil)
            default: insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0))
            }
        }
    }
    /// Undo groups what happens in one event. In a test everything would be one.
    func nextEvent() {
        autoreleasepool { _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.001)) }
    }
    func undo() { nextEvent(); undoManager?.undo() }
    func select(_ words: String) { setSelectedRange((string as NSString).range(of: words)) }
    func attribute(_ key: NSAttributedString.Key, on words: String) -> Any? {
        let range = (string as NSString).range(of: words)
        return range.location == NSNotFound ? nil : textStorage?.attribute(key, at: range.location, effectiveRange: nil)
    }
}

func samplePNG(width: Int, height: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor.systemTeal.setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}
