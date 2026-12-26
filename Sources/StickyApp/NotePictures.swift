import AppKit
import StickyCore

/// Draws a note as it would look on screen, without showing a window. For StickyRender; the app itself never calls this.
@MainActor
public enum NotePictures {
    /// At 2x, without shadow. A translucent note is drawn without the blur behind it, which only the window server has.
    public static func note(
        _ note: Note, body: RichText, dark: Bool, showsControls: Bool = false, design: String = "system",
        images: URL = FileManager.default.temporaryDirectory
    ) -> NSBitmapImageRep? {
        draw(note, body: body, dark: dark, showsControls: showsControls, design: design, images: images)
    }

    /// With the strip of a note that records.
    public static func recording(_ note: Note, body: RichText, dark: Bool) -> NSBitmapImageRep? {
        draw(note, body: body, dark: dark) { view in
            let bar = VoiceBar()
            bar.activity = .recording(since: Date(timeIntervalSince1970: 1_798_210_800))
            view.footer = bar
        }
    }

    /// `prepare` changes the view before it is laid out.
    static func draw(
        _ note: Note, body: RichText, dark: Bool, showsControls: Bool = false, design: String = "system",
        images: URL = FileManager.default.temporaryDirectory, prepare: (NoteView) -> Void = { _ in }
    ) -> NSBitmapImageRep? {
        let view = NoteView(look: NoteLook(), imageURL: { images.appendingPathComponent($0) }, addImage: { _ in nil })
        view.isPicture = true
        view.backdrop.loadsAtOnce = true
        view.backdrop.show(note.picture.map { images.appendingPathComponent($0) }, filling: note.frame.size)
        view.header.isLocked = note.isLocked
        view.header.app = note.app
        view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        view.apply(NoteLook(
            paper: note.paper, isDark: dark, isTranslucent: note.isTranslucent && note.picture == nil, pattern: note.pattern,
            design: TextDesign(rawValue: design) ?? .system, fontSize: note.fontSize), layer: note.layer)
        view.textView.load(body)
        view.isCollapsed = note.isCollapsed
        view.updateSummary()
        // Controls show while the note is used, and then its paper is solid (F-49).
        view.isFocused = showsControls
        view.frame.size = NSSize(width: note.frame.width, height: note.isCollapsed ? Metrics.headerHeight : note.frame.height)
        view.scrollView.isHidden = note.isCollapsed
        prepare(view)
        view.layoutSubtreeIfNeeded()
        view.textView.scroll(.zero)
        return bitmap(of: view)
    }

    static func bitmap(of view: NSView) -> NSBitmapImageRep? {
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * 2), pixelsHigh: Int(view.bounds.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0)?.retagging(with: .sRGB) else { return nil }
        bitmap.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap
    }
}
