import AppKit
import StickyCore

/// Draws the Library and Settings as they would look on screen, without showing a window. For StickyRender and for
/// looking at a change; the app itself never calls this.
@MainActor
public enum Pictures {
    /// The Library with the notes of `store`. `selected` counts from the first card.
    public static func library(store: NoteStore, showsDeleted: Bool = false, query: String = "", selected: [Int] = [],
                               size: NSSize = NSSize(width: 880, height: 560), dark: Bool) -> NSBitmapImageRep? {
        library(store: store, showsDeleted: showsDeleted, query: query, selected: selected, size: size, dark: dark, reminders: ReminderSystem())
    }

    static func library(store: NoteStore, showsDeleted: Bool = false, only paper: Paper? = nil, query: String = "", selected: [Int] = [],
                        size: NSSize, dark: Bool, reminders: ReminderSystem) -> NSBitmapImageRep? {
        let notes = NotesController(store: store, preferences: samplePreferences(), desktop: Desktop(show: { _ in }, gather: { _ in }, focus: { _ in }))
        // Not started: nothing rings in a picture.
        _ = ReminderCenter(notes: notes, system: reminders)
        let library = LibraryWindowController(notes: notes)
        guard let window = library.window else { return nil }
        window.setContentSize(size)
        window.contentView?.layoutSubtreeIfNeeded()
        library.loadsAtOnce = true
        library.activate()
        library.select(showsDeleted ? .deleted : .notes)
        if let paper { library.show(only: paper) }
        if !query.isEmpty { library.search(query) }
        library.grid.selectionIndexPaths = Set(selected.map { IndexPath(item: $0, section: 0) })
        return picture(of: window, dark: dark)
    }

    /// `shortcutMessage` shows the form with a complaint about a shortcut in it.
    public static func settings(dark: Bool, needsApproval: Bool = false, shortcutMessage: String? = nil) -> NSBitmapImageRep? {
        let preferences = samplePreferences()
        let settings = SettingsWindowController(
            preferences: preferences, hotKeys: HotKeyCenter(preferences: preferences) { _ in },
            home: FileManager.default.temporaryDirectory,
            loginItem: LoginItem(status: { needsApproval ? .requiresApproval : .enabled }, setEnabled: { _ in }))
        if let shortcutMessage { settings.recorders[.peek]?.onMessage(shortcutMessage) }
        return settings.window.flatMap { picture(of: $0, dark: dark) }
    }

    static func noteShortcuts(dark: Bool) -> NSBitmapImageRep? {
        let preferences = samplePreferences()
        return picture(of: NoteShortcutsSheet(preferences: preferences, hotKeys: HotKeyCenter(preferences: preferences) { _ in }), dark: dark)
    }

    /// Never the user's own settings: nothing is stored under this name.
    private static func samplePreferences() -> Preferences {
        Preferences(defaults: UserDefaults(suiteName: "io.github.trongvanphan.sticky-note.pictures") ?? .standard)
    }

    private static func picture(of window: NSWindow, dark: Bool) -> NSBitmapImageRep? {
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        // The frame view has the title bar and toolbar in it.
        guard let view = window.contentView?.superview else { return nil }
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * 2), pixelsHigh: Int(view.bounds.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0)?.retagging(with: .sRGB) else { return nil }
        bitmap.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap
    }
}
