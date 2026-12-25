import AppKit
import ImageIO
import UniformTypeIdentifiers

/// An image in the text: a file name in the notes folder, drawn never wider than the note.
final class ImageAttachment: NSTextAttachment {
    let name: String

    @MainActor init(name: String, url: URL) {
        self.name = name
        super.init(data: nil, ofType: nil)
        attachmentCell = ImageCell(url: url)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    @MainActor var url: URL? { (attachmentCell as? ImageCell)?.url }
}

final class ImageCell: NSTextAttachmentCell {
    let url: URL
    /// In points; read from the file's header without decoding it.
    private let natural: NSSize?
    /// For pages, which are not endless as a note is. AppKit asks for the frame without promising the main thread; this is
    /// set before the only layout that reads another value.
    nonisolated(unsafe) var maximumHeight = CGFloat.greatestFiniteMagnitude
    /// Decoded at the size it is shown, not at the size it is stored.
    private var picture: (image: CGImage, width: CGFloat)?

    init(url: URL) {
        self.url = url
        natural = ImageFile.size(of: url)
        super.init(imageCell: nil)
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    override func cellFrame(
        for container: NSTextContainer, proposedLineFragment line: NSRect, glyphPosition: NSPoint, characterIndex: Int
    ) -> NSRect {
        let size = natural ?? NSSize(width: 120, height: 72)
        let room = max(16, line.width - glyphPosition.x)
        let scale = min(1, room / max(size.width, 1), maximumHeight / max(size.height, 1))
        return NSRect(x: 0, y: 0, width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    override func cellBaselineOffset() -> NSPoint { .zero }

    override func draw(withFrame frame: NSRect, in view: NSView?) {
        guard frame.width > 0, frame.height > 0 else { return }
        let ink = (view as? NoteTextView)?.look.secondaryInk ?? .secondaryLabelColor
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let shape = NSBezierPath(roundedRect: frame, xRadius: 6, yRadius: 6)
        let scale = view?.window?.backingScaleFactor ?? 2
        if picture == nil || picture!.width < frame.width {
            picture = ImageFile.thumbnail(of: url, side: max(frame.width, frame.height) * scale).map { ($0, frame.width) }
        }
        if let picture {
            shape.addClip()
            let image = NSImage(cgImage: picture.image, size: frame.size)
            image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        } else {
            ink.withAlphaComponent(0.12).setFill()
            shape.fill()
            let symbol = NSImage(systemSymbolName: "photo", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 18, weight: .regular).applying(.init(paletteColors: [ink])))
            if let symbol {
                symbol.draw(in: NSRect(x: frame.midX - symbol.size.width / 2, y: frame.midY - symbol.size.height / 2,
                                       width: symbol.size.width, height: symbol.size.height))
            }
        }
    }
}

enum ImageFile {
    static func size(of url: URL) -> NSSize? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return size(of: source)
    }

    private static func size(of source: CGImageSource) -> NSSize? {
        guard let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              var width = info[kCGImagePropertyPixelWidth] as? CGFloat, var height = info[kCGImagePropertyPixelHeight] as? CGFloat,
              width > 0, height > 0 else { return nil }
        // Screenshots of a Retina display say 144 dpi: they are shown at the size they had on screen.
        let dpi = max(72, info[kCGImagePropertyDPIWidth] as? CGFloat ?? 72)
        if let turn = info[kCGImagePropertyOrientation] as? Int, turn >= 5 { swap(&width, &height) }
        return NSSize(width: (width * 72 / dpi).rounded(), height: (height * 72 / dpi).rounded())
    }

    static func thumbnail(of url: URL, side: CGFloat) -> CGImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { thumbnail($0, side: Int(side.rounded(.up))) }
    }

    private static func thumbnail(_ source: CGImageSource, side: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ] as CFDictionary)
    }

    /// Any image as PNG, at most `Metrics.maximumImageSide` pixels on its longer side. `nil` if it is not an image.
    static func png(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let size = size(of: source),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int, let height = info[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        let longer = max(width, height)
        let isSmall = longer <= Metrics.maximumImageSide
        let upright = (info[kCGImagePropertyOrientation] as? Int ?? 1) == 1
        if isSmall, upright, CGImageSourceGetType(source) as String? == UTType.png.identifier { return data }
        guard let image = thumbnail(source, side: min(longer, Metrics.maximumImageSide)) else { return nil }
        let result = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(result, UTType.png.identifier as CFString, 1, nil) else { return nil }
        let dpi = 72 * CGFloat(max(image.width, image.height)) / max(size.width, size.height, 1)
        CGImageDestinationAddImage(target, image, [kCGImagePropertyDPIWidth: max(72, dpi), kCGImagePropertyDPIHeight: max(72, dpi)] as CFDictionary)
        return CGImageDestinationFinalize(target) ? result as Data : nil
    }
}
