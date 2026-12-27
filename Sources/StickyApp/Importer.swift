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
    /// What the open panel lets a person choose. The extension "rtfd" gives a type that no RTFD file has. Without `.folder`, Import only opens a folder.
    static let contentTypes = extensions.compactMap { UTType(filenameExtension: $0) } + [.rtfd, .folder]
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
        panel.allowedContentTypes = Self.contentTypes
        if FileManager.default.fileExists(atPath: Self.stickiesFolder.path) { panel.directoryURL = Self.stickiesFolder }
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            defer { Activation.shared.giveBack(closing: panel) }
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
            guard response == .OK, let folder = panel.url else { return Activation.shared.giveBack(closing: panel) }
            do {
                _ = try store.export(to: folder)
                NSWorkspace.shared.activateFileViewerSelecting([folder])
            } catch {
                let alert = NSAlert(error: error)
                alert.messageText = L("The notes could not be exported")
                alert.informativeText = error.localizedDescription
                alert.runModal()
                Activation.shared.giveBack(closing: panel)
            }
        }
    }

    // MARK: Reading

    /// Imported notes are closed: a hundred of them belong in the Library, not on the desktop.
    func importFiles(_ urls: [URL]) -> Result {
        var result = Result()
        // Told once, however many pictures are lost.
        var missed: (any Error)?
        defer { missed.map { store.onError?($0) } }
        for file in urls.flatMap(files) {
            do {
                let body = try read(file) { missed = missed ?? $0 }
                guard !body.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                // A file without dates is as new as its import.
                let dates = try? file.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
                let modified = dates?.contentModificationDate ?? Date()
                let note = Note(created: dates?.creationDate ?? modified, modified: modified, paper: preferences.newNotePaper,
                                layer: preferences.newNoteLayer, isOpen: false, fontSize: preferences.newNoteFontSize)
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

    /// `missed` gets the error of each picture that is not in the result because it could not be stored.
    private func read(_ file: URL, missed: (any Error) -> Void) throws -> RichText {
        switch file.pathExtension.lowercased() {
        case "rtf": try richText(NSAttributedString(url: file, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil), missed: missed)
        case "rtfd": try richText(NSAttributedString(url: file, options: [.documentType: NSAttributedString.DocumentType.rtfd], documentAttributes: nil), missed: missed)
        case "txt": RichTextBridge.richText(plain: try text(file))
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
        } else if isDamagedUTF8(data) {
            throw CocoaError(.fileReadCorruptFile)
        } else if NSString.stringEncoding(for: data, encodingOptions: nil, convertedString: &text, usedLossyConversion: nil) == 0 {
            throw CocoaError(.fileReadUnknownStringEncoding)
        }
        var result = (text as String? ?? "").replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if result.hasPrefix("\u{FEFF}") { result.removeFirst() }
        while result.hasSuffix("\n") { result.removeLast() }
        return result.replacingOccurrences(of: "\0", with: "")
    }

    /// Whether data that is not UTF-8 was: one bad byte, or cut off within a character. Read as anything else, "Tiếng Việt"
    /// would become "Tiáº¿ng Viá»‡t". Text in an older encoding has hardly a byte sequence that is a character in UTF-8.
    private func isDamagedUTF8(_ data: Data) -> Bool {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) { return false }
        var good = 0, bad = 0
        for scalar in String(decoding: data, as: UTF8.self).unicodeScalars where !scalar.isASCII {
            if scalar == "\u{FFFD}" { bad += 1 } else { good += UTF8.width(scalar) }
        }
        // Nothing but the beginning of a character at the very end, two bytes of it or more.
        let isCut = bad == 1 && (2...3).contains { count in
            guard let lead = data.suffix(count).first, data.suffix(count).dropFirst().allSatisfy({ $0 & 0xC0 == 0x80 }) else { return false }
            return count == 2 ? (0xE0...0xF4).contains(lead) : (0xF0...0xF4).contains(lead)
        }
        return good > bad || isCut
    }
}

extension Importer {
    /// The same conversion as for pasted text.
    func richText(_ text: NSAttributedString, missed: (any Error) -> Void = { _ in }) -> RichText {
        var result = RichTextBridge.richText(foreign: text) { data in
            // A picture that cannot be stored must not cost the text around it.
            guard let png = ImageFile.png(from: data) else { return nil }
            do { return try store.addImage(png) } catch {
                missed(error)
                return nil
            }
        }
        while result.string.hasSuffix("\n") { result.string.removeLast() }
        // A style or link may have covered the line breaks as well.
        let all = NSRange(location: 0, length: result.string.utf16.count)
        result.spans = result.spans.compactMap { span in
            guard let range = span.range.intersection(all), range.length > 0 else { return nil }
            return RichText.Span(range: range, style: span.style, link: span.link, image: span.image)
        }
        return result
    }

    /// A Markdown file names its images; copies of them belong to us. An image that is missing is left out.
    func withImages(_ body: RichText, from folder: URL) throws -> RichText {
        var body = body
        func find(_ name: String) -> URL? {
            [folder, folder.deletingLastPathComponent()].map { $0.appendingPathComponent("attachments").appendingPathComponent(name) }
                .first { FileManager.default.fileExists(atPath: $0.path) }
        }
        // A title that is partly bold is more than one link to the same file.
        var copies: [String: String] = [:]
        for index in body.spans.indices.reversed() {
            // The words of a link to a missing file stay, as plain text.
            if let name = body.spans[index].link.flatMap(Markdown.attachmentName) {
                if copies[name] == nil { copies[name] = try find(name).flatMap(store.addFile) }
                body.spans[index].link = copies[name].map(Markdown.link)
                if body.spans[index].link == nil, body.spans[index].style.isEmpty { body.spans.remove(at: index) }
                continue
            }
            guard let name = body.spans[index].image else { continue }
            if let file = find(name) {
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
