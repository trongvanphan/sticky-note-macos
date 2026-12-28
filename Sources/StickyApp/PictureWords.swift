import AppKit
import StickyCore

/// Asks `sticky` for the text in pictures, one after the other. `each` gets the number of the file and its text. False when nobody answers.
@MainActor func readPictures(_ files: [URL], each: (Int, String) -> Void) async -> Bool {
    let process = Process(), output = Pipe()
    process.executableURL = AgentSetup.command
    process.arguments = ["--read-pictures"] + files.map(\.path)
    process.standardOutput = output
    process.standardInput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return false }
    defer { if process.isRunning { process.terminate() } }
    var index = 0
    // It ends with an error when the task is cancelled, and then nobody waits for the rest.
    do {
        for try await line in output.fileHandleForReading.bytes.lines {
            guard line.hasPrefix("."), let data = Data(base64Encoded: String(line.dropFirst())), index < files.count else { break }
            each(index, String(decoding: data, as: UTF8.self))
            index += 1
        }
    } catch {}
    return true
}

/// The words in the pictures of notes (F-55): for the search in the Library, and to be copied. Only in memory, and only when asked for.
@MainActor
final class PictureWords {
    enum Copy: Equatable { case reading, copied, nothing }

    var read = readPictures
    var pasteboard = NSPasteboard.general
    /// How long "Text copied" stays.
    var rest = Duration.seconds(2.5)
    /// More pictures were read, or none is left.
    var onRead: () -> Void = {}
    /// The strip of this note has to be drawn again.
    var onCopy: (UUID) -> Void = { _ in }
    private(set) var isReading = false
    private let store: NoteStore
    private var texts: [String: String] = [:]
    /// There is no `sticky`, and asking with every letter that is typed would not bring it.
    private var isBroken = false
    private var copies: [UUID: (state: Copy, task: Task<Void, Never>)] = [:]

    init(store: NoteStore) { self.store = store }

    /// Reads what no search has seen yet, in the background.
    func readAll() {
        let names = Array(store.unreadImages.prefix(100))
        guard !isReading, !isBroken, !names.isEmpty else { return }
        isReading = true
        Task {
            var count = 0
            isBroken = !(await read(names.map(store.imageURL)) { index, text in
                learn(text, names[index])
                count += 1
                onRead()
            })
            // It stopped at a picture: that one has no words for us, and the others get their turn.
            if !isBroken, count < names.count { learn("", names[count]) }
            isReading = false
            readAll()
            onRead()
        }
    }

    private func learn(_ text: String, _ name: String) {
        texts[name] = text
        store.setWords(text, inImage: name)
    }

    // MARK: Copying

    func copy(in id: UUID) -> Copy? { copies[id]?.state }

    func copyText(of name: String, in id: UUID) {
        copies[id]?.task.cancel()
        let task = Task {
            if texts[name] == nil { _ = await read([store.imageURL(name)]) { learn($1, name) } }
            guard !Task.isCancelled else { return }
            let text = texts[name] ?? ""
            if !text.isEmpty {
                pasteboard.clearContents()
                pasteboard.setString(text, forType: .string)
            }
            show(text.isEmpty ? .nothing : .copied, in: id)
            // Cancelled by the next one, or by the button: then the strip is theirs.
            do { try await Task.sleep(for: rest) } catch { return }
            dismiss(id)
        }
        copies[id] = (texts[name] == nil ? .reading : .copied, task)
        onCopy(id)
    }

    private func show(_ state: Copy, in id: UUID) {
        copies[id]?.state = state
        onCopy(id)
    }

    func dismiss(_ id: UUID) {
        copies.removeValue(forKey: id)?.task.cancel()
        onCopy(id)
    }
}

extension NoteWindow {
    @objc func copyPictureText(_ sender: NSMenuItem) {
        if let name = sender.representedObject as? String { controller?.pictures.copyText(of: name, in: id) }
    }
    @objc func dismissPictureCopy(_ sender: Any?) { controller?.pictures.dismiss(id) }
}

/// At the bottom of a note whose picture is read.
final class PictureBar: FooterBar {
    var state = PictureWords.Copy.reading {
        didSet {
            button.title = state == .reading ? L("Cancel") : L("OK")
            switch state {
            case .reading: show(L("Reading the picture…"), symbol: "text.viewfinder")
            case .copied: show(L("Text copied"), symbol: "checkmark")
            case .nothing: show(L("No text found"), symbol: "text.viewfinder")
            }
        }
    }
    init() { super.init(button: L("Cancel")) }
}
