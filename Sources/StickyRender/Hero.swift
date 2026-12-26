import AppKit
import StickyCore

/// A quiet landscape of gradients: sky, a low sun and layered hills.
@MainActor
enum Wallpaper {
    static func draw(in rect: CGRect, dark: Bool) {
        func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
            let rgb = RGB(hex)
            return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: alpha)
        }
        let sky = dark ? [color(0x1A2036), color(0x34304F), color(0x5B4560)] : [color(0x9DB9DA), color(0xD3CFE0), color(0xF6DCCB)]
        NSGradient(colors: sky, atLocations: [0, 0.55, 1], colorSpace: .sRGB)?.draw(in: rect, angle: -90)

        let sun = CGPoint(x: rect.width * 0.62, y: rect.height * 0.46)
        let glow = dark ? color(0xE7A78B, 0.4) : color(0xFFF3DD, 0.95)
        NSGradient(starting: glow, ending: glow.withAlphaComponent(0))?
            .draw(fromCenter: sun, radius: 0, toCenter: sun, radius: rect.width * 0.42, options: [])

        let hills: [(CGFloat, CGFloat, CGFloat, UInt32, UInt32)] = dark
            ? [(0.46, 0.05, 0.4, 0x4A4263, 0x3A3555), (0.36, 0.07, 1.9, 0x373554, 0x2A2B47), (0.24, 0.06, 3.4, 0x272B45, 0x1C2036), (0.11, 0.05, 5.2, 0x1B2035, 0x121627)]
            : [(0.46, 0.05, 0.4, 0xD9C6D6, 0xC3B9D6), (0.36, 0.07, 1.9, 0xB9B3D3, 0x9DA5CB), (0.24, 0.06, 3.4, 0x8F9EC6, 0x748CB8), (0.11, 0.05, 5.2, 0x6C86B2, 0x4F6C9A)]
        for (height, swing, phase, top, bottom) in hills {
            let path = NSBezierPath()
            path.move(to: rect.origin)
            for step in 0...120 {
                let t = CGFloat(step) / 120
                let wave = sin(t * 4.2 + phase) * 0.7 + sin(t * 8.6 + phase * 2.3) * 0.3
                path.line(to: CGPoint(x: rect.width * t, y: rect.height * (height + swing * wave)))
            }
            path.line(to: CGPoint(x: rect.maxX, y: 0))
            path.close()
            NSGradient(starting: color(top), ending: color(bottom))?.draw(in: path, angle: -90)
        }
    }
}

/// The first picture of the guides: Vietnamese and English notes together, or English alone for the README and the English guide.
@MainActor
enum Hero {
    static func draw(_ scene: Scene, inEnglish: Bool) {
        func place(_ sample: Sample, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, isActive: Bool = false) {
            var sample = sample
            sample.size = CGSize(width: width, height: height)
            scene.draw(sample, at: CGPoint(x: x, y: y), showsControls: isActive, isActive: isActive)
        }
        place(inEnglish ? .week : .paper(.mint), 56, 60, 272, 240)

        var quote = Sample.paper(.sand)
        quote.design = "serif"
        place(quote, 104, 332, 272, 234)

        place(inEnglish ? .recipe : .paper(.peach), 808, 104, 256, 240)

        var glass = Sample.paper(.lilac)
        glass.isTranslucent = true
        place(glass, 760, 376, 272, 230)

        var collapsed = Sample.paper(.pink)
        collapsed.isCollapsed = true
        place(collapsed, 808, 60, 256, 240)

        // The one being written in.
        var focused = Sample.paper(.yellow)
        focused.fontSize = 17
        focused.layer = .floating
        place(focused, 396, 176, 324, 276, isActive: true)
    }
}
