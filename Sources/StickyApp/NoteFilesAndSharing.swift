import AppKit
import StickyCore
import UniformTypeIdentifiers

/// PDFs and recordings in a note, tables, and giving a note to other apps (F-31 to F-34, ADR 0009).
extension NoteWindow: @preconcurrency NSSharingServicePickerDelegate {
    func insertTable(_ sender: Any?) { textView.insertTable() }

    func attachFile(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = true
        NSApp.activate(ignoringOtherApps: true)
        isAsking = true
        panel.begin { [weak self] response in
            defer {
                Activation.shared.giveBack(closing: panel)
                self?.isAsking = false
            }
            guard response == .OK, let self else { return }
            textView.insert(files: panel.urls)
        }
    }

    // MARK: Sound

    func recordVoice(_ sender: Any?) {
        guard let voice = controller?.voice, note?.isLocked == false else { return NSSound.beep() }
        if voice.isRecording(in: id) { return voice.stop() }
        textView.commitComposition()
        let id = id
        Task { await voice.record(in: id) }
    }
    @objc func stopVoice(_ sender: Any?) { controller?.voice.stop() }

    func openAttachment(_ name: String) {
        let file = store.imageURL(name)
        // Not a link to something else, which would start with this click.
        guard (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { return NSSound.beep() }
        if file.pathExtension.lowercased() == "m4a" { controller?.voice.toggle(name, in: id) } else { NSWorkspace.shared.open(file) }
    }

    // MARK: Sharing

    func shareNote(_ sender: Any?) {
        textView.commitComposition()
        // The files themselves: a link into our folder means nothing elsewhere.
        share([RichTextBridge.exported(textView.attributedString())] + SharedFile.copies(of: textView.content, from: store.imageURL))
    }

    func shareNoteAsPDF(_ sender: Any?) {
        do { share([try SharedFile.write(printer.pdf(), title: store.title(of: id))]) } catch { NotePrinter.explain(error) }
    }

    private func share(_ items: [Any]) {
        let picker = NSSharingServicePicker(items: items)
        picker.delegate = self
        self.picker = picker
        let header = noteView.header
        picker.show(relativeTo: header.bounds, of: header, preferredEdge: .minY)
    }

    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        self.picker = nil
        if service == nil { SharedFile.clear() }
    }
}

/// Files that are given to another app. They have to stay after the menu is gone, because nobody says when the other app
/// has read it; the next ones take their place, and the system empties the folder.
@MainActor enum SharedFile {
    private static let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("StickyNote-share-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)

    static func clear() { try? FileManager.default.removeItem(at: folder) }

    /// The files of a note under their titles: nobody wants to receive a "8C0B6B0E-….pdf". One that cannot be copied goes as it is.
    static func copies(of body: RichText, from place: (String) -> URL) -> [URL] {
        clear()
        var seen: Set<String> = [], files: [URL] = []
        for span in body.spans {
            guard let name = span.link.flatMap(Markdown.attachmentName), seen.insert(name).inserted,
                  FileManager.default.fileExists(atPath: place(name).path) else { continue }
            let ending = "." + (name as NSString).pathExtension
            var title = NotePrinter.fileName((body.string as NSString).substring(with: span.range))
            if title.lowercased().hasSuffix(ending) { title.removeLast(ending.count) }
            if title.isEmpty || title.hasPrefix(".") { title = L("Note") }
            // Two files may have the same title.
            let copy = folder.appendingPathComponent(String(files.count + 1)).appendingPathComponent(title + ending)
            do {
                try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: place(name), to: copy)
                files.append(copy)
            } catch { files.append(place(name)) }
        }
        return files
    }

    static func write(_ pdf: Data, title: String) throws -> URL {
        clear()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = NotePrinter.fileName(title.trimmingCharacters(in: .whitespacesAndNewlines))
        let file = folder.appendingPathComponent((name.isEmpty || name.hasPrefix(".") ? L("Note") : name) + ".pdf")
        try pdf.write(to: file, options: .atomic)
        return file
    }
}
