import AppKit
import StickyCore

/// Between `RichText` (what is stored) and `NSAttributedString` (what the text view edits).
@MainActor
enum RichTextBridge {
    private static let imageCharacter = "\u{FFFC}"

    /// Reads only our own attributes; everything else in the storage is derived from them.
    static func richText(from text: NSAttributedString) -> RichText {
        // A native copy: comparing and saving a bridged string is many times slower.
        var string = text.string
        string.makeContiguousUTF8()
        // One attribute at a time: the storage then skips over everything derived, which is most of it. This runs on
        // each key press.
        let all = NSRange(location: 0, length: text.length)
        var styles: ArraySlice<(NSRange, InlineStyle)> = [], links: ArraySlice<(NSRange, String)> = []
        var images: ArraySlice<(NSRange, String)> = []
        text.enumerateAttribute(.inlineStyle, in: all) { value, range, _ in
            if let value = value as? Int, value != 0 { styles.append((range, InlineStyle(rawValue: value))) }
        }
        text.enumerateAttribute(.namedLink, in: all) { value, range, _ in
            if let value = value as? String { links.append((range, value)) }
        }
        text.enumerateAttribute(.attachment, in: all) { value, range, _ in
            if let value = value as? ImageAttachment { images.append((range, value.name)) }
        }
        let edges = Set((styles.map(\.0) + links.map(\.0) + images.map(\.0)).flatMap { [$0.location, $0.upperBound] }).sorted()
        var spans: [RichText.Span] = []
        for (start, end) in zip(edges, edges.dropFirst()) {
            while let first = styles.first, first.0.upperBound <= start { styles.removeFirst() }
            while let first = links.first, first.0.upperBound <= start { links.removeFirst() }
            while let first = images.first, first.0.upperBound <= start { images.removeFirst() }
            let style = styles.first.flatMap { $0.0.location <= start ? $0.1 : nil } ?? []
            let link = links.first.flatMap { $0.0.location <= start ? $0.1 : nil }
            let image = images.first.flatMap { $0.0.location <= start ? $0.1 : nil }
            guard !style.isEmpty || link != nil || image != nil else { continue }
            spans.append(RichText.Span(range: NSRange(location: start, length: end - start), style: style, link: link, image: image))
        }
        return RichText(string, spans: spans)
    }

    /// With our own attributes only. `NoteStyler` adds the look.
    static func attributed(_ text: RichText, imageURL: (String) -> URL) -> NSMutableAttributedString {
        let result = NSMutableAttributedString(string: text.string)
        let all = NSRange(location: 0, length: result.length)
        for span in text.spans {
            guard let range = span.range.intersection(all), range.length > 0 else { continue }
            var attributes: [NSAttributedString.Key: Any] = [:]
            if !span.style.isEmpty { attributes[.inlineStyle] = span.style.rawValue }
            attributes[.namedLink] = span.link
            if let name = span.image { attributes[.attachment] = ImageAttachment(name: name, url: imageURL(name)) }
            result.addAttributes(attributes, range: range)
        }
        return result
    }

    /// What a copy gives to other apps. No ink: light ink from a dark note would vanish on their white page.
    static func exported(_ text: NSAttributedString) -> NSAttributedString {
        let source = richText(from: text)
        let result = NSMutableAttributedString(string: source.string)
        var look = NoteLook()
        look.fontSize = 13
        result.addAttribute(.font, value: look.baseFont, range: NSRange(location: 0, length: result.length))
        for span in source.spans {
            var attributes: [NSAttributedString.Key: Any] = [.font: look.font(span.style).font]
            if span.style.contains(.underline) { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
            if span.style.contains(.strikethrough) { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            if span.style.contains(.highlight) { attributes[.backgroundColor] = look.highlight }
            // A file or note of ours means nothing to another app.
            if let link = span.link, Markdown.attachmentName(ofLink: link) == nil, Markdown.noteID(ofLink: link) == nil, let link = URL(string: link) { attributes[.link] = link }
            if span.image != nil,
               let url = (text.attribute(.attachment, at: span.range.location, effectiveRange: nil) as? ImageAttachment)?.url,
               let file = try? FileWrapper(url: url) { // A missing file is only left out of the copy.
                attributes[.attachment] = NSTextAttachment(fileWrapper: file)
            }
            result.addAttributes(attributes, range: span.range)
        }
        return result
    }

    /// Text of another app: keeps our styles, links and images, and turns its bullets into ours.
    static func richText(foreign text: NSAttributedString, addImage: (Data) -> String?) -> RichText {
        let text = text.withListMarkers()
        let result = NSMutableAttributedString()
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { found, range, _ in
            var string = (text.string as NSString).substring(with: range)
            var attributes: [NSAttributedString.Key: Any] = [:]
            if let attachment = found[.attachment] as? NSTextAttachment {
                guard let data = attachment.fileWrapper?.regularFileContents ?? attachment.contents,
                      let name = addImage(data) else { return }
                string = imageCharacter
                attributes[.attachment] = ImageAttachment(name: name, url: URL(fileURLWithPath: name))
            } else {
                string = string.replacingOccurrences(of: imageCharacter, with: "")
            }
            let link = (found[.link] as? URL)?.absoluteString ?? found[.link] as? String
            let style = style(of: found, isLink: link != nil)
            if !style.isEmpty { attributes[.inlineStyle] = style.rawValue }
            // An address that is its own text is found again by the styler.
            if let link, URL(string: link).map(LinkPolicy.isSafe) == true, WebAddress.only(in: string) == nil {
                attributes[.namedLink] = link
            }
            result.append(NSAttributedString(string: string, attributes: attributes))
        }
        let levels = listLevels(of: text)
        return cleaned(result, level: { levels[$0] })
    }

    static func richText(plain text: String) -> RichText {
        let text = text.replacingOccurrences(of: imageCharacter, with: "")
        return cleaned(NSMutableAttributedString(string: text), level: { _ in nil })
    }

    private static func style(of found: [NSAttributedString.Key: Any], isLink: Bool) -> InlineStyle {
        var style: InlineStyle = []
        if let font = found[.font] as? NSFont {
            let traits = font.fontDescriptor.symbolicTraits
            if traits.contains(.bold) { style.insert(.bold) }
            if traits.contains(.italic) { style.insert(.italic) }
        }
        if (found[.obliqueness] as? Double ?? 0) > 0 { style.insert(.italic) }
        if !isLink, (found[.underlineStyle] as? Int ?? 0) != 0 { style.insert(.underline) }
        if (found[.strikethroughStyle] as? Int ?? 0) != 0 { style.insert(.strikethrough) }
        if let color = (found[.backgroundColor] as? NSColor)?.usingColorSpace(.sRGB), isMarkerPen(color) { style.insert(.highlight) }
        return style
    }

    /// Web pages and editors give all their text a white, grey or dark background. Only a real colour is a highlight.
    static func isMarkerPen(_ color: NSColor) -> Bool {
        color.alphaComponent > 0.3 && color.saturationComponent > 0.25 && color.brightnessComponent > 0.6
    }

    // MARK: - Lists of other apps

    /// List level by paragraph number, where the other app used a real list.
    private static func listLevels(of text: NSAttributedString) -> [Int: Int] {
        var levels: [Int: Int] = [:]
        var index = 0
        (text.string as NSString).enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: .byParagraphs) { _, range, _, _ in
            if range.length > 0,
               let style = text.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle,
               !style.textLists.isEmpty { levels[index] = style.textLists.count - 1 }
            index += 1
        }
        return levels
    }

    private static let bullet = try! NSRegularExpression(
        pattern: "^([\\t ]*)(?:([•◦▪▫●○■‣⁃·])[\\t \\u00A0]+|([☐☑☒✓✔])[\\t \\u00A0]*|[-*] \\[([ xX])\\] )", options: [])
    private static let number = try! NSRegularExpression(pattern: "^\\t+(\\d+[.)])\\t", options: [])

    /// One kind of line break, and markers of other apps in our form.
    private static func cleaned(_ text: NSMutableAttributedString, level: (Int) -> Int?) -> RichText {
        for (odd, ours) in [("\0", ""), ("\r\n", "\n"), ("\r", "\n"), ("\u{2028}", "\n"), ("\u{2029}", "\n")] {
            text.mutableString.replaceOccurrences(of: odd, with: ours, options: .literal, range: NSRange(location: 0, length: text.length))
        }
        let string = text.string as NSString
        var lines: [NSRange] = []
        string.enumerateSubstrings(in: NSRange(location: 0, length: string.length), options: .byParagraphs) { _, range, _, _ in
            lines.append(range)
        }
        for (index, line) in lines.enumerated().reversed() {
            let words = (text.string as NSString).substring(with: line)
            let all = NSRange(location: 0, length: line.length)
            if let match = bullet.firstMatch(in: words, range: all) {
                func group(_ index: Int) -> String? {
                    match.range(at: index).location == NSNotFound ? nil : (words as NSString).substring(with: match.range(at: index))
                }
                let lead = group(1) ?? ""
                let tabs = level(index) ?? (lead.contains("\t") ? lead.filter { $0 == "\t" }.count : lead.count / 2)
                let box = group(3) ?? group(4)
                let marker = box.map { ["☐", " "].contains($0) ? "☐ " : "☑ " } ?? "• "
                replace(NSRange(location: line.location, length: match.range.length),
                        String(repeating: "\t", count: tabs) + marker, in: text)
            } else if let match = number.firstMatch(in: words, range: all) {
                let digits = (words as NSString).substring(with: match.range(at: 1))
                let tabs = String(repeating: "\t", count: level(index) ?? 0)
                replace(NSRange(location: line.location, length: match.range.length), tabs + digits + " ", in: text)
            }
        }
        return richText(from: text)
    }

    /// The marker takes no style from the text around it.
    private static func replace(_ range: NSRange, _ string: String, in text: NSMutableAttributedString) {
        text.replaceCharacters(in: range, with: NSAttributedString(string: string))
    }
}

/// Which links a click may open. A note can come from anywhere, so none that start a program or open a local file.
enum LinkPolicy {
    static func isSafe(_ url: URL) -> Bool { WebAddress.isWeb(url) || url.scheme?.lowercased() == "mailto" }
}

extension NSAttributedString {
    /// Newer versions of macOS read a list from RTF without its markers in the text and only name the list in the
    /// paragraph style; older ones have "⇥•⇥item". This gives the older form for both.
    func withListMarkers() -> NSAttributedString {
        let result = NSMutableAttributedString(attributedString: self)
        var paragraphs: [NSRange] = []
        (string as NSString).enumerateSubstrings(in: NSRange(location: 0, length: length), options: [.byParagraphs, .substringNotRequired]) {
            _, range, _, _ in paragraphs.append(range)
        }
        for range in paragraphs.reversed() where range.length > 0 {
            guard let style = attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle,
                  let list = style.textLists.last,
                  (string as NSString).range(of: "^\\t[^\\t]{1,8}\\t", options: .regularExpression, range: range).length == 0 else { continue }
            let marker = switch list.markerFormat {
            case .box: "☐"
            case .check: "☑"
            default: list.isOrdered ? "\(itemNumber(in: list, at: range.location))." : "•"
            }
            result.insert(NSAttributedString(string: "\t\(marker)\t", attributes: [.paragraphStyle: style]), at: range.location)
        }
        return result
    }
}
