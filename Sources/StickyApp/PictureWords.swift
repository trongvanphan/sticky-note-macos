import AppKit
import StickyCore

/// Asks `sticky` for the text in pictures, one after the other. `each` gets the number of the file and its text. False when nobody answers.
/// A cancelled task ends the program that reads, too.
@MainActor func readPictures(_ files: [URL], each: (Int, String) -> Void) async -> Bool {
    await readPictures(files, with: AgentSetup.command, each: each)
}

@MainActor func readPictures(_ files: [URL], with command: URL, each: (Int, String) -> Void) async -> Bool {
    let process = Process(), output = Pipe()
    process.executableURL = command
    process.arguments = ["--read-pictures"] + files.map(\.path)
    process.standardOutput = output
    process.standardInput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    let (pieces, source) = readPieces(of: output.fileHandleForReading)
    defer { source.cancel() }
    do { try process.run() } catch { return false }
    defer { if process.isRunning { process.terminate() } }
    var index = 0, waiting = Data()
    for await piece in pieces {
        waiting += piece
        while let end = waiting.firstIndex(of: 10) {
            let line = waiting[waiting.startIndex..<end]
            waiting = Data(waiting[(end + 1)...])
            guard !Task.isCancelled, line.first == UInt8(ascii: "."), let text = Data(base64Encoded: line.dropFirst()), index < files.count else { return true }
            each(index, String(decoding: text, as: UTF8.self))
            index += 1
        }
    }
    return true
}

/// Everything that arrives, until the end or until `source` is cancelled, which closes the file. Not `FileHandle.bytes`: it does not notice that
/// it is cancelled before something comes, and lets other readers wait. Not `readabilityHandler`: it leaves the file open, and closing it
/// while the handler still reads would end the app.
private func readPieces(of file: FileHandle) -> (AsyncStream<Data>, any DispatchSourceRead) {
    let (pieces, stream) = AsyncStream<Data>.makeStream()
    let descriptor = file.fileDescriptor
    let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: DispatchQueue(label: "pictures"))
    source.setEventHandler {
        var bytes = [UInt8](repeating: 0, count: 65536)
        let count = read(descriptor, &bytes, bytes.count)
        if count > 0 { stream.yield(Data(bytes[..<count])) } else if count == 0 || errno != EINTR { stream.finish() }
    }
    source.setCancelHandler {
        // Nothing reads any more. An error here changes nothing: all of it was read, or nobody wants it.
        try? file.close()
        stream.finish()
    }
    source.activate()
    return (pieces, source)
}

/// The words in the pictures of notes (F-55): for the search in the Library, and to be copied. Only in memory, and only when asked for.
@MainActor
final class PictureWords {
    enum Copy: Equatable { case reading, copied, nothing, failed }

    var read: @MainActor ([URL], (Int, String) -> Void) async -> Bool = { await readPictures($0, each: $1) }
    var pasteboard = NSPasteboard.general
    /// How long "Text copied" stays.
    var rest = Duration.seconds(2.5)
    /// This picture was read; nil when no more is.
    var onRead: (String?) -> Void = { _ in }
    /// The strip of this note has to be drawn again.
    var onCopy: (UUID) -> Void = { _ in }
    private let store: NoteStore
    private var texts: [String: String] = [:]
    private var reading: Task<Void, Never>?
    var isReading: Bool { reading != nil }
    /// There is no `sticky`, or it ends without an answer. Asking with every letter that is typed would not change that.
    private var isBroken = false
    private var copies: [UUID: (state: Copy, task: Task<Void, Never>)] = [:]

    init(store: NoteStore) { self.store = store }

    /// A picture that sync has not brought yet gets its turn later, instead of counting as one without words.
    private var unread: [String] { store.unreadImages.filter(isHere) }
    private func isHere(_ name: String) -> Bool { FileManager.default.fileExists(atPath: store.imageURL(name).path) }

    /// Reads what no search has seen yet, in the background, until there is no more or `stopReading`.
    func readAll() {
        guard !isReading, !isBroken, !unread.isEmpty else { return }
        reading = Task {
            // Two pictures in a row without an answer: it is not the pictures.
            var failures = 0
            while failures < 2 {
                let names = Array(unread.prefix(30))
                guard !names.isEmpty else { break }
                var count = 0
                let isThere = await read(names.map(store.imageURL)) { index, text in
                    learn(text, names[index])
                    count += 1
                    onRead(names[index])
                }
                // By `stopReading`, which has cleared up already.
                guard !Task.isCancelled else { return }
                guard isThere else { failures = 2; break }
                failures = count == 0 ? failures + 1 : 0
                // It stopped at a picture: that one has no words for us, and the others get their turn.
                if count < names.count { learn("", names[count]) }
            }
            isBroken = failures == 2
            reading = nil
            onRead(nil)
        }
    }

    func stopReading() {
        reading?.cancel()
        reading = nil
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
            if texts[name] == nil, isHere(name) { _ = await read([store.imageURL(name)]) { learn($1, name) } }
            guard !Task.isCancelled else { return }
            let isRead = texts[name] != nil
            let text = texts[name] ?? ""
            if !text.isEmpty {
                pasteboard.clearContents()
                pasteboard.setString(text, forType: .string)
            }
            show(!isRead ? .failed : text.isEmpty ? .nothing : .copied, in: id)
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
            case .failed: show(L("This picture cannot be read"), symbol: "exclamationmark.triangle")
            }
        }
    }
    init() { super.init(button: L("Cancel")) }
}
