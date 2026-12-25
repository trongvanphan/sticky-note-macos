import AppKit
import CoreImage
import StickyApp
import StickyCore

/// Composes notes on a wallpaper, as the window server would. Origin top left, in points.
@MainActor
final class Scene {
    private let folder: URL
    private var bitmap = NSBitmapImageRep()
    private var size = CGSize.zero
    private(set) var isDark = false

    init(folder: URL) { self.folder = folder }

    func save(_ name: String, size: CGSize, dark: Bool, _ content: (Scene) -> Void) {
        self.size = size
        isDark = dark
        bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            .retagging(with: .sRGB)!
        bitmap.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        Wallpaper.draw(in: CGRect(origin: .zero, size: size), dark: dark)
        content(self)
        NSGraphicsContext.restoreGraphicsState()
        let file = folder.appendingPathComponent(name + ".png")
        do {
            try bitmap.representation(using: .png, properties: [:])!.write(to: file)
            print(file.path)
        } catch {
            print("\(file.path): \(error.localizedDescription)")
            exit(1)
        }
    }

    func draw(_ sample: Sample, at point: CGPoint, showsControls: Bool = false, isActive: Bool = false) {
        guard let picture = NotePictures.note(
            sample.note, body: sample.body, dark: isDark, showsControls: showsControls, design: sample.design)
        else { return }
        let frame = CGRect(x: point.x, y: size.height - point.y - picture.size.height,
                           width: picture.size.width, height: picture.size.height)
        guard let context = NSGraphicsContext.current?.cgContext, let image = picture.cgImage else { return }
        let shape = CGPath(roundedRect: frame, cornerWidth: 12, cornerHeight: 12, transform: nil)

        // The system's window shadow: a wide soft one and a thin dark one at the edge, only outside the window.
        for (blur, offset, alpha) in [(isActive ? 34.0 : 22.0, isActive ? 14.0 : 8.0, isActive ? 0.34 : 0.26), (3.0, 1.0, 0.14)] {
            context.saveGState()
            context.addRect(CGRect(origin: .zero, size: size))
            context.addPath(shape)
            context.clip(using: .evenOdd)
            // Shadow sizes are in pixels, whatever the scale of the context.
            context.setShadow(offset: CGSize(width: 0, height: -offset * 2), blur: blur * 2,
                              color: NSColor.black.withAlphaComponent(alpha).cgColor)
            context.addPath(shape)
            context.setFillColor(NSColor.black.cgColor)
            context.fillPath()
            context.restoreGState()
        }
        if sample.isTranslucent { drawGlass(behind: frame, shape: shape, in: context) }
        context.draw(image, in: frame)
    }

    /// Stands in for the blur that the window server draws behind a translucent note.
    private func drawGlass(behind frame: CGRect, shape: CGPath, in context: CGContext) {
        context.flush()
        guard let behind = bitmap.cgImage else { return }
        let pixels = CGRect(x: frame.minX * 2, y: frame.minY * 2, width: frame.width * 2, height: frame.height * 2)
        let blurred = CIImage(cgImage: behind).clampedToExtent().applyingGaussianBlur(sigma: 44)
        guard let glass = CIContext().createCGImage(blurred, from: pixels) else { return }
        context.saveGState()
        context.addPath(shape)
        context.clip()
        context.draw(glass, in: frame)
        context.setFillColor(NSColor(white: isDark ? 0.12 : 0.96, alpha: 0.35).cgColor)
        context.fill(frame)
        context.restoreGState()
    }
}
