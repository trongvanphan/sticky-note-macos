import AppKit
import StickyCore
import Testing
@testable import StickyApp

/// F-55. What reads pictures is `sticky`; here a pretend one answers.
@MainActor @Suite struct PictureWordsTests {
    let desk: TestDesk
    init() throws { desk = try TestDesk() }

    /// Says what the pictures are read as, and stops at a text of nil.
    private final class Reader {
        var texts: [String: String?] = [:]
        var asked: [[String]] = []
        var isThere = true
        /// Holds the answer back.
        var gate: CheckedContinuation<Void, Never>?
        var waits = false

        @MainActor func read(_ files: [URL], each: (Int, String) -> Void) async -> Bool {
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
        for _ in 0..<2000 where !isDone() { try? await Task.sleep(for: .milliseconds(1)) }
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
