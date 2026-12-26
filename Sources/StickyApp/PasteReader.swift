import AppKit
import StickyCore
import UniformTypeIdentifiers

/// Turns what other apps put on a pasteboard, or files, into `RichText`.
@MainActor
struct PasteReader {
    /// Stores PNG data and returns its file name; `nil` when that failed.
    var addImage: (Data) -> String?
    /// Copies a PDF or a recording and returns its name there; `nil` when that failed.
    var addFile: (URL) -> String? = { _ in nil }

    static let types: [NSPasteboard.PasteboardType] = [.fileURL, .rtfd, .rtf, .html, .png, .tiff, .string, .URL]

    /// The richest form that has something to give.
    func read(_ pasteboard: NSPasteboard) -> RichText? {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        if let files = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL], !files.isEmpty,
           let text = read(files: files) { return text }
        // RTF has the cells of a table as loose lines; HTML has the table.
        if pasteboard.data(forType: .rtfd) == nil, let html = pasteboard.string(forType: .html), html.range(of: "<table", options: .caseInsensitive) != nil,
           let text = HTMLReader.read(html, addImage: store), !TableEditing.tables(in: text.string).isEmpty { return text }
        if let data = pasteboard.data(forType: .rtfd), let text = NSAttributedString(rtfd: data, documentAttributes: nil),
           let found = visible(RichTextBridge.richText(foreign: text, addImage: store)) { return found }
        if let data = pasteboard.data(forType: .rtf), let text = NSAttributedString(rtf: data, documentAttributes: nil),
           let found = visible(RichTextBridge.richText(foreign: text, addImage: store)) { return found }
        if let html = pasteboard.string(forType: .html), let text = HTMLReader.read(html, addImage: store),
           let found = visible(text) { return found }
        if let image = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff), let name = store(image) {
            return Self.image(name)
        }
        if let string = pasteboard.string(forType: .string) ?? pasteboard.string(forType: .URL), !string.isEmpty {
            return RichTextBridge.richText(plain: string)
        }
        return nil
    }

    /// Whether the characters are all there is: no file, image or table, which are more than the look of a text.
    static func isOnlyText(_ pasteboard: NSPasteboard) -> Bool {
        guard pasteboard.string(forType: .string)?.isEmpty == false,
              pasteboard.availableType(from: [.fileURL, .png, .tiff]) == nil else { return false }
        // Safari and others offer RTFD for every text.
        if let data = pasteboard.data(forType: .rtfd), let text = NSAttributedString(rtfd: data, documentAttributes: nil),
           text.containsAttachments(in: NSRange(location: 0, length: text.length)) { return false }
        guard let html = pasteboard.string(forType: .html),
              ["<table", "data:image/"].contains(where: { html.range(of: $0, options: .caseInsensitive) != nil }),
              // Nothing is stored: this only looks.
              let text = HTMLReader.read(html, addImage: { _ in "image" })?.string else { return true }
        return !text.contains("\u{FFFC}") && TableEditing.tables(in: text).isEmpty
    }

    private func visible(_ text: RichText) -> RichText? {
        text.string.contains { !$0.isWhitespace } ? text : nil
    }

    private func store(_ data: Data) -> String? { ImageFile.png(from: data).flatMap(addImage) }

    static func image(_ name: String) -> RichText {
        RichText("\u{FFFC}", spans: [.init(range: NSRange(location: 0, length: 1), image: name)])
    }

    /// Text and images, one below the other. Files of other kinds are left out; `nil` when nothing is left.
    func read(files: [URL]) -> RichText? {
        let parts = files.compactMap(read(file:))
        guard var result = parts.first else { return nil }
        for part in parts.dropFirst() {
            if !result.string.hasSuffix("\n") { result.string += "\n" }
            let offset = (result.string as NSString).length
            result.string += part.string
            result.spans += part.spans.map { var span = $0; span.range.location += offset; return span }
        }
        return result
    }

    private func read(file: URL) -> RichText? {
        let info = try? file.resourceValues(forKeys: [.contentTypeKey, .fileSizeKey]) // Unknown is handled as unsupported.
        guard let type = info?.contentType else { return nil }
        if type.conforms(to: .image) { return (try? Data(contentsOf: file)).flatMap(store).map(Self.image) }
        if type.conforms(to: .pdf) || file.pathExtension.lowercased() == "m4a" {
            return addFile(file).map { .file($0, title: file.lastPathComponent) }
        }
        if type.conforms(to: .rtfd) || type.conforms(to: .rtf) {
            let kind: NSAttributedString.DocumentType = type.conforms(to: .rtf) ? .rtf : .rtfd
            return (try? NSAttributedString(url: file, options: [.documentType: kind], documentAttributes: nil))
                .map { RichTextBridge.richText(foreign: $0, addImage: store) }
        }
        // shortcut: a note is no place for a huge log file. Revisit if someone misses it.
        guard type.conforms(to: .text), (info?.fileSize ?? 0) < 2_000_000 else { return nil }
        var encoding = String.Encoding.utf8
        guard let text = ((try? String(contentsOf: file, encoding: .utf8)) ?? (try? String(contentsOf: file, usedEncoding: &encoding)))?
            .replacingOccurrences(of: "\0", with: "") else { return nil }
        if ["md", "markdown"].contains(file.pathExtension.lowercased()) {
            var read = Markdown.read(text)
            // Its images are paths beside that file, not in our folder.
            read.spans.removeAll { $0.image != nil || $0.link.flatMap(Markdown.attachmentName) != nil }
            return RichText(read.string.replacingOccurrences(of: "\u{FFFC}", with: " "), spans: read.spans)
        }
        return RichTextBridge.richText(plain: text)
    }
}

/// Reads the HTML that browsers put on the pasteboard. AppKit's own reader starts WebKit, which costs tens of megabytes
/// and may load remote images; this one never touches the network.
@MainActor
struct HTMLReader {
    private let result = NSMutableAttributedString()
    private let addImage: (Data) -> String?

    private struct Context {
        var style: InlineStyle = []
        var link: String?
        var depth = 0
        var number: Int?
        var keepsSpaces = false
    }

    static func read(_ html: String, addImage: @escaping (Data) -> String?) -> RichText? {
        // The parser predates HTML 5 and UTF-8.
        let html = html.replacingOccurrences(of: "<mark", with: "<span style=\"background-color:#ffd94a\"", options: .caseInsensitive)
            .replacingOccurrences(of: "</mark>", with: "</span>", options: .caseInsensitive)
            .replacingOccurrences(of: "\0", with: "")
        let ascii = html.unicodeScalars.reduce(into: "") { $0 += $1.isASCII ? String($1) : "&#\($1.value);" }
        guard let document = try? XMLDocument(
            // Without this, a page that does not name its encoding loses "á", "ó" and every other letter up to U+00FF.
            data: Data(("<meta charset=\"utf-8\">" + ascii).utf8), options: [.documentTidyHTML, .nodeLoadExternalEntitiesNever, .nodePreserveWhitespace]),
            let root = document.rootElement() else { return nil }
        let reader = HTMLReader(addImage: addImage)
        reader.walk(root, Context())
        while reader.endsWith("\n") || reader.endsWith(" ") {
            reader.result.deleteCharacters(in: NSRange(location: reader.result.length - 1, length: 1))
        }
        return RichTextBridge.richText(from: reader.result)
    }

    private init(addImage: @escaping (Data) -> String?) { self.addImage = addImage }

    /// Looks only at the end. `result.string` copies the whole text, and this is asked for every element.
    private func endsWith(_ end: String) -> Bool {
        let start = result.length - end.utf16.count
        return start >= 0 && result.mutableString.substring(from: start) == end
    }

    private var isAtLineStart: Bool { result.length == 0 || endsWith("\n") }

    private func breakLine() {
        if endsWith(" "), !isAtMarker { result.deleteCharacters(in: NSRange(location: result.length - 1, length: 1)) }
        append("\n")
    }
    private var isAtMarker: Bool { ["• ", "☐ ", "☑ "].contains(where: endsWith) }

    private func append(_ string: String, _ context: Context = Context()) {
        var attributes: [NSAttributedString.Key: Any] = [:]
        if !context.style.isEmpty { attributes[.inlineStyle] = context.style.rawValue }
        attributes[.namedLink] = context.link
        result.append(NSAttributedString(string: string, attributes: attributes))
    }

    private func walk(_ node: XMLNode, _ context: Context) {
        guard let element = node as? XMLElement else {
            guard node.kind == .text, var text = node.stringValue else { return }
            if !context.keepsSpaces {
                text = text.replacingOccurrences(of: "[ \\t\\r\\n]+", with: " ", options: .regularExpression)
                if text.hasPrefix(" "), isAtLineStart || endsWith(" ") { text.removeFirst() }
            }
            if !text.isEmpty { append(text.replacingOccurrences(of: "\u{A0}", with: " "), context) }
            return
        }
        let name = element.name?.lowercased() ?? ""
        var inner = context
        apply(css: element.attribute(forName: "style")?.stringValue ?? "", to: &inner.style)
        switch name {
        case "head", "script", "style", "title", "noscript": return
        case "br": breakLine(); return
        case "img":
            guard let source = element.attribute(forName: "src")?.stringValue, source.hasPrefix("data:image/"),
                  let comma = source.firstIndex(of: ","), source[..<comma].hasSuffix(";base64"),
                  let data = Data(base64Encoded: String(source[source.index(after: comma)...]), options: .ignoreUnknownCharacters),
                  let file = addImage(data) else { return }
            result.append(NSAttributedString(string: "\u{FFFC}", attributes: [
                .attachment: ImageAttachment(name: file, url: URL(fileURLWithPath: file)),
            ]))
            return
        case "input":
            guard element.attribute(forName: "type")?.stringValue?.lowercased() == "checkbox" else { return }
            let box = element.attribute(forName: "checked") == nil ? "☐ " : "☑ "
            if endsWith("• ") {
                result.replaceCharacters(in: NSRange(location: result.length - 2, length: 2), with: NSAttributedString(string: box))
            } else if isAtLineStart { append(box) }
            return
        case "b", "strong", "h1", "h2", "h3", "h4", "th":
            // Google Docs wraps everything in <b style="font-weight:normal">.
            if !(element.attribute(forName: "style")?.stringValue ?? "").contains("font-weight") { inner.style.insert(.bold) }
        case "i", "em", "cite": inner.style.insert(.italic)
        case "u", "ins": inner.style.insert(.underline)
        case "s", "strike", "del": inner.style.insert(.strikethrough)
        case "pre": inner.keepsSpaces = true
        case "a":
            if let link = element.attribute(forName: "href")?.stringValue, let url = URL(string: link), LinkPolicy.isSafe(url),
               WebAddress.only(in: element.stringValue ?? "") == nil {
                inner.link = link
                inner.style.remove(.underline)
            }
        case "ul", "ol", "menu":
            inner.depth += 1
            inner.number = name == "ol" ? 1 : nil
        default: break
        }

        if name == "table", let rows = simpleTable(element) { return write(rows, of: element, inner) }
        let isBlock = ["p", "div", "li", "ul", "ol", "menu", "pre", "blockquote", "tr", "table",
                       "h1", "h2", "h3", "h4", "h5", "h6", "dt", "dd"].contains(name)
        // The paragraph inside a list item belongs on the line of its marker.
        if isBlock, !isAtLineStart, !isAtMarker { breakLine() }
        if name == "li" {
            let tabs = String(repeating: "\t", count: max(0, context.depth - 1))
            append(tabs + (context.number.map { "\($0). " } ?? "• "))
        }
        for child in element.children ?? [] {
            walk(child, inner)
            if inner.number != nil, name == "ol", child.name?.lowercased() == "li" { inner.number! += 1 }
        }
        if name == "td" || name == "th" { append(" ") }
        if isBlock, !isAtLineStart { breakLine() }
    }

    private func write(_ rows: [[XMLElement]], of table: XMLElement, _ context: Context) {
        if !isAtLineStart { breakLine() }
        for case let caption as XMLElement in table.children ?? [] where caption.name?.lowercased() == "caption" { walk(caption, context) }
        if !isAtLineStart { breakLine() }
        let columns = rows.map(\.count).max() ?? 0
        for (index, row) in rows.enumerated() {
            append("|")
            for column in 0..<columns {
                let start = result.length
                if column < row.count { for child in row[column].children ?? [] { walk(child, context) } }
                // A pipe or a line break in a cell would end it.
                for (end, instead) in [("|", "¦"), ("\n", " ")] {
                    result.mutableString.replaceOccurrences(
                        of: end, with: instead, range: NSRange(location: start, length: result.length - start))
                }
                while result.length > start, endsWith(" ") { result.deleteCharacters(in: NSRange(location: result.length - 1, length: 1)) }
                while result.length > start, result.mutableString.character(at: start) == 0x20 {
                    result.deleteCharacters(in: NSRange(location: start, length: 1))
                }
                result.insert(NSAttributedString(string: " "), at: start)
                append(" |")
            }
            append("\n")
            if index == 0 { append("|" + String(repeating: " --- |", count: columns) + "\n") }
        }
    }

    /// The cells of a real table. `nil` for one that only lays out a page: a single row or column, or more than words in
    /// its cells.
    private func simpleTable(_ table: XMLElement) -> [[XMLElement]]? {
        func children(_ element: XMLElement, _ names: Set<String>) -> [XMLElement] {
            (element.children ?? []).compactMap { $0 as? XMLElement }.filter { names.contains($0.name?.lowercased() ?? "") }
        }
        let lines = children(table, ["tr"]) + children(table, ["thead", "tbody", "tfoot"]).flatMap { children($0, ["tr"]) }
        let cells = lines.map { children($0, ["td", "th"]) }.filter { !$0.isEmpty }
        guard cells.count > 1, cells.contains(where: { $0.count > 1 }),
              cells.joined().allSatisfy({ ((try? $0.nodes(forXPath: ".//table|.//ul|.//ol|.//img|.//input|.//pre")) ?? []).isEmpty })
        else { return nil }
        return cells
    }

    private func apply(css: String, to style: inout InlineStyle) {
        guard !css.isEmpty else { return }
        for rule in css.lowercased().split(separator: ";") {
            let parts = rule.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else { continue }
            func set(_ member: InlineStyle, _ on: Bool) { if on { style.insert(member) } else { style.remove(member) } }
            switch parts[0] {
            case "font-weight": set(.bold, parts[1].hasPrefix("bold") || (Int(parts[1]) ?? 400) >= 600)
            case "font-style": set(.italic, parts[1] == "italic" || parts[1].hasPrefix("oblique"))
            case "text-decoration", "text-decoration-line":
                if parts[1].contains("underline") { style.insert(.underline) }
                if parts[1].contains("line-through") { style.insert(.strikethrough) }
            case "background-color", "background":
                if let color = color(parts[1]) { set(.highlight, RichTextBridge.isMarkerPen(color)) }
            default: break
            }
        }
    }

    private func color(_ css: String) -> NSColor? {
        if css.hasPrefix("#"), css.count == 7, let hex = UInt32(css.dropFirst(), radix: 16) { return NSColor(RGB(hex)) }
        if css == "yellow" { return NSColor(RGB(0xFFFF00)) }
        guard css.hasPrefix("rgb") else { return nil }
        let numbers = css.split { !"0123456789.".contains($0) }.compactMap { Double($0) }
        guard numbers.count >= 3 else { return nil }
        return NSColor(srgbRed: numbers[0] / 255, green: numbers[1] / 255, blue: numbers[2] / 255,
                       alpha: numbers.count > 3 ? numbers[3] : 1)
    }
}
