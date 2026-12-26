import AppKit
import StickyCore
import UniformTypeIdentifiers

/// A note on paper (F-26): its text, checkboxes and images with dark ink on white, over as many pages as it needs.
@MainActor
struct NotePrinter {
    /// Two centimetres, on every side and every paper.
    static let margin: CGFloat = 57

    let title: String
    private let view: PrintedNote

    init(note: Note, body: RichText, title: String, design: TextDesign, imageURL: @escaping (String) -> URL) {
        self.title = title
        view = PrintedNote(look: NoteLook(isPrinted: true, design: design, fontSize: note.fontSize), imageURL: imageURL, addImage: { _ in nil })
        view.appearance = NSAppearance(named: .aqua)
        view.load(body)
    }

    func operation(_ info: NSPrintInfo = .shared) -> NSPrintOperation {
        // Not the shared one itself: our margins are not for other windows.
        let info = info.copy() as! NSPrintInfo
        info.leftMargin = Self.margin - Metrics.textInset.width
        info.rightMargin = Self.margin - Metrics.textInset.width
        info.topMargin = Self.margin
        info.bottomMargin = Self.margin
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        view.fit(info)
        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.jobTitle = title
        operation.printPanel.options.formUnion([.showsPaperSize, .showsOrientation])
        return operation
    }

    /// The same pages as a PDF, without any window.
    func pdf(_ info: NSPrintInfo = .shared) throws -> Data {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        defer { try? FileManager.default.removeItem(at: file) } // The system empties this folder too.
        let operation = operation(info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        operation.printInfo.jobDisposition = .save
        operation.printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = file
        guard operation.run() else { throw CocoaError(.fileWriteUnknown) }
        return try Data(contentsOf: file)
    }

    /// Several PDFs one after the other, their pages as they are.
    static func joined(_ parts: [Data]) throws -> Data {
        if parts.count == 1 { return parts[0] }
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data), let context = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        for part in parts {
            guard let provider = CGDataProvider(data: part as CFData), let document = CGPDFDocument(provider), document.numberOfPages > 0
            else { throw CocoaError(.fileReadCorruptFile) }
            for number in 1...document.numberOfPages {
                guard let page = document.page(at: number) else { throw CocoaError(.fileReadCorruptFile) }
                var box = page.getBoxRect(.mediaBox)
                context.beginPage(mediaBox: &box)
                context.drawPDFPage(page)
                // Links lie on a page and are not drawn with it.
                for (url, place) in links(of: page) { context.setURL(url as CFURL, for: place) }
                context.endPage()
            }
        }
        context.closePDF()
        return data as Data
    }

    private static func links(of page: CGPDFPage) -> [(URL, CGRect)] {
        var list: CGPDFArrayRef?
        guard let dictionary = page.dictionary, CGPDFDictionaryGetArray(dictionary, "Annots", &list), let list else { return [] }
        return (0..<CGPDFArrayGetCount(list)).compactMap { index in
            var note: CGPDFDictionaryRef?, action: CGPDFDictionaryRef?, address: CGPDFStringRef?, corners: CGPDFArrayRef?
            guard CGPDFArrayGetDictionary(list, index, &note), let note,
                  CGPDFDictionaryGetDictionary(note, "A", &action), let action,
                  CGPDFDictionaryGetString(action, "URI", &address), let address,
                  let url = (CGPDFStringCopyTextString(address) as String?).flatMap({ URL(string: $0) }),
                  CGPDFDictionaryGetArray(note, "Rect", &corners), let corners else { return nil }
            var numbers = [CGFloat](repeating: 0, count: 4)
            for i in 0..<4 { guard CGPDFArrayGetNumber(corners, i, &numbers[i]) else { return nil } }
            return (url, CGRect(x: min(numbers[0], numbers[2]), y: min(numbers[1], numbers[3]),
                                width: abs(numbers[2] - numbers[0]), height: abs(numbers[3] - numbers[1])))
        }
    }

    // MARK: Panels

    func askAndPrint() {
        NSApp.activate(ignoringOtherApps: true)
        operation().run()
        Activation.shared.giveBack()
    }

    func askAndExport(then done: @escaping @MainActor () -> Void) { Self.askAndExport(title, { try pdf() }, then: done) }

    /// Makes the PDF only after the user has chosen a place for it.
    static func askAndExport(_ title: String, _ pdf: @escaping @MainActor () throws -> Data,
                             then done: @escaping @MainActor () -> Void = {}) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = fileName(title)
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            defer {
                Activation.shared.giveBack(closing: panel)
                done()
            }
            guard response == .OK, let file = panel.url else { return }
            do { try pdf().write(to: file, options: .atomic) } catch { explain(error) }
        }
    }

    static func explain(_ error: any Error) {
        let alert = NSAlert()
        alert.messageText = L("The PDF could not be saved")
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }

    /// Without the characters that divide folders, and short enough for the disk, which allows 255 bytes.
    static func fileName(_ title: String) -> String {
        var name = title.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        while name.utf8.count > 200 { name.removeLast() }
        return name
    }
}

/// As wide as the paper leaves room for, also after the user picks another paper in the print window.
private final class PrintedNote: NoteTextView {
    override func knowsPageRange(_ range: NSRangePointer) -> Bool {
        if let info = NSPrintOperation.current?.printInfo { fit(info) }
        return super.knowsPageRange(range)
    }

    func fit(_ info: NSPrintInfo) {
        guard let storage = textStorage, let layoutManager, let textContainer else { return }
        let width = info.paperSize.width - info.leftMargin - info.rightMargin
        let height = info.paperSize.height - info.topMargin - info.bottomMargin
        let all = NSRange(location: 0, length: storage.length)
        storage.enumerateAttribute(.attachment, in: all) { value, _, _ in
            // A picture higher than the page would be cut. The line around it needs a little room too.
            ((value as? NSTextAttachment)?.attachmentCell as? ImageCell)?.maximumHeight = max(16, height - 2 * look.lineHeight)
        }
        setFrameSize(NSSize(width: width, height: 10))
        layoutManager.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil)
        layoutManager.ensureLayout(for: textContainer)
        sizeToFit()
    }
}
