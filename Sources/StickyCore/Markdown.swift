import Foundation

/// Reads and writes the Markdown dialect of context/04-data/note-format.md.
///
/// Works on UTF-16 units, not on `Character`: `*` followed by a combining mark is one `Character`, and offsets of spans
/// are UTF-16 anyway. Styles, links and escapes end with the line, so each line is handled alone.
public enum Markdown {
    /// Styles are trimmed to visible characters and taken off list markers, and every line break becomes `\n`.
    public static func write(_ text: RichText) -> String {
        Writer(text).write()
    }

    /// Markup that cannot be used (no partner, unknown address) stays in the text as it is written.
    public static func read(_ markdown: String) -> RichText {
        var reader = Reader()
        let units = withUnixLineBreaks(Array(markdown.utf16)).units
        forEachLine(of: units) { line in
            if line.lowerBound > 0 { reader.output.append([Unit.newline]) }
            reader.read(line, of: units)
        }
        return RichText(String(decoding: reader.output.units, as: UTF16.self), spans: reader.output.spans)
    }

    // MARK: Shared

    fileprivate static let attachments = "../attachments/"

    /// In the order in which markers are opened when several styles cover the same text.
    fileprivate static let markers: [(style: InlineStyle, open: String, close: String)] = [
        (.bold, "**", "**"), (.italic, "*", "*"), (.strikethrough, "~~", "~~"), (.highlight, "==", "=="),
        (.underline, "<u>", "</u>"),
    ]

    /// The units with `\n` as the only line break, and for each the index it had before.
    fileprivate static func withUnixLineBreaks(_ units: [UInt16]) -> (units: [UInt16], origins: [Int]?) {
        guard units.contains(Unit.carriageReturn) else { return (units, nil) }
        var result: [UInt16] = []
        var origins: [Int] = []
        for (i, unit) in units.enumerated() {
            if unit == Unit.carriageReturn, i + 1 < units.count, units[i + 1] == Unit.newline { continue }
            result.append(unit == Unit.carriageReturn ? Unit.newline : unit)
            origins.append(i)
        }
        return (result, origins)
    }

    fileprivate static func forEachLine(of units: [UInt16], _ body: (Range<Int>) -> Void) {
        var start = 0
        while true {
            let end = units[start...].firstIndex(of: Unit.newline) ?? units.count
            body(start..<end)
            if end == units.count { return }
            start = end + 1
        }
    }

    /// Kinds of files that a note can hold besides images. They are links in the text (ADR 0009).
    public static let fileTypes: Set<String> = ["pdf", "m4a"]

    /// The address of another note (ADR 0011): its file, which lies beside the one with the link.
    public static func link(toNote id: UUID) -> String { id.uuidString + ".md" }

    /// The note that such a link means.
    public static func noteID(ofLink address: String) -> UUID? {
        guard address.hasSuffix(".md") else { return nil }
        let name = String(address.dropLast(3))
        return UUID(uuidString: name).flatMap { $0.uuidString == name.uppercased() ? $0 : nil }
    }

    /// The address of a file in the attachments folder, for `RichText.Span.link`.
    public static func link(toAttachment name: String) -> String { attachments + name }

    /// The file that such a link means. Only names that we gave: a note can come from anywhere.
    public static func attachmentName(ofLink address: String) -> String? {
        guard address.hasPrefix(attachments) else { return nil }
        let name = String(address.dropFirst(attachments.count))
        return isFileName(name) ? name : nil
    }

    static func isFileName(_ name: String) -> Bool {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 2 && fileTypes.contains(parts[1].lowercased()) && UUID(uuidString: String(parts[0])) != nil
    }

    /// A name that stays inside the attachments folder.
    static func isAttachmentName(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." && !name.utf16.contains { $0 == Unit.slash || Unit.isControl($0) }
    }
}

enum Unit {
    static let tab: UInt16 = 0x09, newline: UInt16 = 0x0A, carriageReturn: UInt16 = 0x0D, space: UInt16 = 0x20
    static let exclamation: UInt16 = 0x21, openParen: UInt16 = 0x28, closeParen: UInt16 = 0x29, star: UInt16 = 0x2A
    static let plus: UInt16 = 0x2B, minus: UInt16 = 0x2D, slash: UInt16 = 0x2F, less: UInt16 = 0x3C, equals: UInt16 = 0x3D
    static let greater: UInt16 = 0x3E, openBracket: UInt16 = 0x5B, backslash: UInt16 = 0x5C, closeBracket: UInt16 = 0x5D
    static let u: UInt16 = 0x75, tilde: UInt16 = 0x7E
    static let bullet: UInt16 = 0x2022, todo: UInt16 = 0x2610, done: UInt16 = 0x2611, attachment: UInt16 = 0xFFFC

    static func isWhitespace(_ unit: UInt16) -> Bool {
        unit <= 0x20 ? unit == 0x20 || (0x09...0x0D).contains(unit)
            : unit >= 0x85 && Unicode.Scalar(unit)?.properties.isWhitespace == true
    }
    static func isControl(_ unit: UInt16) -> Bool { unit < 0x20 || unit == 0x7F }
    static func isPunctuation(_ unit: UInt16) -> Bool {
        switch unit {
        case 0x21...0x2F, 0x3A...0x40, 0x5B...0x60, 0x7B...0x7E: true
        default: false
        }
    }
}

// MARK: - Writing

private struct Writer {
    private struct Attributes {
        var style: InlineStyle = []
        /// Indices into `links` and `images`; -1 for none.
        var link = -1
        var image = -1
    }

    /// A stretch of one style, or of one link, inside a line.
    private struct Run {
        var marker: Int
        var range: Range<Int>
    }

    private let units: [UInt16]
    private var attributes: [Attributes]
    private var links: [String] = []
    private var images: [String] = []
    private var out: [UInt16] = []

    init(_ text: RichText) {
        let source = Array(text.string.utf16)
        var values = Array(repeating: Attributes(), count: source.count)
        var linkIndex: [[UInt16]: Int] = [:]
        for span in text.spans where span.range.location >= 0 && span.range.location < source.count && span.range.length > 0 {
            var link = -1
            if let address = span.link, !address.isEmpty {
                link = linkIndex[Array(address.utf16), default: links.count]
                if link == links.count {
                    linkIndex[Array(address.utf16)] = link
                    links.append(address)
                }
            }
            var image = -1
            if let name = span.image, Markdown.isAttachmentName(name) {
                image = images.count
                images.append(name)
            }
            let end = span.range.location + min(span.range.length, source.count - span.range.location)
            for i in span.range.location..<end {
                values[i] = Attributes(style: span.style, link: link, image: source[i] == Unit.attachment ? image : -1)
            }
        }
        // A marker between the halves of a surrogate pair would destroy the character.
        for i in source.indices.dropFirst() where UTF16.isTrailSurrogate(source[i]) && UTF16.isLeadSurrogate(source[i - 1]) {
            values[i] = values[i - 1]
        }
        let (units, origins) = Markdown.withUnixLineBreaks(source)
        self.units = units
        attributes = origins.map { $0.map { values[$0] } } ?? values
    }

    func write() -> String {
        var writer = self
        writer.out.reserveCapacity(units.count + units.count / 8)
        Markdown.forEachLine(of: units) { line in
            if line.lowerBound > 0 { writer.out.append(Unit.newline) }
            writer.writeLine(line)
        }
        return String(decoding: writer.out, as: UTF16.self)
    }

    private mutating func emit(_ string: String) { out.append(contentsOf: string.utf16) }

    private mutating func writeLine(_ range: Range<Int>) {
        let line = ListEditing.parseLine(from: range.lowerBound, to: range.upperBound) { units[$0] }
        var content = range
        if line.kind != .plain {
            content = (range.lowerBound + line.prefixLength)..<range.upperBound
            for _ in 0..<line.level { emit("  ") }
            emit(line.kind == .bullet ? "- " : line.kind == .todo ? "- [ ] " : "- [x] ")
        }
        writeContent(content)
    }

    private mutating func writeContent(_ content: Range<Int>) {
        var opening: [Int: [Run]] = [:]
        var closing: [Int: [Run]] = [:]
        for run in styleRuns(in: content) {
            opening[run.range.lowerBound, default: []].append(run)
            closing[run.range.upperBound, default: []].append(run)
        }
        // Markers nest where the styles allow it, because other editors need that.
        for key in opening.keys {
            opening[key]!.sort { ($1.range.upperBound, $0.marker) < ($0.range.upperBound, $1.marker) }
        }
        for key in closing.keys {
            closing[key]!.sort { ($1.range.lowerBound, $1.marker) < ($0.range.lowerBound, $0.marker) }
        }
        let firstVisible = content.first { units[$0] != Unit.space && units[$0] != Unit.tab }
        var link: Range<Int>?

        for i in content.lowerBound...content.upperBound {
            let closers = closing[i] ?? []
            let openers = opening[i] ?? []
            if let current = link, current.upperBound == i {
                for run in closers where run.range.lowerBound > current.lowerBound { emit(Markdown.markers[run.marker].close) }
                emit("](")
                writeAddress(links[attributes[current.lowerBound].link])
                emit(")")
                for run in closers where run.range.lowerBound <= current.lowerBound { emit(Markdown.markers[run.marker].close) }
                link = nil
            } else {
                for run in closers { emit(Markdown.markers[run.marker].close) }
            }
            let isEnd = i == content.upperBound
            if link == nil, !isEnd, attributes[i].link >= 0 {
                let end = content[i...].first { attributes[$0].link != attributes[i].link } ?? content.upperBound
                for run in openers where run.range.upperBound >= end { emit(Markdown.markers[run.marker].open) }
                emit("[")
                for run in openers where run.range.upperBound < end { emit(Markdown.markers[run.marker].open) }
                link = i..<end
            } else {
                for run in openers { emit(Markdown.markers[run.marker].open) }
            }
            if isEnd { return }

            let unit = units[i]
            if attributes[i].image >= 0 {
                emit("![](")
                writeAddress(Markdown.attachments + images[attributes[i].image])
                emit(")")
                continue
            }
            let next = i + 1 < content.upperBound ? units[i + 1] : nil
            let needsEscape = switch unit {
            case Unit.backslash, Unit.star, Unit.openBracket, Unit.closeBracket:
                true
            case Unit.equals, Unit.tilde:
                // Also when a marker of the same character touches it: `=` and `==` would read as `===`.
                next == unit || [closers, openers, opening[i + 1] ?? [], closing[i + 1] ?? []].joined().contains {
                    Markdown.markers[$0.marker].open.utf16.first == unit
                }
            case Unit.less:
                units[i..<content.upperBound].starts(with: "<u>".utf16) || units[i..<content.upperBound].starts(with: "</u>".utf16)
            case Unit.exclamation:
                next == Unit.openBracket || (next != nil && attributes[i + 1].link >= 0 && attributes[i + 1].link != attributes[i].link)
            case Unit.minus, Unit.plus:
                i == firstVisible && (next == Unit.space || next == Unit.tab)
            default:
                false
            }
            if needsEscape { out.append(Unit.backslash) }
            out.append(unit)
        }
    }

    /// Stretches of each style, without the invisible characters at their ends.
    private func styleRuns(in content: Range<Int>) -> [Run] {
        guard content.contains(where: { !attributes[$0].style.isEmpty }) else { return [] }
        var runs: [Run] = []
        for (marker, entry) in Markdown.markers.enumerated() {
            var i = content.lowerBound
            while i < content.upperBound {
                guard attributes[i].style.contains(entry.style) else { i += 1; continue }
                let end = content[i...].first { !attributes[$0].style.contains(entry.style) } ?? content.upperBound
                if let first = (i..<end).first(where: { !Unit.isWhitespace(units[$0]) }),
                   let last = (i..<end).last(where: { !Unit.isWhitespace(units[$0]) }) {
                    runs.append(Run(marker: marker, range: first..<(last + 1)))
                }
                i = end
            }
        }
        return runs
    }

    /// As in CommonMark: bare when that is unambiguous, else `<address>`. A line break fits in neither, so it is encoded.
    private mutating func writeAddress(_ address: String) {
        let units = address.utf16.flatMap { unit -> [UInt16] in
            switch unit {
            case Unit.newline: Array("%0A".utf16)
            case Unit.carriageReturn: Array("%0D".utf16)
            default: [unit]
            }
        }
        var depth = 0
        var isBare = true
        for unit in units {
            if unit == Unit.openParen { depth += 1 }
            if unit == Unit.closeParen { depth -= 1 }
            if depth < 0 || Unit.isWhitespace(unit) || Unit.isControl(unit)
                || unit == Unit.less || unit == Unit.greater || unit == Unit.backslash {
                isBare = false
                break
            }
        }
        if isBare, depth == 0 {
            out.append(contentsOf: units)
            return
        }
        out.append(Unit.less)
        for unit in units {
            if unit == Unit.less || unit == Unit.greater || unit == Unit.backslash { out.append(Unit.backslash) }
            out.append(unit)
        }
        out.append(Unit.greater)
    }
}

// MARK: - Reading

private struct Reader {
    struct Output {
        var units: [UInt16] = []
        var spans: [RichText.Span] = []

        mutating func append(_ new: some Collection<UInt16>, style: InlineStyle = [], link: String? = nil, image: String? = nil) {
            let start = units.count
            units.append(contentsOf: new)
            let length = units.count - start
            guard length > 0, !style.isEmpty || link != nil || image != nil else { return }
            if let last = spans.last, NSMaxRange(last.range) == start,
               last.style == style, last.link == link, last.image == image {
                spans[spans.count - 1].range.length += length
            } else {
                spans.append(.init(range: NSRange(location: start, length: length), style: style, link: link, image: image))
            }
        }
    }

    private enum Kind {
        /// Shown as written. Every other kind becomes this when it turns out to have no partner.
        case text
        case marker(Int, canOpen: Bool, canClose: Bool)
        case styleOn(InlineStyle), styleOff(InlineStyle)
        case linkStart(String), linkEnd
        case image(String)
    }

    private struct Token {
        var kind: Kind
        var source: Range<Int>
    }

    var output = Output()

    mutating func read(_ line: Range<Int>, of units: [UInt16]) {
        let start = readListMarker(line, of: units)
        var tokens = tokenize(start..<line.upperBound, of: units)
        pairMarkers(&tokens)

        var style: InlineStyle = []
        var link: String?
        for token in tokens {
            switch token.kind {
            case .text, .marker: output.append(units[token.source], style: style, link: link)
            case .styleOn(let new): style.insert(new)
            case .styleOff(let old): style.remove(old)
            case .linkStart(let address): link = address
            case .linkEnd: link = nil
            case .image(let name): output.append([Unit.attachment], style: style, link: link, image: name)
            }
        }
    }

    /// Writes the editor's marker if the line is a list item. Returns where the content starts.
    private mutating func readListMarker(_ line: Range<Int>, of units: [UInt16]) -> Int {
        var i = line.lowerBound
        var tabs = 0
        var spaces = 0
        while i < line.upperBound, units[i] == Unit.space || units[i] == Unit.tab {
            if units[i] == Unit.tab { tabs += 1 } else { spaces += 1 }
            i += 1
        }
        func isBlank(_ index: Int) -> Bool { units[index] == Unit.space || units[index] == Unit.tab }
        guard i + 1 < line.upperBound, [Unit.minus, Unit.star, Unit.plus].contains(units[i]), isBlank(i + 1) else {
            return line.lowerBound
        }
        i += 2
        var marker = Unit.bullet
        // Editors that strip trailing spaces leave `- [ ]` for an empty item.
        if i + 3 <= line.upperBound, units[i] == Unit.openBracket, units[i + 2] == Unit.closeBracket,
           i + 3 == line.upperBound || isBlank(i + 3), let box = checkbox(units[i + 1]) {
            marker = box
            i = min(i + 4, line.upperBound)
        }
        output.append(Array(repeating: Unit.tab, count: tabs + spaces / 2) + [marker, Unit.space])
        return i
    }

    private func checkbox(_ mark: UInt16) -> UInt16? {
        switch mark {
        case Unit.space: Unit.todo
        case 0x78, 0x58: Unit.done // x, X
        default: nil
        }
    }

    private func tokenize(_ range: Range<Int>, of units: [UInt16]) -> [Token] {
        struct Opener { var token: Int; var isImage: Bool; var visible: Int }
        var tokens: [Token] = []
        var openers: [Opener] = []
        /// Pieces of text so far. A link around nothing but markers would vanish, so it is not a link.
        var visible = 0
        var canExtend = false
        lazy var closingParens = matchParens(in: range, of: units)
        var i = range.lowerBound

        func add(_ kind: Kind, _ length: Int) {
            tokens.append(Token(kind: kind, source: i..<(i + length)))
            canExtend = false
            i += length
        }
        func addText(_ length: Int) {
            if canExtend, tokens[tokens.count - 1].source.upperBound == i {
                tokens[tokens.count - 1].source = tokens[tokens.count - 1].source.lowerBound..<(i + length)
                i += length
            } else {
                add(.text, length)
                canExtend = true
            }
            visible += 1
        }
        func addMarkers(_ lengths: [(marker: Int, length: Int)], opens: Bool = true, closes: Bool = true) {
            let end = i + lengths.reduce(0) { $0 + $1.length }
            let canOpen = opens && end < range.upperBound && !Unit.isWhitespace(units[end])
            let canClose = closes && i > range.lowerBound && !Unit.isWhitespace(units[i - 1])
            for (marker, length) in lengths { add(.marker(marker, canOpen: canOpen, canClose: canClose), length) }
        }
        func starts(with string: String) -> Bool { units[i..<range.upperBound].starts(with: string.utf16) }

        while i < range.upperBound {
            let unit = units[i]
            switch unit {
            case Unit.backslash where i + 1 < range.upperBound && Unit.isPunctuation(units[i + 1]):
                i += 1
                addText(1)
            case Unit.star, Unit.equals, Unit.tilde:
                let end = units[i..<range.upperBound].firstIndex { $0 != unit } ?? range.upperBound
                switch (unit, end - i) {
                case (Unit.star, 1): addMarkers([(1, 1)])
                case (Unit.star, 2): addMarkers([(0, 2)])
                case (Unit.star, 3): addMarkers([(0, 2), (1, 1)])
                case (Unit.tilde, 2): addMarkers([(2, 2)])
                case (Unit.equals, 2): addMarkers([(3, 2)])
                default: addText(end - i) // `====` is a line somebody drew.
                }
            case Unit.less where starts(with: "<u>"):
                addMarkers([(4, 3)], closes: false)
            case Unit.less where starts(with: "</u>"):
                addMarkers([(4, 4)], opens: false)
            case Unit.exclamation where starts(with: "!["):
                openers.append(Opener(token: tokens.count, isImage: true, visible: visible))
                add(.text, 2)
            case Unit.openBracket:
                openers.append(Opener(token: tokens.count, isImage: false, visible: visible))
                add(.text, 1)
            case Unit.closeBracket:
                let opener = openers.popLast()
                guard i + 1 < range.upperBound, units[i + 1] == Unit.openParen,
                      let (address, end) = readAddress(from: i + 2, to: range.upperBound, bareEnd: closingParens[i + 1], of: units) else {
                    addText(1)
                    continue
                }
                if let opener, opener.isImage, address.hasPrefix(Markdown.attachments),
                   case let name = String(address.dropFirst(Markdown.attachments.count)), Markdown.isAttachmentName(name) {
                    // A description between the brackets stays, as text after the image.
                    tokens[opener.token].kind = .image(name)
                    visible += 1
                    canExtend = false
                    i = end
                } else if let opener, !opener.isImage, visible > opener.visible, !address.isEmpty {
                    tokens[opener.token].kind = .linkStart(address)
                    add(.linkEnd, end - i)
                    openers.removeAll() // Links do not nest: the inner one wins.
                } else {
                    addText(end - i)
                }
            default:
                addText(1)
            }
        }
        return tokens
    }

    /// For each `(` its `)`, if there is no space between them. Found once per line: looking for it at every `](` would
    /// be quadratic on a long line without `)`.
    private func matchParens(in range: Range<Int>, of units: [UInt16]) -> [Int: Int] {
        var result: [Int: Int] = [:]
        var open: [Int] = []
        var i = range.lowerBound
        while i < range.upperBound {
            let unit = units[i]
            if unit == Unit.backslash, i + 1 < range.upperBound, Unit.isPunctuation(units[i + 1]) {
                i += 2
                continue
            }
            if unit == Unit.openParen {
                open.append(i)
            } else if unit == Unit.closeParen {
                if let start = open.popLast() { result[start] = i }
            } else if Unit.isWhitespace(unit) || Unit.isControl(unit) {
                open.removeAll()
            }
            i += 1
        }
        return result
    }

    /// The address after `](`, and the index after its `)`. `bareEnd` is where that is, unless the address is in `<>`.
    private func readAddress(from start: Int, to limit: Int, bareEnd: Int?, of units: [UInt16]) -> (String, Int)? {
        let isBracketed = start < limit && units[start] == Unit.less
        guard let limit = isBracketed ? limit : bareEnd else { return nil }
        var address: [UInt16] = []
        var i = isBracketed ? start + 1 : start
        while i < limit {
            let unit = units[i]
            if unit == Unit.backslash, i + 1 < limit, Unit.isPunctuation(units[i + 1]) {
                address.append(units[i + 1])
                i += 2
                continue
            }
            if isBracketed, unit == Unit.less { return nil }
            if isBracketed, unit == Unit.greater {
                guard i + 1 < limit, units[i + 1] == Unit.closeParen else { return nil }
                return (String(decoding: address, as: UTF16.self), i + 2)
            }
            address.append(unit)
            i += 1
        }
        return isBracketed ? nil : (String(decoding: address, as: UTF16.self), limit + 1)
    }

    /// Turns markers that have a partner into styles; the others stay text. A closing marker takes the nearest opening one.
    private func pairMarkers(_ tokens: inout [Token]) {
        var pending: [(token: Int, visible: Int)?] = Array(repeating: nil, count: Markdown.markers.count)
        var visible = 0
        for i in tokens.indices {
            switch tokens[i].kind {
            case .text, .image:
                visible += 1
            case let .marker(marker, canOpen, canClose):
                // Around nothing, both markers would vanish from the text.
                if canClose, let start = pending[marker], visible > start.visible {
                    tokens[start.token].kind = .styleOn(Markdown.markers[marker].style)
                    tokens[i].kind = .styleOff(Markdown.markers[marker].style)
                    pending[marker] = nil
                } else if canOpen {
                    pending[marker] = (i, visible)
                }
            default:
                break
            }
        }
    }
}
