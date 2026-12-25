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
        } else if NSString.stringEncoding(for: data, encodingOptions: nil, convertedString: &text, usedLossyConversion: nil) == 0 {
            throw CocoaError(.fileReadUnknownStringEncoding)
        }
        var result = (text as String? ?? "").replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if result.hasPrefix("\u{FEFF}") { result.removeFirst() }
        while result.hasSuffix("\n") { result.removeLast() }
        return result
    }
}

extension Importer {
    /// The same conversion as for pasted text.
    func richText(_ text: NSAttributedString) -> RichText {
        var result = RichTextBridge.richText(foreign: text.withListMarkers()) { data in
            // A picture that cannot be stored must not cost the text around it.
            ImageFile.png(from: data).flatMap { try? store.addImage($0) }
        }
        while result.string.hasSuffix("\n") { result.string.removeLast() }
        return result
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
