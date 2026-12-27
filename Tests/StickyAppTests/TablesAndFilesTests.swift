import AppKit
import StickyCore
import Testing
@testable import StickyApp

@MainActor @Suite struct TablesAndFilesTests {
    let desk: TestDesk
    init() throws { desk = try TestDesk() }

    private final class Run: AudioRun {
        var file: URL?
        private(set) var isStopped = false
        func stop() { isStopped = true }
    }
    /// A microphone and a loudspeaker of paper.
    private final class Studio {
        var isAllowed = true
        var denied = 0
        var runs: [Run] = []
        var ended: (@MainActor () -> Void)?
        var unsaved: [URL] = []
        var isBroken = false, failed = 0
        @MainActor var system: AudioSystem {
            AudioSystem(
                isAvailable: { true }, isAllowed: { self.isAllowed }, explainDenied: { self.denied += 1 },
                explainFailed: { self.failed += 1 },
                explainUnsaved: { self.unsaved.append($0) },
                record: { file, ended in
                    if self.isBroken { throw CocoaError(.fileWriteUnknown) }
                    self.ended = ended
                    try Data("tiếng".utf8).write(to: file)
                    let run = Run(); run.file = file; self.runs.append(run); return run
                },
                play: { file, ended in
                    let run = Run(); run.file = file; self.runs.append(run); self.ended = ended; return run
                })
        }
    }
    private func pdf(_ name: String = "Hợp đồng [2].pdf") throws -> URL {
        let file = desk.home.appendingPathComponent(name)
        try Data("%PDF-1.4".utf8).write(to: file)
        return file
    }
    private func pasteboard() -> NSPasteboard { NSPasteboard(name: .init("test." + UUID().uuidString)) }
    private func attachments() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: desk.home.appendingPathComponent("attachments").path)
    }

    // MARK: Tables

    @Test func aTableIsInsertedAndFilledWithTheKeyboard() throws {
        let window = try desk.note("Giá")
        window.insertTable(nil)
        let text = window.textView
        text.type("Món\tTiền\tBún\t45k\tPhở\t50k\n")
        #expect(text.string.hasPrefix("Giá\n| Món | Tiền |\n| --- | --- |\n| Bún | 45k |\n| Phở | 50k |\n|  |  |"))
        text.type("\nHết")
        #expect(desk.store.body(of: window.id).string.contains("| Phở | 50k |\nHết"))
        #expect(TableEditing.tables(in: text.string).map(\.count) == [4])
    }

    @Test func returnAfterTabMakesARowAndKeepsTheCell() throws {
        let window = try desk.note("| Món | Giá |\n| --- | --- |\n| Bún | 45k |")
        window.textView.select("Bún")
        window.textView.type("\t\n")
        #expect(window.textView.string == "| Món | Giá |\n| --- | --- |\n| Bún | 45k |\n|  |  |")
    }

    private func pipes(_ text: NoteTextView, line: Int) -> [CGFloat] {
        guard let layout = text.layoutManager, let container = text.textContainer else { return [] }
        layout.ensureLayout(for: container)
        let string = text.string as NSString
        var start = 0
        for _ in 0..<line { start = NSMaxRange(string.lineRange(for: NSRange(location: start, length: 0))) }
        let row = string.lineRange(for: NSRange(location: start, length: 0))
        return (row.location..<NSMaxRange(row)).filter { string.character(at: $0) == 0x7C }.map {
            layout.boundingRect(forGlyphRange: NSRange(location: layout.glyphIndexForCharacter(at: $0), length: 1), in: container).minX
        }
    }
    private let table = "| Món | Giá |\n| --- | --- |\n| Bún chả Hà Nội | 45k |\n|  | 5 |"

    @Test func columnsStandUnderEachOtherAlsoAfterAnEdit() throws {
        let window = try desk.note(table)
        window.contentView?.layoutSubtreeIfNeeded()
        let text = window.textView
        func check(_ comment: Comment) {
            let first = pipes(text, line: 0)
            #expect(first.count == 3, comment)
            for line in 1...3 {
                for (a, b) in zip(first, pipes(text, line: line)) { #expect(abs(a - b) < 0.6, comment) }
            }
        }
        check("as loaded")
        text.select("45k")
        text.type("125.000đ")
        check("a longer cell moves the other rows")
        let own = RichTextBridge.richText(from: text.attributedString())
        #expect(own.spans.isEmpty, "bold titles and spaces are only a look")
    }

    @Test func aTableThatIsTooWideHasNoColumns() throws {
        let window = try desk.note(table, at: CGRect(x: 0, y: 0, width: 160, height: 240))
        window.contentView?.layoutSubtreeIfNeeded()
        let text = window.textView
        var hasKern = false
        text.textStorage?.enumerateAttribute(.kern, in: NSRange(location: 0, length: text.textStorage?.length ?? 0)) { value, _, _ in
            if value != nil { hasKern = true }
        }
        #expect(!hasKern)
        window.setFrame(CGRect(x: 0, y: 0, width: 400, height: 240), display: false)
        window.contentView?.layoutSubtreeIfNeeded()
        #expect(text.attribute(.kern, on: " | Giá") != nil, "there is room now")
    }

    @Test func aTableFromAWebPageIsATable() throws {
        let html = "<p>Giá</p><table><tr><th>Món</th><th>Tiền</th></tr><tr><td>Bún <b>chả</b></td><td>45k</td></tr></table><p>Hết</p>"
        #expect(HTMLReader.read(html) { _ in nil }?.string == "Giá\n| Món | Tiền |\n| --- | --- |\n| Bún chả | 45k |\nHết")
        let rich = """
            <table><caption>Bảng giá</caption><tr><th>A</th><th>B</th></tr>
            <tr><td><a href="https://a.vn/x">trang</a> </td><td><p>một</p><p>hai|ba</p></td></tr><tr><td>c</td></tr></table>
            """
        let read = try #require(HTMLReader.read(rich) { _ in nil })
        #expect(read.string == "Bảng giá\n| A | B |\n| --- | --- |\n| trang | một hai¦ba |\n| c |  |")
        #expect(read.spans.map(\.link) == ["https://a.vn/x"])
        let layout = "<table><tr><td><ul><li>một</li></ul></td><td>hai</td></tr><tr><td>ba</td><td>bốn</td></tr></table>"
        #expect(HTMLReader.read(layout) { _ in nil }?.string.contains("|") == false)
    }

    // MARK: Text files

    @Test func severalFilesStandBelowEachOther() throws {
        let window = try desk.note()
        let files = try [("trống.txt", ""), ("một.txt", "một"), ("hai.md", "**hai**\n"), ("ba.txt", "ba")].map { name, text in
            let file = desk.home.appendingPathComponent(name)
            try Data(text.utf8).write(to: file)
            return file
        }
        window.textView.insert(files: files)
        #expect(Markdown.write(desk.store.body(of: window.id)) == "một\n**hai**\nba", "an empty file leaves no empty line")
    }

    // MARK: PDF

    @Test func aPDFIsCopiedAndOpensWithAClick() throws {
        let window = try desk.note("Xem ")
        window.textView.insert(files: [try pdf()])
        window.textView.type(" nhé")
        let body = desk.store.body(of: window.id)
        #expect(body.string == "Xem Hợp đồng [2].pdf nhé")
        let name = try #require(body.attachments.first)
        #expect(try attachments() == [name])
        #expect(Markdown.read(Markdown.write(body)) == body)
        var opened: String?
        window.textView.onOpenFile = { opened = $0 }
        window.textView.clicked(onLink: Markdown.link(toAttachment: name), at: 5)
        #expect(opened == name)
    }

    @Test func cutAndPasteKeepsTheFile() throws {
        let from = try desk.note(), to = try desk.note("Tới: ")
        from.textView.insert(files: [try pdf()])
        let body = desk.store.body(of: from.id), board = pasteboard()
        from.textView.selectAll(nil)
        #expect(from.textView.writeSelection(to: board, types: [.rtf, .string]))
        #expect(board.string(forType: .string) == "Hợp đồng [2].pdf")
        #expect(to.textView.readSelection(from: board, type: .rtf))
        #expect(desk.store.body(of: to.id).attachments == body.attachments)
        board.releaseGlobally()
    }

    @Test func anImportBringsTheFilesAlong() throws {
        let window = try desk.note()
        window.textView.insert(files: [try pdf()])
        let folder = desk.home.appendingPathComponent("ngoài/xuất")
        #expect(try desk.store.export(to: folder) == 1)
        let importer = Importer(store: desk.store, preferences: desk.preferences)
        let copy = try #require(importer.importFiles([folder]).imported.first)
        let name = try #require(desk.store.body(of: copy).attachments.first)
        #expect(name != desk.store.body(of: window.id).attachments.first)
        #expect(FileManager.default.fileExists(atPath: desk.store.imageURL(name).path))

        try FileManager.default.removeItem(at: folder.appendingPathComponent("attachments"))
        let bare = try #require(importer.importFiles([folder]).imported.first)
        #expect(desk.store.body(of: bare) == RichText("Hợp đồng [2].pdf"))
    }

    // MARK: Sound

    @Test func aRecordingGoesIntoTheNote() async throws {
        let studio = Studio(), window = try desk.note("Họp")
        desk.notes.voice.system = studio.system
        await desk.notes.voice.record(in: window.id)
        #expect(window.noteView.footer is VoiceBar)
        window.stopVoice(nil)
        #expect(window.noteView.footer == nil)
        #expect(studio.runs.map(\.isStopped) == [true])
        let name = try #require(desk.store.body(of: window.id).attachments.first)
        #expect(name.hasSuffix(".m4a"))
        #expect(try Data(contentsOf: desk.store.imageURL(name)) == Data("tiếng".utf8))
        let source = try #require(studio.runs[0].file)
        #expect(!FileManager.default.fileExists(atPath: source.path))

        window.openAttachment(name)
        #expect(desk.notes.voice.activity(in: window.id) == .playing(name: name))
        studio.ended?()
        #expect(desk.notes.voice.activity(in: window.id) == nil)
        window.openAttachment(name)
        window.openAttachment(name)
        #expect(desk.notes.voice.activity(in: window.id) == nil, "a second click stops it")
    }

    @Test func aRecordingIsNotLostWhenItsNoteGoes() async throws {
        let studio = Studio()
        desk.notes.voice.system = studio.system
        let closed = try desk.note()
        await desk.notes.voice.record(in: closed.id)
        closed.closeNote(nil)
        #expect(desk.store.body(of: closed.id).attachments.count == 1)
        #expect(desk.store[closed.id]?.isOpen == false && desk.store[closed.id]?.deleted == nil)

        let locked = try desk.note()
        await desk.notes.voice.record(in: locked.id)
        locked.toggleLocked(nil)
        #expect(desk.store.body(of: locked.id).attachments.count == 1)

        let fromLibrary = try desk.note("Họp")
        await desk.notes.voice.record(in: fromLibrary.id)
        desk.store.delete(fromLibrary.id)
        #expect(desk.store.body(of: fromLibrary.id).attachments.count == 1)
        #expect(studio.runs.map(\.isStopped) == [true, true, true])
    }

    @Test func aRecordingGoesOnTheEmptyLastLine() async throws {
        let studio = Studio(), window = try desk.note("Họp\n")
        desk.notes.voice.system = studio.system
        await desk.notes.voice.record(in: window.id)
        desk.store.delete(window.id)
        let body = desk.store.body(of: window.id)
        #expect(body.string.hasPrefix("Họp\nRecording "), "no empty line between them")
        #expect(body.attachments.count == 1)
    }

    /// Nobody pressed a key, so nothing may be replaced: closing also clears Undo.
    @Test func aRecordingNeverReplacesTheSelection() async throws {
        let studio = Studio(), window = try desk.note("Chữ quan trọng")
        desk.notes.voice.system = studio.system
        await desk.notes.voice.record(in: window.id)
        window.textView.selectAll(nil)
        window.closeNote(nil)
        let body = desk.store.body(of: window.id)
        #expect(body.string.hasPrefix("Chữ quan trọng") && body.attachments.count == 1)
    }

    @Test func anEmptyNoteDeletedInTheLibraryKeepsItsRecording() async throws {
        let studio = Studio(), window = try desk.note()
        desk.notes.voice.system = studio.system
        let library = LibraryWindowController(notes: desk.notes)
        library.activate()
        await desk.notes.voice.record(in: window.id)
        library.grid.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
        #expect(library.selectedIDs == [window.id])
        library.deleteSelection(nil)
        #expect(desk.store.deletedNotes.map(\.id) == [window.id])
        #expect(desk.store.body(of: window.id).attachments.count == 1)
    }

    @Test func aRecordingOutlivesANoteThatIsGone() async throws {
        let studio = Studio(), window = try desk.note()
        desk.notes.voice.system = studio.system
        await desk.notes.voice.record(in: window.id)
        desk.store.delete(window.id)
        #expect(desk.store.notes.map { desk.store.body(of: $0.id).attachments.count } == [1])
    }

    @Test func aRecordingThatCannotBeStoredStaysAndIsShown() async throws {
        let studio = Studio(), window = try desk.note("Họp")
        desk.notes.voice.system = studio.system
        await desk.notes.voice.record(in: window.id)
        let folder = desk.home.appendingPathComponent("attachments")
        try? FileManager.default.removeItem(at: folder)
        try Data().write(to: folder)
        window.stopVoice(nil)
        #expect(studio.unsaved == studio.runs.compactMap(\.file) && studio.unsaved.count == 1)
        for file in studio.unsaved {
            #expect(FileManager.default.fileExists(atPath: file.path))
            try FileManager.default.removeItem(at: file)
        }
        #expect(desk.store.body(of: window.id) == RichText("Họp"))
    }

    /// Only text is kept in memory and saved later. Somebody who believes that of a picture may throw the original away.
    @Test func whatCannotBeStoredIsNotPromisedForLater() throws {
        let window = try desk.note("Họp")
        let document = try pdf(), picture = desk.home.appendingPathComponent("ảnh.png")
        try samplePNG(width: 40, height: 30).write(to: picture)
        var told: [(title: String, text: String)] = []
        desk.store.onError = {
            let failure = StoreAlerts.failure($0)
            told.append((failure.title, failure.text))
            #expect(!(failure.cause is NoteStore.AttachmentError), "the alert shows what the system said")
        }
        let folder = desk.home.appendingPathComponent("attachments")
        try? FileManager.default.removeItem(at: folder)
        try Data().write(to: folder)

        window.textView.insert(files: [document])
        window.textView.insert(files: [picture])
        #expect(PicturePanel.use(picture, for: window.id, in: desk.store))

        #expect(told.map(\.title) == Array(repeating: "The image or file could not be added", count: 3))
        #expect(!told.contains { $0.text.contains("kept in memory") })
        #expect(desk.store.body(of: window.id) == RichText("Họp") && desk.store[window.id]?.picture == nil)
    }

    @Test func aRecorderThatStopsByItselfEndsTheStrip() async throws {
        let studio = Studio(), window = try desk.note()
        desk.notes.voice.system = studio.system
        await desk.notes.voice.record(in: window.id)
        studio.ended?()
        #expect(window.noteView.footer == nil)
        #expect(desk.store.body(of: window.id).attachments.count == 1)
    }

    @Test func aLinkToAnAppIsNoPDF() throws {
        let app = desk.home.appendingPathComponent("Máy tính.app"), link = desk.home.appendingPathComponent("x.pdf")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: app)
        #expect(try desk.store.addFile(link) == nil)
        let good = desk.home.appendingPathComponent("y.pdf")
        try FileManager.default.createSymbolicLink(at: good, withDestinationURL: pdf())
        let copy = desk.store.imageURL(try #require(try desk.store.addFile(good)))
        #expect(try copy.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false)
    }

    /// "Your notes cannot be saved" would be a false alarm.
    @Test func aMacWithoutMicrophoneSaysSo() async throws {
        let studio = Studio(), window = try desk.note("Họp")
        studio.isBroken = true
        desk.notes.voice.system = studio.system
        var alarms = 0
        desk.store.onError = { _ in alarms += 1 }
        await desk.notes.voice.record(in: window.id)
        #expect(studio.failed == 1 && alarms == 0)
        #expect(window.noteView.footer == nil)
        #expect(desk.store.body(of: window.id) == RichText("Họp"))
    }

    @Test func withoutPermissionNothingIsRecorded() async throws {
        let studio = Studio(), window = try desk.note()
        studio.isAllowed = false
        desk.notes.voice.system = studio.system
        await desk.notes.voice.record(in: window.id)
        #expect(studio.denied == 1 && studio.runs.isEmpty)
        #expect(window.noteView.footer == nil)
    }

    // MARK: Sharing

    @Test func sharedFilesHaveTheirTitles() throws {
        let window = try desk.note()
        window.textView.insert(files: [try pdf("a.PDF"), try pdf("b.pdf")])
        let files = SharedFile.copies(of: desk.store.body(of: window.id), from: desk.store.imageURL)
        #expect(files.map(\.lastPathComponent) == ["a.pdf", "b.pdf"])
        #expect(try files.map { try Data(contentsOf: $0) } == Array(repeating: Data("%PDF-1.4".utf8), count: 2))
        SharedFile.clear()
    }

    @Test func aSharedPDFHasTheNameOfTheNote() throws {
        let file = try SharedFile.write(Data("%PDF".utf8), title: "Chợ 20/11")
        #expect(file.lastPathComponent == "Chợ 20-11.pdf")
        #expect(try SharedFile.write(Data(), title: "").lastPathComponent == "Note.pdf")
        #expect(!FileManager.default.fileExists(atPath: file.path), "the last one is gone")
        SharedFile.clear()
    }
}
