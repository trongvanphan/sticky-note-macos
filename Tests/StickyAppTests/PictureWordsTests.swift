import AppKit
import StickyCore
import Testing
@testable import StickyApp

/// F-55. What reads pictures is `sticky`; here a pretend one answers.
@MainActor @Suite struct PictureWordsTests {
    let desk: TestDesk
    init() throws { desk = try TestDesk() }

    /// Says what the pictures are read as, and stops at a text of nil.
    @MainActor private final class Reader {
        var texts: [String: String?] = [:]
        var asked: [[String]] = []
        var isThere = true
        /// Holds the answer back.
        var gate: CheckedContinuation<Void, Never>?
        var waits = false

        func read(_ files: [URL], each: (Int, String) -> Void) async -> Bool {
            asked.append(files.map(\.lastPathComponent))
            guard isThere else { return false }
            if waits { await withCheckedContinuation { gate = $0 } }
            for (index, file) in files.enumerated() {
                guard let text = texts[file.lastPathComponent] ?? "" else { return true }
                each(index, text)
            }
            return true
        }
    }
    private func picture(_ words: String) throws -> (id: UUID, name: String) {
        let name = try desk.store.addImage(samplePNG(width: 200, height: 100))
        let text = RichText(words + "\n\u{FFFC}", spans: [.init(range: NSRange(location: words.utf16.count + 1, length: 1), image: name)])
        let id = try desk.note().id
        desk.store.setBody(text, of: id)
        return (id, name)
    }
    private func settle(_ isDone: () -> Bool) async {
        for _ in 0..<10_000 where !isDone() { try? await Task.sleep(for: .milliseconds(1)) }
    }

    @Test func theLibraryFindsWordsInPictures() async throws {
        let reader = Reader(), pictures = desk.notes.pictures
        pictures.read = reader.read
        let bill = try picture("Hóa đơn"), other = try picture("Biển")
        reader.texts = [bill.name: "CÔNG TY ĐIỆN LỰC\nTổng 512.000", other.name: ""]
        let library = LibraryWindowController(notes: desk.notes)
        library.activate()
        #expect(reader.asked.isEmpty, "nothing is read before somebody looks for something")
        reader.waits = true
        library.search("dien luc")
        #expect(library.ids.isEmpty)
        #expect(library.window?.subtitle == "0 notes · Reading pictures…")
        await settle { reader.gate != nil }
        reader.gate?.resume()
        await settle { !pictures.isReading }
        #expect(library.ids == [bill.id] && library.window?.subtitle == "1 note")
        // One word in the text and one in the picture.
        library.search("hoa don 512")
        #expect(library.ids == [bill.id])
        #expect(reader.asked == [[bill.name, other.name].sorted()], "each picture once")
    }

    @Test func aPictureThatCannotBeReadDoesNotStopTheOthers() async throws {
        let reader = Reader(), pictures = desk.notes.pictures
        pictures.read = reader.read
        let names = try ["a", "b", "c"].map { try picture($0).name }.sorted()
        reader.texts = [names[0]: nil, names[1]: "hai", names[2]: "ba"]
        pictures.readAll()
        await settle { !pictures.isReading }
        #expect(reader.asked == [names, Array(names.dropFirst())] && desk.store.unreadImages.isEmpty)
        #expect(desk.store.search("ba").count == 1)
    }

    @Test func aCommandThatNeverAnswersIsGivenUp() async throws {
        let reader = Reader(), pictures = desk.notes.pictures
        pictures.read = reader.read
        for text in ["a", "b", "c", "d"] { reader.texts[try picture(text).name] = .some(nil) }
        pictures.readAll()
        await settle { !pictures.isReading }
        pictures.readAll()
        #expect(reader.asked.count == 2 && !pictures.isReading)
    }

    @Test func nothingIsReadBehindAClosedLibrary() async throws {
        let reader = Reader(), pictures = desk.notes.pictures
        pictures.read = reader.read
        for number in 0..<70 { _ = try picture("\(number)") }
        let library = LibraryWindowController(notes: desk.notes)
        library.activate()
        reader.waits = true
        for close in [{ library.search("") }, { library.windowWillClose(Notification(name: NSWindow.willCloseNotification)) }] {
            reader.gate = nil
            let before = reader.asked.count
            library.search("a")
            await settle { reader.gate != nil }
            close()
            #expect(!pictures.isReading)
            reader.gate?.resume()
            try await Task.sleep(for: .milliseconds(20))
            #expect(reader.asked.count == before + 1, "30 at a time, and no more")
        }
        // The word is still in the field when the window opens again.
        reader.gate = nil
        library.activate()
        await settle { reader.gate != nil }
        #expect(pictures.isReading)
        pictures.stopReading()
        reader.gate?.resume()
    }

    @Test func whatIsCopiedGoesWithItsNote() async throws {
        let reader = Reader(), pictures = desk.notes.pictures
        pictures.read = reader.read
        pictures.pasteboard = NSPasteboard.withUniqueName()
        defer { pictures.pasteboard.releaseGlobally() }
        pictures.pasteboard.setString("khác", forType: .string)
        let (id, name) = try picture("Hóa đơn")
        reader.texts = [name: "512.000"]
        reader.waits = true
        pictures.copyText(of: name, in: id)
        await settle { reader.gate != nil }
        desk.store.delete(id)
        #expect(pictures.copy(in: id) == nil)
        reader.gate?.resume()
        try await Task.sleep(for: .milliseconds(20))
        #expect(pictures.pasteboard.string(forType: .string) == "khác")
    }

    /// With real programs in the place of `sticky`.
    @Test(.timeLimit(.minutes(5))) func cancellingEndsTheProgramAtOnce() async throws {
        func script(_ name: String, _ text: String) throws -> URL {
            let file = desk.home.appendingPathComponent(name)
            try Data(("#!/bin/sh\n" + text).utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
            return file
        }
        let mark = desk.home.appendingPathComponent("mark")
        let slow = try script("slow", "echo $$ > '\(mark.path)'\nexec sleep 600\n"), quick = try script("quick", "echo .YQ==\necho .\necho .Yg==\n")
        let files = ["1", "2", "3"].map { desk.home.appendingPathComponent($0) }
        let task = Task { await readPictures(files, with: slow) { _, _ in } }
        await settle { (try? String(contentsOf: mark, encoding: .utf8))?.hasSuffix("\n") == true }
        let pid = try #require(pid_t(String(contentsOf: mark, encoding: .utf8).trimmingCharacters(in: .newlines)))
        // Another picture does not wait for that one.
        var texts: [String] = []
        #expect(await readPictures(files, with: quick) { texts.append("\($0)\($1)") })
        #expect(texts == ["0a", "1", "2b"])
        task.cancel()
        _ = await task.value
        await settle { kill(pid, 0) != 0 }
        // It would sleep for ten minutes. No clock here: the machine of CI may be slow.
        #expect(kill(pid, 0) != 0)
        #expect(await !readPictures(files, with: desk.home.appendingPathComponent("none")) { _, _ in })

        // No file stays open, however it ends.
        func openFiles() throws -> Int { try FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count }
        let before = try openFiles()
        for _ in 0..<20 {
            #expect(await readPictures(files, with: quick) { _, _ in })
            let task = Task { await readPictures(files, with: slow) { _, _ in } }
            try await Task.sleep(for: .milliseconds(5))
            task.cancel()
            _ = await task.value
        }
        // Other tests in this process open files as well, but not forty.
        await settle { (try? openFiles()).map { $0 < before + 15 } ?? false }
        #expect(try openFiles() < before + 15)
    }

    @Test func withoutTheCommandItIsAskedOnce() async throws {
        let reader = Reader(), pictures = desk.notes.pictures
        pictures.read = reader.read
        reader.isThere = false
        _ = try picture("a")
        pictures.readAll()
        await settle { !pictures.isReading }
        pictures.readAll()
        #expect(reader.asked.count == 1 && !pictures.isReading)
    }

    @Test func theTextOfAPictureIsCopied() async throws {
        let reader = Reader(), pictures = desk.notes.pictures
        pictures.read = reader.read
        pictures.pasteboard = NSPasteboard.withUniqueName()
        pictures.rest = .milliseconds(20)
        defer { pictures.pasteboard.releaseGlobally() }
        pictures.pasteboard.setString("trước", forType: .string)
        let (id, name) = try picture("Hóa đơn"), window = try desk.window(id)
        var bar: PictureBar? { window.noteView.footer as? PictureBar }
        reader.texts = [name: "Tổng 512.000"]
        reader.waits = true
        let item = NSMenuItem()
        item.representedObject = name

        window.copyPictureText(item)
        #expect(bar?.text == "Reading the picture…" && bar?.button.title == "Cancel")
        await settle { reader.gate != nil }
        window.dismissPictureCopy(nil)
        #expect(bar == nil)
        reader.gate?.resume()
        await settle { desk.store.unreadImages.isEmpty }
        #expect(pictures.pasteboard.string(forType: .string) == "trước", "cancelled")

        // It is known now, so nobody is asked again.
        window.copyPictureText(item)
        await settle { pictures.pasteboard.string(forType: .string) != "trước" }
        #expect(pictures.pasteboard.string(forType: .string) == "Tổng 512.000" && bar?.text == "Text copied")
        #expect(reader.asked.count == 1)
        await settle { bar == nil }
        #expect(bar == nil)
    }

    @Test func aPictureWithoutTextLeavesTheClipboardAlone() async throws {
        let reader = Reader(), pictures = desk.notes.pictures
        pictures.read = reader.read
        pictures.pasteboard = NSPasteboard.withUniqueName()
        defer { pictures.pasteboard.releaseGlobally() }
        pictures.pasteboard.setString("trước", forType: .string)
        let (id, name) = try picture("Biển")
        pictures.copyText(of: name, in: id)
        await settle { pictures.copy(in: id) == .nothing }
        #expect((try desk.window(id).noteView.footer as? PictureBar)?.text == "No text found")
        #expect(pictures.pasteboard.string(forType: .string) == "trước")
        pictures.dismiss(id)
    }

    @Test func aPictureNobodyCanReadIsNotCalledEmpty() async throws {
        let reader = Reader(), pictures = desk.notes.pictures
        pictures.read = reader.read
        reader.isThere = false
        let (id, name) = try picture("Hóa đơn")
        pictures.copyText(of: name, in: id)
        await settle { pictures.copy(in: id) == .failed }
        #expect((try desk.window(id).noteView.footer as? PictureBar)?.text == "This picture cannot be read")
        pictures.dismiss(id)

        // Sync has not brought it yet: it is read when it is there.
        reader.isThere = true
        let file = desk.store.imageURL(name), away = file.appendingPathExtension("away")
        try FileManager.default.moveItem(at: file, to: away)
        pictures.copyText(of: name, in: id)
        await settle { pictures.copy(in: id) == .failed }
        #expect(pictures.copy(in: id) == .failed && reader.asked.count == 1 && desk.store.unreadImages == [name])
        pictures.dismiss(id)
    }

    @Test func aPictureThatComesDuringASearchIsReadToo() async throws {
        let reader = Reader(), pictures = desk.notes.pictures
        pictures.read = reader.read
        let library = LibraryWindowController(notes: desk.notes)
        library.activate()
        library.search("dien luc")
        let bill = try picture("Hóa đơn")
        await settle { !pictures.isReading }
        #expect(reader.asked == [[bill.name]])
        let late = try picture("Phiếu")
        await settle { !pictures.isReading }
        #expect(reader.asked == [[bill.name], [late.name]])
        library.search("")

        // Sync brings the note first, and its picture later.
        let missing = try picture("Vé").name, there = desk.store.imageURL(missing), away = there.appendingPathExtension("away")
        try FileManager.default.moveItem(at: there, to: away)
        library.search("ha noi")
        await settle { !pictures.isReading }
        #expect(reader.asked.count == 2 && desk.store.unreadImages == [missing])
        try FileManager.default.moveItem(at: away, to: there)
        reader.texts = [missing: "Hà Nội"]
        library.search("ha noi 1")
        library.search("ha noi")
        await settle { !pictures.isReading }
        #expect(library.ids.count == 1 && desk.store.unreadImages.isEmpty)
    }

    @Test func theMenuOfAPictureOffersItsText() throws {
        let (id, name) = try picture("Hóa đơn"), window = try desk.window(id), view = window.textView
        view.layoutManager?.ensureLayout(for: try #require(view.textContainer))
        func item(_ point: NSPoint) throws -> NSMenuItem? {
            try #require(view.menu(for: rightClick(view, at: point))).items.first { $0.title == "Copy Text from Picture" }
        }
        let place = try #require(view.layoutManager).boundingRect(forGlyphRange: NSRange(location: 8, length: 1), in: try #require(view.textContainer))
            .offsetBy(dx: view.textContainerOrigin.x, dy: view.textContainerOrigin.y)
        #expect(try item(NSPoint(x: place.midX, y: place.midY))?.representedObject as? String == name)
        #expect(try item(NSPoint(x: place.midX, y: place.minY - 6)) == nil, "on the words")
    }

    private func rightClick(_ view: NSView, at point: NSPoint) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: .rightMouseDown, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0,
            windowNumber: view.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }
}
