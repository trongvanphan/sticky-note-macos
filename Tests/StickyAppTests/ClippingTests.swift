import AppKit
import StickyCore
import Testing
@testable import StickyApp

/// Letters with two marks above, or marks above and below, have to fit (F-20).
@MainActor @Suite struct ClippingTests {
    private let letters = "Ẫ Ộ ỷ Ẵ Ặ Ự g"

    /// How far the ink of the letters reaches above and below the baseline.
    private func ink(_ font: NSFont) -> (above: CGFloat, below: CGFloat) {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: letters, attributes: [.font: font]))
        let box = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        return (box.maxY, -box.minY)
    }

    @Test(arguments: TextDesign.allCases) func everyLineHasRoomForStackedAccents(design: TextDesign) {
        for size in stride(from: Note.fontSizes.lowerBound, through: Note.fontSizes.upperBound, by: 1) {
            let look = NoteLook(design: design, fontSize: size)
            for style in [[], .bold, .italic, [.bold, .italic]] as [InlineStyle] {
                let ink = ink(look.font(style).font)
                #expect(ink.above <= look.baseline, "size \(size), style \(style.rawValue)")
                #expect(ink.below <= look.lineHeight - look.baseline, "size \(size), style \(style.rawValue)")
            }
        }
    }

    /// Top and bottom of everything dark, in points from the top of the view.
    private func darkRows(_ view: NSView, height: CGFloat) throws -> (top: CGFloat, bottom: CGFloat) {
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * 2), pixelsHigh: Int(height * 2), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = NSSize(width: view.bounds.width, height: height)
        view.cacheDisplay(in: NSRect(x: 0, y: 0, width: view.bounds.width, height: height), to: bitmap)
        let rows = (0..<bitmap.pixelsHigh).filter { y in
            (0..<bitmap.pixelsWide).contains { (bitmap.colorAt(x: $0, y: y)?.alphaComponent ?? 0) > 0.05 }
        }
        return (CGFloat(try #require(rows.first)) / 2, CGFloat(try #require(rows.last) + 1) / 2)
    }

    @Test(arguments: TextDesign.allCases, [11.0, 28]) func theFirstAndTheLastLineAreDrawnWhole(design: TextDesign, size: Double) throws {
        let desk = try TestDesk()
        desk.preferences.textDesign = design
        let window = try desk.note(letters + "\n" + letters, at: CGRect(x: 0, y: 0, width: 400, height: 240))
        window.appearance = NSAppearance(named: .aqua)
        desk.store.update(window.id) { $0.fontSize = size }
        window.noteView.layoutSubtreeIfNeeded()
        let text = window.textView
        text.sizeToFit()
        let look = text.look, ink = ink(look.baseFont)
        let rows = try darkRows(text, height: text.bounds.height)
        // The text begins 2 points below the header.
        #expect(abs(rows.top - (2 + look.baseline - ink.above)) <= 1)
        #expect(abs(rows.bottom - (2 + look.lineHeight + look.baseline + ink.below)) <= 1)
        #expect(rows.bottom < text.bounds.height)
    }

    @Test func theTitleOfACollapsedNoteIsDrawnWhole() throws {
        let desk = try TestDesk()
        let window = try desk.note(letters, at: CGRect(x: 0, y: 0, width: 400, height: 240))
        window.appearance = NSAppearance(named: .aqua)
        window.toggleCollapsed(nil)
        window.noteView.layoutSubtreeIfNeeded()
        #expect(window.noteView.header.text == letters)
        let ink = ink(.monospacedDigitSystemFont(ofSize: 11, weight: .medium))
        let rows = try darkRows(window.noteView.header, height: 28)
        #expect(abs((rows.bottom - rows.top) - (ink.above + ink.below)) <= 1)
        #expect(rows.top >= 1 && rows.bottom <= 27)
    }
}
