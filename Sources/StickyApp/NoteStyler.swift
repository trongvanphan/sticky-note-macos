import AppKit
import StickyCore

extension NSAttributedString.Key {
    /// `InlineStyle.rawValue`. Ours, because a font cannot tell: some designs have no italic.
    static let inlineStyle = NSAttributedString.Key("StickyInlineStyle")
    /// Address of a named link. Addresses found in the text only get `.link`.
    static let namedLink = NSAttributedString.Key("StickyNamedLink")
    /// `ListMarker` on the character that the layout manager replaces with a drawing. Derived.
    static let listMarker = NSAttributedString.Key("StickyListMarker")
}

/// What to draw in place of a list marker.
enum ListMarker: Int { case bullet, ring, todo, done }

/// Derives fonts, colours, indents and links from the text and our own attributes. Never changes a character, and
/// writes to the storage directly, so undo knows nothing of it.
@MainActor
struct NoteStyler {
    var look: NoteLook {
        didSet { if look != oldValue { cache = Cache() } }
    }
    private var cache = Cache()

    private var textWidth = CGFloat.greatestFiniteMagnitude

    init(look: NoteLook) { self.look = look }

    /// Whether this changes how styled text has to look: only with items so deep that their indent is limited.
    @discardableResult
    mutating func setTextWidth(_ width: CGFloat) -> Bool {
        guard width != textWidth else { return false }
        let before = limit
        textWidth = width
        guard cache.paragraphs.keys.contains(where: { min(indent($0), before) != min(indent($0), limit) }) else { return false }
        cache = Cache()
        return true
    }

    /// Wrapped lines keep at least half of the width, or a deep item in a narrow note has one letter per line.
    /// A view that is not laid out yet has no width; no note is narrower than the smallest one.
    private var limit: CGFloat { (max(textWidth, Metrics.minimumSize.width - 2 * Metrics.textInset.width) / 2).rounded(.down) }
    private func indent(_ kind: ParagraphKind) -> CGFloat { look.listIndent * CGFloat(kind.level + (kind.isItem ? 1 : 0)) }

    private struct Cache {
        var attributes: [InlineStyle: [NSAttributedString.Key: Any]] = [:]
        var paragraphs: [ParagraphKind: NSParagraphStyle] = [:]
    }
    private struct ParagraphKind: Hashable { var level: Int; var isItem, hasImage: Bool }

    /// Attributes for text of a style on a plain line. Used for typing too.
    mutating func attributes(_ style: InlineStyle) -> [NSAttributedString.Key: Any] {
        if let known = cache.attributes[style] { return known }
        let (font, needsSlant) = look.font(style)
        var result: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: look.ink,
            .paragraphStyle: paragraph(ParagraphKind(level: 0, isItem: false, hasImage: false)),
        ]
        if !style.isEmpty { result[.inlineStyle] = style.rawValue }
        if needsSlant { result[.obliqueness] = 0.2 }
        if style.contains(.underline) { result[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if style.contains(.strikethrough) { result[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if style.contains(.highlight) { result[.backgroundColor] = look.highlight }
        cache.attributes[style] = result
        return result
    }

    /// Styles the paragraphs that `range` touches.
    mutating func style(_ storage: NSTextStorage, in range: NSRange) {
        guard storage.length > 0 else { return }
        let text = storage.string as NSString
        let start = min(range.location, text.length)
        let paragraphs = text.paragraphRange(for: NSRange(location: start, length: min(range.length, text.length - start)))
        // A native copy of just these paragraphs: the cost does not depend on the length of the note.
        var part = text.substring(with: paragraphs)
        part.makeContiguousUTF8()
        storage.beginEditing()
        for line in ListEditing.lines(in: part, covering: NSRange(location: 0, length: paragraphs.length)) {
            style(storage, line, offset: paragraphs.location)
        }
        storage.endEditing()
    }

    private mutating func style(_ storage: NSTextStorage, _ line: Line, offset: Int) {
        let text = storage.string as NSString
        let content = NSRange(location: line.range.location + offset, length: line.range.length)
        // With the line break: it carries the paragraph style of an otherwise empty line.
        let whole = text.paragraphRange(for: NSRange(location: content.location, length: 0))
        guard whole.length > 0 else { return }
        let textStart = content.location + line.prefixLength
        let isItem = line.kind != .plain

        var runs: [(NSRange, InlineStyle, String?, NSTextAttachment?)] = []
        storage.enumerateAttributes(in: whole, options: .longestEffectiveRangeNotRequired) { found, range, _ in
            runs.append((range, InlineStyle(rawValue: found[.inlineStyle] as? Int ?? 0),
                         found[.namedLink] as? String, found[.attachment] as? NSTextAttachment))
        }
        let hasImage = runs.contains { $0.3 != nil }
        let paragraph = paragraph(ParagraphKind(level: line.level, isItem: isItem, hasImage: hasImage))

        func set(_ range: NSRange, _ style: InlineStyle, _ link: String? = nil, _ attachment: NSTextAttachment? = nil, isWords: Bool = false) {
            guard range.length > 0 else { return }
            var result = attributes(style)
            result[.paragraphStyle] = paragraph
            result[.attachment] = attachment
            if line.kind == .done, isWords {
                result[.foregroundColor] = look.secondaryInk
                result[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            }
            if let link {
                result[.namedLink] = link
                result.merge(linkAttributes(link)) { $1 }
            }
            storage.setAttributes(result, range: range)
        }
        for (range, style, link, attachment) in runs {
            // Markers and line breaks have no style of their own: a file could not say it.
            let prefix = NSRange(location: range.location, length: max(0, min(range.upperBound, textStart) - range.location))
            let rest = NSRange(location: prefix.upperBound, length: range.upperBound - prefix.upperBound)
            let words = NSRange(location: rest.location, length: max(0, min(rest.upperBound, content.upperBound) - rest.location))
            let end = NSRange(location: words.upperBound, length: rest.upperBound - words.upperBound)
            set(prefix, [])
            set(words, style, link, attachment, isWords: true)
            set(end, style)
        }
        if isItem, line.prefixLength >= 2 {
            let marker: ListMarker = switch line.kind {
            case .todo: .todo
            case .done: .done
            default: line.level.isMultiple(of: 2) ? .bullet : .ring
            }
            storage.addAttribute(.listMarker, value: marker.rawValue, range: NSRange(location: textStart - 2, length: 1))
        }
        for (range, address) in WebAddress.find(in: text.substring(with: content)) {
            let place = NSRange(location: range.location + content.location, length: range.length)
            if storage.attribute(.namedLink, at: place.location, effectiveRange: nil) == nil {
                storage.addAttributes(linkAttributes(address), range: place)
            }
        }
    }

    private func linkAttributes(_ address: String) -> [NSAttributedString.Key: Any] {
        [.link: address, .underlineStyle: NSUnderlineStyle.single.rawValue, .underlineColor: look.secondaryInk]
    }

    private mutating func paragraph(_ kind: ParagraphKind) -> NSParagraphStyle {
        if let known = cache.paragraphs[kind] { return known }
        let style = NSMutableParagraphStyle()
        style.tabStops = []
        style.defaultTabInterval = look.listIndent
        style.headIndent = min(indent(kind), limit)
        style.minimumLineHeight = look.lineHeight
        // One height for every line, also with emoji or marks from another font. Images need theirs.
        if !kind.hasImage { style.maximumLineHeight = look.lineHeight }
        cache.paragraphs[kind] = style
        return style
    }
}

/// Web addresses written as text.
enum WebAddress {
    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// Only what is clearly meant as an address: "readme.md" is a file, not a site in Moldova.
    static func find(in line: String) -> [(NSRange, String)] {
        guard line.utf8.contains(UInt8(ascii: ".")) || line.contains("://"),
              line.contains("://") || line.contains("/") || line.range(of: "www.", options: .caseInsensitive) != nil
        else { return [] }
        let text = line as NSString
        return (detector?.matches(in: line, range: NSRange(location: 0, length: text.length)) ?? []).compactMap { match in
            guard let url = match.url, isWeb(url) else { return nil }
            let written = text.substring(with: match.range).lowercased()
            guard written.contains("/") || written.hasPrefix("www.") else { return nil }
            return (match.range, url.absoluteString)
        }
    }

    static func isWeb(_ url: URL) -> Bool { ["http", "https"].contains(url.scheme?.lowercased()) && url.host != nil }

    /// The address, when the text is one web address and nothing else.
    static func only(in text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = find(in: text)
        guard found.count == 1, found[0].0 == NSRange(location: 0, length: (text as NSString).length) else { return nil }
        return found[0].1
    }
}
