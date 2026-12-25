import AppKit
import CoreImage
import StickyApp
import StickyCore

/// Composes notes on a wallpaper, as the window server would. Origin top left, in points.
@MainActor
final class Scene {
    private let folder: URL
    private var context: CGContext!
    private var size = CGSize.zero
    private(set) var isDark = false

    init(folder: URL) { self.folder = folder }

    func save(_ name: String, size: CGSize, dark: Bool, _ content: (Scene) -> Void) {
        self.size = size
        isDark = dark
        context = CGContext(
            data: nil, width: Int(size.width * 2), height: Int(size.height * 2), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context.scaleBy(x: 2, y: 2)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        Wallpaper.draw(in: CGRect(origin: .zero, size: size), dark: dark)
        content(self)
        NSGraphicsContext.restoreGraphicsState()
        let file = folder.appendingPathComponent(name + ".png")
        do {
            let bitmap = NSBitmapImageRep(cgImage: context.makeImage()!)
            bitmap.size = size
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
        draw(picture, at: point, isTranslucent: sample.isTranslucent, isActive: isActive)
    }

    func draw(_ picture: NSBitmapImageRep, at point: CGPoint, isTranslucent: Bool = false, isActive: Bool = false) {
        let frame = CGRect(x: point.x, y: size.height - point.y - picture.size.height,
                           width: picture.size.width, height: picture.size.height)
        guard let image = picture.cgImage else { return }
        let shape = CGPath(roundedRect: frame, cornerWidth: 12, cornerHeight: 12, transform: nil)

        // The system's window shadow: a wide soft one and a thin dark one at the edge, only outside the window.
        for (blur, offset, alpha) in [(isActive ? 34.0 : 22.0, isActive ? 14.0 : 8.0, isActive ? 0.34 : 0.26), (3.0, 1.0, 0.14)] {
            context.saveGState()
            if isTranslucent {
                context.addRect(CGRect(origin: .zero, size: size))
                context.addPath(shape)
                context.clip(using: .evenOdd)
            }
            // Shadow sizes are in pixels, whatever the scale of the context. The shape that casts it is outside the picture.
            let away = size.width + 100
            context.setShadow(offset: CGSize(width: away * 2, height: -offset * 2), blur: blur * 2,
                              color: NSColor.black.withAlphaComponent(alpha).cgColor)
            context.addPath(CGPath(roundedRect: frame.offsetBy(dx: -away, dy: 0), cornerWidth: 12, cornerHeight: 12, transform: nil))
            context.setFillColor(NSColor.black.cgColor)
            context.fillPath()
            context.restoreGState()
        }
        if isTranslucent { drawGlass(behind: frame, shape: shape) }
        context.draw(image, in: frame)
    }

    /// Stands in for the blur that the window server draws behind a translucent note.
    private func drawGlass(behind frame: CGRect, shape: CGPath) {
        guard let behind = context.makeImage() else { return }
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
