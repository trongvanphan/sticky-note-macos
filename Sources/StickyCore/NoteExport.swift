import Foundation

/// Notes as files for other apps (F-18). Only reads: what changes a note is in NoteStore.swift.
extension NoteStore {
    /// One Markdown file per note, named after its title, with images beside them. Returns the number of notes.
    /// Images are in `attachments/` in the same folder. Files that are already there are never replaced.
    /// An image that cannot be copied is reported after all texts are written.
    public func export(to folder: URL, includingDeleted: Bool = false) throws -> Int {
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let images = folder.appendingPathComponent("attachments", isDirectory: true)
        let notes = notes + (includingDeleted ? deletedNotes : [])
        var imageError: (any Error)?
        // All names first, because a link names the file of another note.
        var files: [UUID: String] = [:]
        // Nothing empty stays behind when a text cannot be written.
        var unwritten: Set<String> = []
        defer { for name in unwritten { try? manager.removeItem(at: folder.appendingPathComponent(name)) } }
        for note in notes {
            let title = Self.fileName(ListEditing.title(of: body(of: note.id).string))
            var name = title + ".md", number = 2
            while manager.fileExists(atPath: folder.appendingPathComponent(name).path) {
                name = "\(title) \(number).md"
                number += 1
            }
            // Made at once, so that the disk decides which names are the same: case, accents, ß and ss.
            try Data().write(to: folder.appendingPathComponent(name), options: .withoutOverwriting)
            unwritten.insert(name)
            files[note.id] = name
        }
        // The copy of each image and file, for all notes that use it.
        var copies: [String: String] = [:]
        for note in notes {
            var body = body(of: note.id)
            body.spans = body.spans.map { span in
                var span = span
                // One that is not exported leaves its words.
                if let id = span.link.flatMap(Markdown.noteID) { span.link = files[id].map(Self.address(ofFile:)) }
                return span
            }
            for index in body.spans.indices {
                let span = body.spans[index]
                guard let name = span.image ?? span.link.flatMap(Markdown.attachmentName) else { continue }
                if copies[name] == nil {
                    let source = imageURL(name)
                    copies[name] = Self.freeName(for: source, in: images)
                    let copy = images.appendingPathComponent(copies[name]!)
                    // A missing image must not keep the text from being exported.
                    if manager.fileExists(atPath: source.path), !manager.fileExists(atPath: copy.path) {
                        do {
                            try manager.createDirectory(at: images, withIntermediateDirectories: true)
                            try manager.copyItem(at: source, to: copy)
                        } catch { imageError = imageError ?? error }
                    }
                }
                if span.image != nil {
                    body.spans[index].image = copies[name]
                } else {
                    body.spans[index].link = copies[name].map(Markdown.link(toAttachment:))
                }
            }
            let file = folder.appendingPathComponent(files[note.id]!)
            try Data(Markdown.forExport(Markdown.write(body)).utf8).write(to: file, options: .atomic)
            unwritten.remove(files[note.id]!)
        }
        if let imageError { throw imageError }
        return notes.count
    }

    /// The name of a file in `folder`, or a new one where another file has it. The new one is an id, because a link to
    /// a file is only known by one.
    private static func freeName(for source: URL, in folder: URL) -> String {
        let name = source.lastPathComponent, taken = folder.appendingPathComponent(name).path
        let manager = FileManager.default
        guard manager.fileExists(atPath: source.path), manager.fileExists(atPath: taken),
              !manager.contentsEqual(atPath: source.path, andPath: taken) else { return name }
        return UUID().uuidString + "." + source.pathExtension
    }

    /// As a link writes the name of a file: in a web address some characters have another meaning.
    private static func address(ofFile name: String) -> String {
        name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: ":()"))) ?? name
    }

    private static func fileName(_ title: String) -> String {
        let unsafe = CharacterSet(charactersIn: "/:\\\u{FFFC}").union(.controlCharacters).union(.newlines)
        var name = String(String.UnicodeScalarView(title.unicodeScalars.filter { !unsafe.contains($0) }))
        // A leading dot would hide the file.
        name = String(name.drop { $0 == "." || $0.isWhitespace })
        // A name may have 255 bytes; this leaves room for a number and the extension.
        while name.utf8.count > 200 { name.removeLast() }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Note" : name
    }
}

/// Images are one folder up from our own notes, and beside the notes of an export.
extension Markdown {
    /// The end of a link's words and the start of its address, which stands in `<…>` if it has a space or a bracket.
    /// The writer puts a backslash before a bracket of the text, so one after an odd number of them ends no link.
    private static let linkStart = #"(?<!\\)((?:\\\\)*\]\(<?)"#

    static func forExport(_ markdown: String) -> String {
        markdown.replacingOccurrences(of: linkStart + #"\.\./attachments/"#, with: "$1attachments/", options: .regularExpression)
    }

    /// The way back.
    public static func fromExport(_ markdown: String) -> String {
        markdown.replacingOccurrences(of: linkStart + "attachments/", with: "$1../attachments/", options: .regularExpression)
    }
}
