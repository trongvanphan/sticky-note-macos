import Foundation

/// A colour as sRGB components from 0 to 1. AppKit turns it into an `NSColor`.
public struct RGB: Equatable, Sendable {
    public let red, green, blue: Double

    public init(_ hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    public init(red: Double, green: Double, blue: Double) {
        (self.red, self.green, self.blue) = (red, green, blue)
    }

    /// This colour at `alpha` over another one, as the screen mixes them.
    public func over(_ other: RGB, alpha: Double) -> RGB {
        func mix(_ a: Double, _ b: Double) -> Double { a * alpha + b * (1 - alpha) }
        return RGB(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue))
    }

    /// WCAG contrast ratio, 1 to 21.
    public func contrast(with other: RGB) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    fileprivate var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

/// The look of a note. Raw values are stored in files: never rename one.
public enum Paper: String, Codable, CaseIterable, Sendable {
    case yellow, peach, pink, lilac, sky, mint, sand, graphite

    public struct Tone: Equatable, Sendable {
        public let background, ink, secondaryInk, highlight: RGB
        static let leastVeil = (light: 0.7, dark: 0.5)

        /// How much paper has to lie over a picture so that ink is readable everywhere on it (F-28). `darkest` and
        /// `lightest` hold the lowest and highest value of each channel, so every part of the picture is between them.
        public func veil(darkest: RGB, lightest: RGB, contrast: Double = 4.5) -> Double {
            // Less, and the colour of the paper could not be told any more. Pale paper turns grey much sooner than deep paper.
            var alpha = background.luminance > ink.luminance ? Self.leastVeil.light : Self.leastVeil.dark
            while alpha < 1, [darkest, lightest].contains(where: { background.over($0, alpha: alpha).contrast(with: ink) < contrast }) {
                alpha += 0.01
            }
            return min(alpha, 1)
        }
    }

    /// Real paper: dark ink on white.
    public static let printed = Tone(
        background: RGB(0xFFFFFF), ink: RGB(0x1D2126), secondaryInk: RGB(0x545B64), highlight: RGB(0xFFE98A))

    public func tone(dark: Bool) -> Tone {
        func tone(_ background: UInt32, _ ink: UInt32, _ secondary: UInt32, _ highlight: UInt32) -> Tone {
            Tone(background: RGB(background), ink: RGB(ink), secondaryInk: RGB(secondary), highlight: RGB(highlight))
        }
        return switch (self, dark) {
        case (.yellow, false): tone(0xFFF3B0, 0x3A3000, 0x6B5B14, 0xFFD94A)
        case (.peach, false): tone(0xFFE0CC, 0x402010, 0x7A4A30, 0xFFB98A)
        case (.pink, false): tone(0xFFDCE5, 0x43131F, 0x84404F, 0xFFAFC3)
        case (.lilac, false): tone(0xE9E0FF, 0x26184A, 0x5C4A8A, 0xC9B3FF)
        case (.sky, false): tone(0xD8ECFF, 0x0B2A44, 0x365E80, 0x9FD0FF)
        case (.mint, false): tone(0xD5F3DF, 0x0C3220, 0x2F644A, 0x97E0B2)
        case (.sand, false): tone(0xF4EFE6, 0x2E2820, 0x6A6052, 0xE0D0B0)
        case (.graphite, false): tone(0xE6E8EB, 0x1D2126, 0x545B64, 0xC3CAD3)
        case (.yellow, true): tone(0x3D3614, 0xFBF1C4, 0xC9BC83, 0x6E5F12)
        case (.peach, true): tone(0x43291C, 0xFFE8DA, 0xD6AE98, 0x7A4526)
        case (.pink, true): tone(0x42222B, 0xFFE4EB, 0xD9A6B3, 0x7C3A4C)
        case (.lilac, true): tone(0x2F2748, 0xEEE8FF, 0xB9ACDD, 0x55458A)
        case (.sky, true): tone(0x1B3144, 0xE0F0FF, 0x9FBFDB, 0x2C5A82)
        case (.mint, true): tone(0x1B3828, 0xDFF7E8, 0x9CC9AE, 0x2C6A48)
        case (.sand, true): tone(0x35312A, 0xF5F0E7, 0xC0B7A7, 0x655A44)
        case (.graphite, true): tone(0x26292D, 0xEEF0F2, 0xAEB4BC, 0x4A515A)
        }
    }
}
