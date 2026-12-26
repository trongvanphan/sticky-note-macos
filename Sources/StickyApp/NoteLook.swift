import AppKit
import StickyCore

/// Everything that decides how a note is drawn. The text itself holds none of it.
struct NoteLook: Equatable {
    var paper: Paper = .yellow
    var isDark = false
    var isTranslucent = false
    /// How much paper lies over the picture of the note; `nil` without one (F-28).
    var veil: CGFloat?
    /// Lines to write on. Not drawn on a picture or a printer's paper.
    var pattern: PaperPattern?
    /// On a printer's paper instead of the note's own.
    var isPrinted = false
    var design: TextDesign = .system
    var fontSize: CGFloat = Note.defaultFontSize

    var tone: Paper.Tone { isPrinted ? Paper.printed : paper.tone(dark: isDark) }
    var ink: NSColor { NSColor(tone.ink) }
    /// The veil leaves no room for a paler ink.
    var secondaryInk: NSColor { veil == nil ? NSColor(tone.secondaryInk) : ink }
    /// Faint enough that letters win everywhere.
    var patternInk: NSColor { ink.withAlphaComponent(isDark ? 0.16 : 0.13) }
    var background: NSColor { NSColor(tone.background) }
    var highlight: NSColor { NSColor(tone.highlight) }
    /// Behind selected text. On a picture it is what it would be on plain paper, but opaque: the veil has no room for it.
    var selection: NSColor {
        veil == nil ? ink.withAlphaComponent(0.16) : NSColor(tone.ink.over(tone.background, alpha: 0.16))
    }

    /// Width of one list level, marker included. Grows with large text so that the checkbox has room.
    var listIndent: CGFloat { max(Metrics.listIndent, (Metrics.listIndent * fontSize / Note.defaultFontSize).rounded()) }
    var lineHeight: CGFloat {
        let font = baseFont
        return ((font.ascender - font.descender + font.leading) * Metrics.lineSpacing).rounded(.up)
    }
    /// From the top of a line to its baseline, with the extra line spacing shared above and below.
    var baseline: CGFloat {
        let font = baseFont
        // Up, because accents stand on capitals (Ẫ): below there is more room than any letter needs.
        return ((lineHeight - font.ascender + font.descender) / 2 + font.ascender).rounded(.up)
    }
    var baseFont: NSFont { font([]).font }

    /// The font for a style, and whether italic has to be drawn slanted because the design has no italic.
    func font(_ style: InlineStyle) -> (font: NSFont, needsSlant: Bool) {
        let system = NSFont.systemFont(ofSize: fontSize, weight: style.contains(.bold) ? .bold : .regular)
        let systemDesign: NSFontDescriptor.SystemDesign = switch design {
        case .system: .default
        case .rounded: .rounded
        case .serif: .serif
        case .monospaced: .monospaced
        }
        let descriptor = system.fontDescriptor.withDesign(systemDesign) ?? system.fontDescriptor
        let upright = NSFont(descriptor: descriptor, size: fontSize) ?? system
        guard style.contains(.italic) else { return (upright, false) }
        let traits = descriptor.symbolicTraits.union(.italic)
        if let italic = NSFont(descriptor: descriptor.withSymbolicTraits(traits), size: fontSize),
           italic.fontDescriptor.symbolicTraits.contains(.italic), italic.fontName != upright.fontName {
            return (italic, false)
        }
        return (upright, true)
    }
}
