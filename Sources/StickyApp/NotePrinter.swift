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

    // MARK: Panels

    func askAndPrint() {
        NSApp.activate(ignoringOtherApps: true)
        operation().run()
        Activation.shared.giveBack()
    }

    func askAndExport() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = Self.fileName(title)
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            defer { Activation.shared.giveBack(closing: panel) }
            guard response == .OK, let file = panel.url else { return }
            do { try pdf().write(to: file, options: .atomic) } catch { Self.explain(error) }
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
