import AppKit
import StickyCore

/// Draws list markers and highlights itself, and gives every line the same height and baseline.
final class NoteLayoutManager: NSLayoutManager, NSLayoutManagerDelegate {
    var look = NoteLook() {
        didSet { metrics = (look.lineHeight, look.baseline, markerWidth) }
    }
    private lazy var metrics: (lineHeight: CGFloat, baseline: CGFloat, marker: CGFloat) =
        (look.lineHeight, look.baseline, markerWidth)
    /// With the space after it, a marker is exactly one level wide.
    private var markerWidth: CGFloat {
        look.listIndent - (" " as NSString).size(withAttributes: [.font: look.baseFont]).width
    }

    override init() {
        super.init()
        delegate = self
        allowsNonContiguousLayout = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    // MARK: - Markers take room but draw no glyph

    func layoutManager(
        _ layoutManager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
        properties: UnsafePointer<NSLayoutManager.GlyphProperty>, characterIndexes: UnsafePointer<Int>,
        font: NSFont, forGlyphRange range: NSRange
    ) -> Int {
        guard range.length > 0, let storage = textStorage else { return 0 }
        var changed: [NSLayoutManager.GlyphProperty]?
        for index in 0..<range.length where marker(at: characterIndexes[index], in: storage) != nil {
            changed = changed ?? Array(UnsafeBufferPointer(start: properties, count: range.length))
            changed?[index] = .controlCharacter
        }
        guard let changed else { return 0 }
        setGlyphs(glyphs, properties: changed, characterIndexes: characterIndexes, font: font, forGlyphRange: range)
        return range.length
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager, shouldUse action: NSLayoutManager.ControlCharacterAction,
        forControlCharacterAt index: Int
    ) -> NSLayoutManager.ControlCharacterAction {
        guard let storage = textStorage, marker(at: index, in: storage) != nil else { return action }
        return .whitespace
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager, boundingBoxForControlGlyphAt glyph: Int, for container: NSTextContainer,
        proposedLineFragment: NSRect, glyphPosition: NSPoint, characterIndex: Int
    ) -> NSRect {
        NSRect(x: glyphPosition.x, y: glyphPosition.y, width: metrics.marker, height: metrics.lineHeight)
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
        in container: NSTextContainer, forGlyphRange range: NSRange
    ) -> Bool {
        // Lines with an image say so by having no maximum height. The others are equal, also where a character comes
        // from a taller font, which the typesetter does not manage alone.
        let character = characterIndexForGlyph(at: range.location)
        guard let storage = textStorage, character < storage.length,
              let style = storage.attribute(.paragraphStyle, at: character, effectiveRange: nil) as? NSParagraphStyle,
              style.maximumLineHeight == metrics.lineHeight else { return false }
        rect.pointee.size.height = metrics.lineHeight
        lineFragmentUsedRect.pointee.size.height = metrics.lineHeight
        baselineOffset.pointee = metrics.baseline
        return true
    }

    func marker(at character: Int, in storage: NSTextStorage) -> ListMarker? {
        guard character < storage.length else { return nil }
        return (storage.attribute(.listMarker, at: character, effectiveRange: nil) as? Int).flatMap(ListMarker.init)
    }

    // MARK: - Drawing

    override func drawGlyphs(forGlyphRange glyphs: NSRange, at origin: NSPoint) {
        super.drawGlyphs(forGlyphRange: glyphs, at: origin)
        guard let storage = textStorage else { return }
        let characters = characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        storage.enumerateAttribute(.listMarker, in: characters) { value, range, _ in
            guard let marker = (value as? Int).flatMap(ListMarker.init) else { return }
            let rect = markerRect(at: range.location)
            draw(marker, in: rect.offsetBy(dx: origin.x, dy: origin.y))
        }
    }

    /// The column of the marker on its line, in container coordinates.
    func markerRect(at character: Int) -> NSRect {
        let glyph = glyphIndexForCharacter(at: character)
        let line = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let place = location(forGlyphAt: glyph)
        return NSRect(x: line.minX + place.x, y: line.minY, width: look.listIndent, height: line.height)
    }

    private func draw(_ marker: ListMarker, in column: NSRect) {
        let font = look.baseFont
        // Centred on the lowercase letters' upper half, where the eye puts the middle of a line.
        let middle = column.minY + metrics.baseline - font.capHeight / 2
        switch marker {
        case .bullet, .ring:
            let side = max(4.5, (look.fontSize * 0.34 * 2).rounded() / 2)
            let circle = NSRect(x: column.minX + (checkboxSide - side) / 2, y: middle - side / 2, width: side, height: side)
            if marker == .bullet {
                look.secondaryInk.setFill()
                NSBezierPath(ovalIn: circle).fill()
            } else {
                look.secondaryInk.setStroke()
                let path = NSBezierPath(ovalIn: circle.insetBy(dx: 0.6, dy: 0.6))
                path.lineWidth = 1.2
                path.stroke()
            }
        case .todo, .done:
            let side = checkboxSide
            let box = NSRect(x: column.minX, y: middle - side / 2, width: side, height: side)
            if marker == .todo {
                look.secondaryInk.setStroke()
                let path = NSBezierPath(roundedRect: box.insetBy(dx: 0.6, dy: 0.6), xRadius: side * 0.27, yRadius: side * 0.27)
                path.lineWidth = 1.2
                path.stroke()
            } else {
                look.ink.setFill()
                NSBezierPath(roundedRect: box, xRadius: side * 0.3, yRadius: side * 0.3).fill()
                let tick = NSBezierPath()
                tick.move(to: NSPoint(x: box.minX + side * 0.27, y: box.minY + side * 0.52))
                tick.line(to: NSPoint(x: box.minX + side * 0.44, y: box.minY + side * 0.69))
                tick.line(to: NSPoint(x: box.minX + side * 0.74, y: box.minY + side * 0.33))
                tick.lineWidth = side * 0.125
                tick.lineCapStyle = .round
                tick.lineJoinStyle = .round
                look.background.setStroke()
                tick.stroke()
            }
        }
    }
    private var checkboxSide: CGFloat { (look.fontSize * 0.96).rounded() }

    /// Highlights are drawn like a marker pen: a little lower than the line, with soft corners.
    override func fillBackgroundRectArray(
        _ rects: UnsafePointer<NSRect>, count: Int, forCharacterRange range: NSRange, color: NSColor
    ) {
        guard color == look.highlight else {
            return super.fillBackgroundRectArray(rects, count: count, forCharacterRange: range, color: color)
        }
        color.setFill()
        for index in 0..<count {
            let rect = rects[index].insetBy(dx: -1.5, dy: 1)
            NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
        }
    }
}
