import AppKit
import StickyCore
import UniformTypeIdentifiers

/// Brings files in as notes, and writes all notes out as Markdown (F-18).
@MainActor
struct Importer {
    struct Result: Equatable {
        var imported: [UUID] = []
        /// Files that could not be read. The others are imported all the same.
        var failed: [URL] = []
    }

    static let extensions = ["txt", "md", "markdown", "rtf", "rtfd"]
    /// Where Apple Stickies keeps one RTFD file per note.
    static let stickiesFolder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Containers/com.apple.Stickies/Data/Library/Stickies")

    let store: NoteStore
    let preferences: Preferences

    // MARK: Panels

    func askAndImport(finished: @escaping () -> Void) {
        let panel = NSOpenPanel()
        panel.message = L("Choose text, Markdown or RTF files, or a folder of them. Each file becomes a note.")
        panel.prompt = L("Import")
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = Self.extensions.compactMap { UTType(filenameExtension: $0) }
        if FileManager.default.fileExists(atPath: Self.stickiesFolder.path) { panel.directoryURL = Self.stickiesFolder }
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            guard response == .OK else { return }
            let result = importFiles(panel.urls)
            if !result.imported.isEmpty { finished() }
            if result.failed.isEmpty, !result.imported.isEmpty { return }
            let alert = NSAlert()
            alert.messageText = result.failed.isEmpty ? L("There was nothing to import") : L("Some files could not be read")
            alert.informativeText = result.failed.isEmpty
                ? L("The folder has no text, Markdown or RTF files with text in them.")
                : result.failed.prefix(10).map(\.lastPathComponent).joined(separator: "\n")
            alert.runModal()
        }
    }

    func askAndExport() {
        let panel = NSOpenPanel()
        panel.message = L("Choose a folder. Every note is written there as a Markdown file.")
        panel.prompt = L("Export")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            guard response == .OK, let folder = panel.url else { return }
            do {
                _ = try store.export(to: folder)
                NSWorkspace.shared.activateFileViewerSelecting([folder])
            } catch {
                let alert = NSAlert(error: error)
                alert.messageText = L("The notes could not be exported")
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }

    // MARK: Reading

    /// Imported notes are closed: a hundred of them belong in the Library, not on the desktop.
    func importFiles(_ urls: [URL]) -> Result {
        var result = Result()
        for file in urls.flatMap(files) {
            do {
                let body = try read(file)
                guard !body.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                // A file without dates is as new as its import.
                let dates = try? file.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
                let modified = dates?.contentModificationDate ?? Date()
                let note = Note(created: dates?.creationDate ?? modified, modified: modified, paper: preferences.newNotePaper,
                                layer: preferences.newNoteLayer, isOpen: false)
                result.imported.append(store.create(note, body: body).id)
            } catch {
                result.failed.append(file)
            }
        }
        return result
    }

    /// The file itself, or the files directly in a folder. Not deeper: choosing Documents by mistake must stay harmless.
    private func files(_ url: URL) -> [URL] {
        if Self.extensions.contains(url.pathExtension.lowercased()) { return [url] }
        // Something that is neither a folder nor of a known type cannot be chosen in the panel.
        let content = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        return content.filter { Self.extensions.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    private func read(_ file: URL) throws -> RichText {
        switch file.pathExtension.lowercased() {
        case "rtf": try richText(NSAttributedString(url: file, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil))
        case "rtfd": try richText(NSAttributedString(url: file, options: [.documentType: NSAttributedString.DocumentType.rtfd], documentAttributes: nil))
        case "txt": RichText(try text(file))
        default:
            // Our own export keeps images beside the notes, where the folder of the app has them one level up.
            try withImages(Markdown.read(text(file).replacingOccurrences(of: "](attachments/", with: "](../attachments/")),
                           from: file.deletingLastPathComponent())
        }
    }

    private func text(_ file: URL) throws -> String {
        let data = try Data(contentsOf: file)
        var text: NSString?
        if let utf8 = String(data: data, encoding: .utf8) {
            text = utf8 as NSString
        } else if NSString.stringEncoding(for: data, encodingOptions: nil, convertedString: &text, usedLossyConversion: nil) == 0 {
            throw CocoaError(.fileReadUnknownStringEncoding)
        }
        var result = (text as String? ?? "").replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if result.hasPrefix("\u{FEFF}") { result.removeFirst() }
        while result.hasSuffix("\n") { result.removeLast() }
        return result
    }
}

// MARK: - From attributed text

extension Importer {
    /// Keeps bold, italic, underline, strikethrough, links, images and lists. Fonts and colours come from the paper.
    func richText(_ source: NSAttributedString) throws -> RichText {
        var result = RichText()
        let text = source.string as NSString
        var start = 0
        while start < text.length {
            var end = 0, contentsEnd = 0
            text.getParagraphStart(nil, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: start, length: 0))
            if start > 0 { result.string += "\n" }
            try append(line: NSRange(location: start, length: contentsEnd - start), of: source, to: &result)
            start = end
        }
        while result.string.hasSuffix("\n") { result.string.removeLast() }
        return result
    }

    private func append(line: NSRange, of source: NSAttributedString, to result: inout RichText) throws {
        var line = line
        let text = source.string as NSString
        let style = line.length > 0
            ? source.attribute(.paragraphStyle, at: line.location, effectiveRange: nil) as? NSParagraphStyle : nil
        if let list = style?.textLists.last {
            // Some versions of macOS leave the marker in the text ("⇥•⇥item"), others only name the list.
            let marker = text.range(of: "^\\t[^\\t]{1,8}\\t", options: .regularExpression, range: line)
            if marker.location != NSNotFound {
                line = NSRange(location: NSMaxRange(marker), length: line.length - marker.length)
            }
            result.string += String(repeating: "\t", count: (style?.textLists.count ?? 1) - 1) + prefix(list, in: source, at: line.location)
        }
        var failure: Error?
        source.enumerateAttributes(in: line) { attributes, range, _ in
            do { try append(range, attributes, of: text, to: &result) } catch { failure = error }
        }
        if let failure { throw failure }
    }

    private func prefix(_ list: NSTextList, in source: NSAttributedString, at location: Int) -> String {
        switch list.markerFormat {
        case .box: return "☐ "
        case .check: return "☑ "
        case .disc, .circle, .square, .diamond, .hyphen: return "• "
        default:
            guard list.isOrdered, location < source.length else { return "• " }
            // Numbers are not a list of ours; they stay as words.
            return list.marker(forItemNumber: source.itemNumber(in: list, at: location)) + " "
        }
    }

    private func append(_ range: NSRange, _ attributes: [NSAttributedString.Key: Any], of text: NSString, to result: inout RichText) throws {
        let location = (result.string as NSString).length
        if let attachment = attributes[.attachment] as? NSTextAttachment {
            guard let png = Self.png(attachment) else { return }
            result.string += "\u{FFFC}"
            result.spans.append(.init(range: NSRange(location: location, length: 1), image: try store.addImage(png)))
            return
        }
        // A line separator would be a second line without its marker; other apps use it for a soft break.
        result.string += text.substring(with: range).replacingOccurrences(of: "\u{2028}", with: "\n")
            .replacingOccurrences(of: "\u{FFFC}", with: "")
        let link = (attributes[.link] as? URL)?.absoluteString ?? attributes[.link] as? String
        var style: InlineStyle = []
        let traits = (attributes[.font] as? NSFont)?.fontDescriptor.symbolicTraits ?? []
        if traits.contains(.bold) { style.insert(.bold) }
        if traits.contains(.italic) { style.insert(.italic) }
        if link == nil, attributes[.underlineStyle] as? Int ?? 0 != 0 { style.insert(.underline) }
        if attributes[.strikethroughStyle] as? Int ?? 0 != 0 { style.insert(.strikethrough) }

        let length = (result.string as NSString).length - location
        // The editor finds bare addresses itself.
        let named = link.flatMap { address in
            let words = (result.string as NSString).substring(from: location)
            return words == address || words + "/" == address ? nil : address
        }
        guard length > 0, !style.isEmpty || named != nil else { return }
        if let last = result.spans.last, NSMaxRange(last.range) == location, last.style == style, last.link == named, last.image == nil {
            result.spans[result.spans.count - 1].range.length += length
        } else {
            result.spans.append(.init(range: NSRange(location: location, length: length), style: style, link: named))
        }
    }

    private static func png(_ attachment: NSTextAttachment) -> Data? {
        let data = attachment.fileWrapper?.regularFileContents ?? attachment.contents
        if let data, data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return data }
        guard let image = data.flatMap(NSImage.init(data:)) ?? attachment.image,
              let bitmap = image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }

    /// A Markdown file names its images; copies of them belong to us. An image that is missing is left out.
    func withImages(_ body: RichText, from folder: URL) throws -> RichText {
        var body = body
        for index in body.spans.indices.reversed() {
            guard let name = body.spans[index].image else { continue }
            let places = [folder, folder.deletingLastPathComponent()].map { $0.appendingPathComponent("attachments") }
            if let file = places.map({ $0.appendingPathComponent(name) }).first(where: { FileManager.default.fileExists(atPath: $0.path) }) {
                body.spans[index].image = try store.addImage(Data(contentsOf: file))
                continue
            }
            let range = body.spans[index].range
            body.string = (body.string as NSString).replacingCharacters(in: range, with: "")
            body.spans.remove(at: index)
            for later in body.spans.indices where body.spans[later].range.location > range.location {
                body.spans[later].range.location -= range.length
            }
        }
        return body
    }
}
