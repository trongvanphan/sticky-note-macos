import Foundation

public struct InlineStyle: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let bold = InlineStyle(rawValue: 1)
    public static let italic = InlineStyle(rawValue: 2)
    public static let underline = InlineStyle(rawValue: 4)
    public static let strikethrough = InlineStyle(rawValue: 8)
    public static let highlight = InlineStyle(rawValue: 16)
}

/// The text of a note as the editor holds it, without fonts or colours.
/// Lists are part of `string` ("\t• item", "☐ item", "☑ item"). An image is one U+FFFC character.
public struct RichText: Equatable, Sendable {
    /// A run that is not plain. Ranges are UTF-16, as in `NSTextStorage`.
    public struct Span: Equatable, Sendable {
        public var range: NSRange
        public var style: InlineStyle
        /// Address of a named link. A bare address in the text has no span; the editor detects it.
        public var link: String?
        /// File name in `attachments/`, only on a U+FFFC character.
        public var image: String?

        public init(range: NSRange, style: InlineStyle = [], link: String? = nil, image: String? = nil) {
            self.range = range
            self.style = style
            self.link = link
            self.image = image
        }
    }

    public var string: String
    /// Sorted, not overlapping, never empty; neighbours differ.
    public var spans: [Span]

    public init(_ string: String = "", spans: [Span] = []) {
        self.string = string
        self.spans = spans
    }

    /// Names of the images and files in `attachments/` that this text uses.
    public var attachments: [String] { spans.compactMap { $0.image ?? $0.link.flatMap(Markdown.attachmentName) } }

    /// Nothing a person wrote. A list marker alone is not; an image is a character, so it counts.
    public var isBlank: Bool {
        string.unicodeScalars.allSatisfy {
            CharacterSet.whitespacesAndNewlines.contains($0) || "•☐☑".unicodeScalars.contains($0)
        }
    }

    /// With `other` on lines of its own at the end.
    public func appending(_ other: RichText) -> RichText {
        guard !string.isEmpty else { return other }
        let start = string + (string.hasSuffix("\n") ? "" : "\n")
        let offset = (start as NSString).length
        return RichText(start + other.string, spans: spans + other.spans.map {
            var span = $0
            span.range.location += offset
            return span
        })
    }
}
