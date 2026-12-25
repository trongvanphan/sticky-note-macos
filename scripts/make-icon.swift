// Draws the app icon and writes Resources/AppIcon.icns. Run it after changing the drawing:
//     swift scripts/make-icon.swift [folder that keeps the PNG files]
// The colours are the papers of Sources/StickyCore/Paper.swift, copied: a script cannot import the package.
import AppKit

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let icns = root.appendingPathComponent("Resources/AppIcon.icns")
let keep = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath: $0) }

func colour(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// A rounded rectangle whose corners start gently, like the system's icon shape and window corners.
func continuousRect(_ rect: CGRect, radius r: CGFloat) -> CGPath {
    let path = CGMutablePath()
    // One corner, as distances from it: along the edge we arrive on, then along the edge we leave on.
    let corners: [(corner: CGPoint, arrive: CGVector, leave: CGVector)] = [
        (CGPoint(x: rect.maxX, y: rect.maxY), CGVector(dx: -1, dy: 0), CGVector(dx: 0, dy: -1)),
        (CGPoint(x: rect.maxX, y: rect.minY), CGVector(dx: 0, dy: 1), CGVector(dx: -1, dy: 0)),
        (CGPoint(x: rect.minX, y: rect.minY), CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: 1)),
        (CGPoint(x: rect.minX, y: rect.maxY), CGVector(dx: 0, dy: -1), CGVector(dx: 1, dy: 0)),
    ]
    for (index, c) in corners.enumerated() {
        func at(_ a: CGFloat, _ b: CGFloat) -> CGPoint {
            CGPoint(x: c.corner.x + (c.arrive.dx * a + c.leave.dx * b) * r,
                    y: c.corner.y + (c.arrive.dy * a + c.leave.dy * b) * r)
        }
        if index == 0 { path.move(to: at(1.5287, 0)) } else { path.addLine(to: at(1.5287, 0)) }
        path.addCurve(to: at(0.6315, 0.0749), control1: at(1.0885, 0), control2: at(0.8684, 0))
        path.addCurve(to: at(0.0749, 0.6315), control1: at(0.3728, 0.1691), control2: at(0.1691, 0.3728))
        path.addCurve(to: at(0, 1.5287), control1: at(0, 0.8684), control2: at(0, 1.0885))
    }
    path.closeSubpath()
    return path
}

/// Draws on a 1024 grid, whatever the size in pixels. The two smallest sizes are drawn simpler.
func draw(_ context: CGContext, pixels: Int) {
    let small = pixels <= 32
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)

    func fill(_ path: CGPath, top: UInt32, bottom: UInt32) {
        context.saveGState()
        context.addPath(path)
        context.clip()
        let box = path.boundingBoxOfPath
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: [colour(top), colour(bottom)] as CFArray, locations: [0, 1])!
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: box.maxY), end: CGPoint(x: 0, y: box.minY), options: [])
        context.restoreGState()
    }
    // Shadow offsets and blurs are in pixels, not in the scaled grid.
    func shadow(_ path: CGPath, drop: CGFloat, blur: CGFloat, alpha: CGFloat) {
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -drop * scale), blur: blur * scale, color: colour(0x101418, alpha))
        context.addPath(path)
        context.setFillColor(colour(0x101418))
        context.fillPath()
        context.restoreGState()
    }

    let plate = continuousRect(CGRect(x: 100, y: 100, width: 824, height: 824), radius: 215)
    shadow(plate, drop: 10, blur: 24, alpha: 0.3)
    fill(plate, top: 0x3A4048, bottom: 0x22262B)

    // The sheets behind are moved up and right until only two of their corners show: a pile, not a scatter.
    struct Sheet { let top, bottom: UInt32; let x, y, angle: CGFloat }
    var sheets = [
        Sheet(top: 0xD8ECFF, bottom: 0xBFDDF9, x: 548, y: 548, angle: 12),
        Sheet(top: 0xFFDCE5, bottom: 0xFAC4D2, x: 527, y: 518, angle: 4),
        Sheet(top: 0xFFF3B0, bottom: 0xFFE78A, x: 484, y: 484, angle: -4),
    ]
    var side: CGFloat = 496
    var tick = (width: CGFloat(48), angle: CGFloat(-4))
    if small {
        // Straight, with edges on whole pixels at 16 and 32: tilted edges would only blur.
        sheets = [Sheet(top: 0xBFDDF9, bottom: 0xBFDDF9, x: 576, y: 576, angle: 0),
                  Sheet(top: 0xFFEFA0, bottom: 0xFFE78A, x: 448, y: 448, angle: 0)]
        side = 512
        tick = (width: pixels == 16 ? 84 : 72, angle: 0)
    }
    for sheet in sheets {
        var place = CGAffineTransform(translationX: sheet.x, y: sheet.y).rotated(by: sheet.angle * .pi / 180)
        let paper = continuousRect(CGRect(x: -side / 2, y: -side / 2, width: side, height: side), radius: 46)
            .copy(using: &place)!
        shadow(paper, drop: 12, blur: 32, alpha: 0.32)
        fill(paper, top: sheet.top, bottom: sheet.bottom)
    }

    context.saveGState()
    context.translateBy(x: sheets.last!.x, y: sheets.last!.y)
    context.rotate(by: tick.angle * .pi / 180)
    context.move(to: CGPoint(x: -132, y: -8))
    context.addLine(to: CGPoint(x: -42, y: -100))
    context.addLine(to: CGPoint(x: 132, y: 100))
    context.setLineWidth(tick.width)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.setStrokeColor(colour(0x3A3000))
    context.strokePath()
    context.restoreGState()
}

let work = FileManager.default.temporaryDirectory.appendingPathComponent("sticky-icon-\(getpid())")
let iconset = work.appendingPathComponent("AppIcon.iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: work) }

for points in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let pixels = points * factor
        let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        draw(context, pixels: pixels)
        let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
        let name = "icon_\(points)x\(points)\(factor == 2 ? "@2x" : "").png"
        try png.write(to: iconset.appendingPathComponent(name))
        if let keep {
            try FileManager.default.createDirectory(at: keep, withIntermediateDirectories: true)
            try png.write(to: keep.appendingPathComponent(name))
        }
    }
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["--convert", "icns", "--output", icns.path, iconset.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }
print("Wrote \(icns.path)")
