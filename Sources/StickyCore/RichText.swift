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
}
