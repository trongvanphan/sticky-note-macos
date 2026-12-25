import CoreGraphics

/// Where notes go. Pure geometry in AppKit coordinates (origin bottom left). Screens are visible frames.
public enum Placement {
    public static let gap: CGFloat = 16
    /// How far notes in a pile are apart: the height of a header, so that it stays visible.
    private static let step: CGFloat = 28

    /// The origin for a dragged note: within `threshold` its edges stick to screen edges (and `gap` from them),
    /// and to edges of notes it is beside (touching, `gap` apart, or aligned).
    public static func snap(_ frame: CGRect, to others: [CGRect], in screen: CGRect, threshold: CGFloat = 8) -> CGPoint {
        // Far away notes do not count: lining up with something at the other end of the screen feels like a stutter.
        let reach = gap + threshold
        let near = others.filter { $0.insetBy(dx: -reach, dy: -reach).intersects(frame) }

        func offset(_ low: CGFloat, _ high: CGFloat, _ screen: (CGFloat, CGFloat), _ notes: [(CGFloat, CGFloat)]) -> CGFloat {
            var offsets = [screen.0 - low, screen.0 + gap - low, screen.1 - high, screen.1 - gap - high]
            for (noteLow, noteHigh) in notes {
                offsets += [noteLow - low, noteHigh - high]
                offsets += [noteHigh - low, noteHigh + gap - low, noteLow - high, noteLow - gap - high]
            }
            return offsets.filter { abs($0) <= threshold }.min { abs($0) < abs($1) } ?? 0
        }
        return CGPoint(
            x: frame.minX + offset(frame.minX, frame.maxX, (screen.minX, screen.maxX), near.map { ($0.minX, $0.maxX) }),
            y: frame.minY + offset(frame.minY, frame.maxY, (screen.minY, screen.maxY), near.map { ($0.minY, $0.maxY) }))
    }

    /// `home` itself when its header can be reached on some screen, else moved (and shrunk if needed) into the nearest one.
    public static func place(_ home: CGRect, on screens: [CGRect]) -> CGRect {
        let header = CGRect(x: home.minX, y: home.maxY - step, width: home.width, height: step)
        let isReachable = screens.contains {
            // Enough of it to see and to grab.
            let visible = $0.intersection(header)
            return visible.width >= min(48, home.width) && visible.height >= step / 2
        }
        func distance(_ screen: CGRect) -> CGFloat {
            let dx = max(screen.minX - home.midX, 0, home.midX - screen.maxX)
            let dy = max(screen.minY - home.midY, 0, home.midY - screen.maxY)
            return dx * dx + dy * dy
        }
        guard !isReachable, let screen = screens.min(by: { distance($0) < distance($1) }) else { return home }
        let size = fit(home.size, in: screen)
        return CGRect(
            x: min(max(home.minX, screen.minX), screen.maxX - size.width),
            y: min(max(home.minY, screen.minY), screen.maxY - size.height),
            width: size.width, height: size.height)
    }

    /// A frame for a new note near the centre of the screen, stepped so that it is not exactly over another note.
    public static func newFrame(size: CGSize, on screen: CGRect, avoiding others: [CGRect]) -> CGRect {
        let size = fit(size, in: screen)
        let room = CGSize(width: screen.width - size.width, height: screen.height - size.height)
        // Down and to the right; past an edge it goes on from the opposite one, so the note is always on the screen.
        // Small steps are for a screen where every header-sized step is taken.
        for step in [step, 3] {
            for index in 0...(others.count * 4 + 4) {
                let distance = CGFloat(index) * step
                let x = room.width > 0 ? (room.width / 2 + distance).truncatingRemainder(dividingBy: room.width) : 0
                let down = room.height > 0 ? (room.height / 2 + distance).truncatingRemainder(dividingBy: room.height) : 0
                let frame = CGRect(
                    x: screen.minX + x.rounded(.down), y: screen.maxY - down.rounded(.down) - size.height,
                    width: size.width, height: size.height)
                let isTaken = others.contains {
                    abs($0.minX - frame.minX) < step / 2 && abs($0.maxY - frame.maxY) < step / 2
                }
                if !isTaken { return frame }
            }
        }
        // Only when the note is as large as the screen: there is no other place on it.
        return CGRect(x: screen.minX, y: screen.maxY - size.height, width: size.width, height: size.height)
    }

    /// Columns from the top right, `gap` apart, in the given order, never overlapping while there is room.
    /// `others` stay where they are, and the columns go around them.
    /// When the screen is full, the rest goes over the others, stepped from the centre as new notes are.
    public static func tidy(_ sizes: [CGSize], on screen: CGRect, avoiding others: [CGRect] = []) -> [CGRect] {
        struct Column { var right, width, bottom: CGFloat }
        let area = screen.insetBy(dx: gap, dy: gap)
        var columns: [Column] = []
        var frames: [CGRect] = []
        /// The highest free place in a column, below what is in it.
        func place(_ size: CGSize, in column: Column) -> CGRect? {
            var frame = CGRect(x: column.right - size.width, y: column.bottom - size.height, width: size.width, height: size.height)
            while frame.minX >= area.minX, frame.minY >= area.minY {
                // Exactly `gap` apart is far enough.
                let room = frame.insetBy(dx: 0.5 - gap, dy: 0.5 - gap)
                guard let other = others.first(where: room.intersects) else { return frame }
                frame.origin.y = other.minY - gap - size.height
            }
            return nil
        }
        for size in sizes.map({ fit($0, in: area) }) {
            var found: (index: Int, frame: CGRect)?
            if let last = columns.last { found = place(size, in: last).map { (columns.count - 1, $0) } }
            var right = columns.last.map { $0.right - $0.width - gap } ?? area.maxX
            while found == nil, right - size.width >= area.minX {
                let next = Column(right: right, width: 0, bottom: area.maxY)
                if let frame = place(size, in: next) {
                    columns.append(next)
                    found = (columns.count - 1, frame)
                }
                // Something fills this column from top to bottom: go on at its left side.
                guard let edge = others.map({ $0.minX - gap }).filter({ $0 < right }).max() else { break }
                right = edge
            }
            if found == nil {
                for (index, column) in columns.enumerated() where column.width >= size.width {
                    found = place(size, in: column).map { (index, $0) }
                    if found != nil { break }
                }
            }
            guard let (index, frame) = found else {
                frames.append(newFrame(size: size, on: area, avoiding: frames + others))
                continue
            }
            frames.append(frame)
            columns[index].width = max(columns[index].width, size.width)
            columns[index].bottom = frame.minY - gap
        }
        return frames
    }

    /// One pile in the top right corner; each note is a little lower, so every header can be seen. First is on top.
    ///
    /// "On top" is in front of the others. The front note is therefore the lowest one and the last note is in the
    /// corner: order the windows so that the first is in front.
    public static func stack(_ sizes: [CGSize], on screen: CGRect) -> [CGRect] {
        let area = screen.insetBy(dx: gap, dy: gap)
        let sizes = sizes.map { fit($0, in: area) }
        /// The largest step, up to `limit`, with which every note stays on the screen.
        func largestStep(_ limit: CGFloat, _ room: (CGSize) -> CGFloat) -> CGFloat {
            sizes.dropLast().enumerated().reduce(limit) { min($0, room($1.element) / CGFloat(sizes.count - 1 - $1.offset)) }
        }
        let down = largestStep(step) { area.height - $0.height }
        // Without room for whole headers the pile also moves to the left, so that their right ends stay visible.
        let left = largestStep(step - down) { area.width - $0.width }
        return sizes.enumerated().map { index, size in
            let depth = CGFloat(sizes.count - 1 - index)
            return CGRect(
                x: area.maxX - depth * left - size.width, y: area.maxY - depth * down - size.height,
                width: size.width, height: size.height)
        }
    }

    private static func fit(_ size: CGSize, in screen: CGRect) -> CGSize {
        CGSize(width: min(size.width, screen.width), height: min(size.height, screen.height))
    }
}
