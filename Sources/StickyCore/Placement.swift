import CoreGraphics

/// Where notes go. Pure geometry in AppKit coordinates (origin bottom left). Screens are visible frames.
public enum Placement {
    public static let gap: CGFloat = 16

    /// The origin for a dragged note: within `threshold` its edges stick to screen edges (and `gap` from them),
    /// and to edges of notes it is beside (touching, `gap` apart, or aligned).
    public static func snap(_ frame: CGRect, to others: [CGRect], in screen: CGRect, threshold: CGFloat = 8) -> CGPoint { fatalError("stub") }
    /// `home` itself when its header can be reached on some screen, else moved (and shrunk if needed) into the nearest one.
    public static func place(_ home: CGRect, on screens: [CGRect]) -> CGRect { fatalError("stub") }
    /// A frame for a new note near the centre of the screen, stepped so that it is not exactly over another note.
    public static func newFrame(size: CGSize, on screen: CGRect, avoiding others: [CGRect]) -> CGRect { fatalError("stub") }
    /// Columns from the top right, `gap` apart, in the given order, never overlapping while there is room.
    public static func tidy(_ sizes: [CGSize], on screen: CGRect) -> [CGRect] { fatalError("stub") }
    /// One pile in the top right corner; each note is a little lower, so every header can be seen. First is on top.
    public static func stack(_ sizes: [CGSize], on screen: CGRect) -> [CGRect] { fatalError("stub") }
}
