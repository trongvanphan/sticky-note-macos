import AppKit
import PDFKit
import StickyCore
import Testing
@testable import StickyApp

/// F-26. Serialized, because AppKit has one current print operation.
@MainActor @Suite(.serialized) struct PrintTests {
    nonisolated static let a4 = NSSize(width: 595, height: 842), letter = NSSize(width: 612, height: 792)

    private func info(_ paper: NSSize) -> NSPrintInfo {
        let info = NSPrintInfo()
        info.paperSize = paper
        return info
    }
    private func pdf(_ body: RichText, _ note: Note = Note(), paper: NSSize = a4, images: URL = URL(fileURLWithPath: "/")) throws -> PDFDocument {
        let printer = NotePrinter(note: note, body: body, title: "Đi chợ", design: .system) { images.appendingPathComponent($0) }
        return try #require(PDFDocument(data: try printer.pdf(info(paper))))
    }
    private func words(_ document: PDFDocument) -> String {
        (document.string ?? "").precomposedStringWithCanonicalMapping
    }
    /// Darkness of each row of a page, one per point from the top: the darkest pixel, 0 for white.
    private func rows(_ page: PDFPage) throws -> [CGFloat] {
        let size = page.bounds(for: .mediaBox).size
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = size
        let context = try #require(NSGraphicsContext(bitmapImageRep: bitmap)).cgContext
        context.setFillColor(.white)
        context.fill(CGRect(origin: .zero, size: size))
        page.draw(with: .mediaBox, to: context)
        context.flush()
        let data = try #require(bitmap.bitmapData)
        return (0..<bitmap.pixelsHigh).map { y in
            var darkest: UInt8 = 255
            for x in 0..<bitmap.pixelsWide { darkest = min(darkest, data[y * bitmap.bytesPerRow + x * 4 + 1]) }
            return 1 - CGFloat(darkest) / 255
        }
    }

    @Test(arguments: [a4, letter], [11.0, 14, 17, 28]) func aLongNoteFillsPagesWithWholeLines(paper: NSSize, size: Double) throws {
        let lines = (1...130).map { ($0 % 2 == 0 ? "☐ " : "") + String(format: "Dòng số %03d hết", $0) }
        let document = try pdf(RichText(lines.joined(separator: "\n")), Note(fontSize: size), paper: paper)
        let text = words(document)
        for number in 1...130 {
            #expect(text.components(separatedBy: String(format: "số %03d hết", number)).count == 2, "line \(number)")
        }
        #expect(document.pageCount >= 3)
        for index in 0..<document.pageCount {
            let page = try #require(document.page(at: index))
            #expect(page.bounds(for: .mediaBox).size == paper)
            let rows = try rows(page)
            let ink = rows.indices.filter { rows[$0] > 0.2 }
            // A line cut in half would reach the edge of the printed area exactly.
            #expect(CGFloat(try #require(ink.first)) > NotePrinter.margin)
            #expect(CGFloat(try #require(ink.last) + 1) < paper.height - NotePrinter.margin)
        }
    }

    @Test func theNoteIsDarkInkOnWhiteWhateverItsPaper() throws {
        let document = try pdf(RichText("Mua gạo"), Note(paper: .graphite, isTranslucent: true, picture: "a.png"))
        #expect(document.pageCount == 1)
        #expect(words(document).trimmingCharacters(in: .whitespacesAndNewlines) == "Mua gạo")
        let rows = try rows(try #require(document.page(at: 0)))
        #expect(rows.last == 0 && rows.first == 0)
        #expect(try #require(rows.max()) > 0.8)
    }

    @Test func checkboxesAndImagesAreDrawnAndAPictureFitsItsPage() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("StickyPrint-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // Higher than a page at its own size.
        try samplePNG(width: 400, height: 1500).write(to: folder.appendingPathComponent("a.png"))
        let picture = RichText("\u{FFFC}\nhết", spans: [.init(range: NSRange(location: 0, length: 1), image: "a.png")])
        let document = try pdf(picture, images: folder)
        #expect(document.pageCount <= 2)
        let first = try rows(try #require(document.page(at: 0)))
        let ink = first.indices.filter { first[$0] > 0.2 }
        #expect(ink.count > 500)
        #expect(CGFloat(try #require(ink.last)) < Self.a4.height - NotePrinter.margin)
        #expect(words(document).contains("hết"))

        let box = try rows(try #require(try pdf(RichText("☐ ")).page(at: 0)))
        #expect(box.contains { $0 > 0.4 })
    }

    @Test func theJobIsNamedAfterTheNote() throws {
        let desk = try TestDesk()
        let window = try desk.note("☐ Đi chợ\ngạo")
        let printer = window.printer
        #expect(printer.operation(info(Self.a4)).jobTitle == "Đi chợ")
        #expect(NotePrinter.fileName("a/b: c") == "a-b- c")
        #expect(NotePrinter.fileName(String(repeating: "👩‍👩‍👧‍👦", count: 80)).utf8.count <= 200)
    }

    /// The print window can change the paper after the text was laid out.
    @Test func anotherPaperLaysTheTextOutAgain() throws {
        let line = String(repeating: "chữ ", count: 60)
        let printer = NotePrinter(note: Note(), body: RichText(line), title: "x", design: .system) { URL(fileURLWithPath: $0) }
        let small = try #require(PDFDocument(data: try printer.pdf(info(NSSize(width: 300, height: 400)))))
        let large = try #require(PDFDocument(data: try printer.pdf(info(NSSize(width: 842, height: 595)))))
        func lines(_ document: PDFDocument) -> Int { words(document).split(separator: "\n").count }
        #expect(lines(small) > lines(large) * 2)
    }
}
