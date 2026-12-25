import AppKit
import StickyApp
import StickyCore

/// Notes with a picture, locked notes, and both in the Library (F-28, F-29, F-30). The pictures are drawn here: no photo is
/// anyone's.
@MainActor
enum Backgrounds {
    static func draw(in scene: Scene) {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("StickyRender-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        // A folder of its own is never in use, and an empty picture would show any other failure.
        guard let store = try? NoteStore(home: home) else { return }
        let names = [hills(night: false), hills(night: true), chessboard()].compactMap { try? store.addImage($0) }
        guard names.count == 3 else { return }
        let samples: [(Paper, String, Bool)] = [(.peach, names[0], false), (.sky, names[1], true), (.mint, names[2], false)]
        for dark in [false, true] {
            scene.save("pictures-\(dark ? "dark" : "light")", size: CGSize(width: 1180, height: 330), dark: dark) { scene in
                for (index, (paper, name, isLocked)) in samples.enumerated() {
                    var note = Sample.paper(paper).note
                    (note.picture, note.isLocked) = (name, isLocked)
                    draw(note, Sample.paper(paper).body, at: CGPoint(x: 40 + index * 284, y: 36), controls: index == 0, store, scene)
                }
                for (index, controls) in [false, true].enumerated() {
                    var note = Sample.paper(.yellow).note
                    note.isLocked = true
                    note.isCollapsed = index == 0
                    if index == 1 { note.frame.size = CGSize(width: 160, height: 120) }
                    draw(note, Sample.paper(.yellow).body, at: CGPoint(x: 892, y: 36 + index * 60), controls: controls, store, scene)
                }
            }
            scene.save("pictures-library-\(dark ? "dark" : "light")", size: CGSize(width: 960, height: 460), dark: dark) { scene in
                for (index, (paper, name, _)) in samples.enumerated() where store.notes.count < 3 {
                    var note = Sample.paper(paper).note
                    (note.picture, note.isOpen) = (name, index != 1)
                    store.create(note, body: Sample.paper(paper).body)
                }
                Pictures.library(store: store, size: NSSize(width: 880, height: 400), dark: dark)
                    .map { scene.draw($0, at: CGPoint(x: 40, y: 30), isActive: true) }
            }
        }
    }

    private static func draw(_ note: Note, _ body: RichText, at point: CGPoint, controls: Bool, _ store: NoteStore, _ scene: Scene) {
        NotePictures.note(note, body: body, dark: scene.isDark, showsControls: controls, images: store.imageURL("x").deletingLastPathComponent())
            .map { scene.draw($0, at: point) }
    }

    private static func png(_ draw: (CGRect) -> Void) -> Data {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 1200, pixelsHigh: 800, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        draw(CGRect(x: 0, y: 0, width: 1200, height: 800))
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .png, properties: [:])!
    }

    private static func hills(night: Bool) -> Data {
        png { all in
            let sky: [NSColor] = night ? [.init(red: 0.2, green: 0.2, blue: 0.45, alpha: 1), .init(red: 0.03, green: 0.04, blue: 0.15, alpha: 1)]
                : [.init(red: 1, green: 0.72, blue: 0.4, alpha: 1), .init(red: 0.45, green: 0.65, blue: 0.95, alpha: 1)]
            NSGradient(colors: sky)?.draw(in: all, angle: 90)
            (night ? NSColor.white : .init(red: 1, green: 0.95, blue: 0.7, alpha: 1)).setFill()
            NSBezierPath(ovalIn: CGRect(x: 720, y: 500, width: 130, height: 130)).fill()
            for (index, height) in [420.0, 300, 180].enumerated() {
                let shade = 0.5 - 0.17 * Double(index)
                NSColor(red: shade * 0.5, green: shade * (night ? 0.6 : 1), blue: shade * 0.8, alpha: 1).setFill()
                let hill = NSBezierPath()
                hill.move(to: .zero)
                for x in stride(from: 0.0, through: 1200, by: 20) {
                    hill.line(to: CGPoint(x: x, y: height + 70 * sin(x / (130 + 60 * Double(index)) + Double(index) * 2)))
                }
                hill.line(to: CGPoint(x: 1200, y: 0))
                hill.fill()
            }
        }
    }

    /// The hardest case for a reader: black and white side by side.
    private static func chessboard() -> Data {
        png { all in
            NSColor.white.setFill()
            all.fill()
            NSColor.black.setFill()
            for row in 0..<8 {
                for column in 0..<12 where (row + column).isMultiple(of: 2) { CGRect(x: column * 100, y: row * 100, width: 100, height: 100).fill() }
            }
        }
    }
}
