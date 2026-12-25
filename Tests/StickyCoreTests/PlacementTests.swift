import CoreGraphics
import Testing
@testable import StickyCore

private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
/// A second display to the left of the main one and a little lower.
private let left = CGRect(x: -1920, y: -200, width: 1920, height: 1080)
private let note = CGSize(width: 260, height: 240)

private func overlaps(_ frames: [CGRect]) -> Bool {
    frames.indices.contains { a in frames.indices.contains { b in a < b && frames[a].intersects(frames[b]) } }
}

@Suite struct Snapping {
    private func snap(_ x: CGFloat, _ y: CGFloat, to others: [CGRect] = [], in screen: CGRect = screen) -> CGPoint {
        Placement.snap(CGRect(origin: CGPoint(x: x, y: y), size: note), to: others, in: screen)
    }

    @Test func sticksToScreenEdges() {
        #expect(snap(5, 300) == CGPoint(x: 0, y: 300))
        #expect(snap(-6, 300) == CGPoint(x: 0, y: 300))
        #expect(snap(1176, 657) == CGPoint(x: 1180, y: 660))
    }

    @Test func sticksAGapAwayFromScreenEdges() {
        #expect(snap(20, 12) == CGPoint(x: 16, y: 16))
        #expect(snap(1160, 640) == CGPoint(x: 1164, y: 644))
    }

    @Test func movesFreelyBeyondTheThreshold() {
        #expect(snap(8, 300) == CGPoint(x: 0, y: 300))
        #expect(snap(25, 300) == CGPoint(x: 25, y: 300))
        #expect(snap(500, 300) == CGPoint(x: 500, y: 300))
    }

    @Test func sticksToANoteBesideIt() {
        let other = CGRect(x: 500, y: 300, width: 260, height: 240)
        #expect(snap(763, 304, to: [other]) == CGPoint(x: 760, y: 300), "touching, bottoms aligned")
        #expect(snap(780, 400, to: [other]) == CGPoint(x: 776, y: 400), "a gap apart")
        #expect(snap(220, 400, to: [other]) == CGPoint(x: 224, y: 400), "a gap apart on the left")
        #expect(snap(505, 40, to: [other]) == CGPoint(x: 500, y: 44), "below, left edges aligned")
    }

    @Test func alignsTopsOfNotesOfDifferentHeight() {
        let tall = CGRect(x: 500, y: 200, width: 260, height: 400)
        #expect(snap(776, 363, to: [tall]) == CGPoint(x: 776, y: 360))
    }

    @Test func ignoresNotesFarAway() {
        let other = CGRect(x: 1000, y: 303, width: 260, height: 240)
        #expect(snap(300, 300, to: [other]) == CGPoint(x: 300, y: 300))
    }

    @Test func theNearestEdgeWins() {
        let other = CGRect(x: 270, y: 300, width: 260, height: 240)
        // The screen's edge is 7 away, touching the note 3.
        #expect(snap(7, 400, to: [other]) == CGPoint(x: 10, y: 400))
    }

    @Test func worksOnADisplayWithNegativeCoordinates() {
        #expect(snap(-1915, -195, in: left) == CGPoint(x: -1920, y: -200))
        #expect(snap(-272, 637, in: left) == CGPoint(x: -276, y: 640))
    }
}

@Suite struct Placing {
    @Test func aReachableNoteStaysWhereItIs() {
        for home in [
            CGRect(x: 100, y: 100, width: 260, height: 240),
            CGRect(x: 1380, y: 400, width: 260, height: 240), // most of it past the right edge
            CGRect(x: 300, y: -200, width: 260, height: 240), // only the top is visible
        ] {
            #expect(Placement.place(home, on: [screen]) == home)
        }
    }

    @Test func aHiddenHeaderIsBroughtBack() {
        // The body is visible, but the header is above the top edge.
        #expect(Placement.place(CGRect(x: 100, y: 700, width: 260, height: 240), on: [screen])
            == CGRect(x: 100, y: 660, width: 260, height: 240))
        // Only a sliver is left at the side.
        #expect(Placement.place(CGRect(x: 1430, y: 400, width: 260, height: 240), on: [screen])
            == CGRect(x: 1180, y: 400, width: 260, height: 240))
    }

    @Test func aNoteMovesWhenItsDisplayGoesAndReturnsWithIt() {
        let home = CGRect(x: -1500, y: 300, width: 260, height: 240)
        #expect(Placement.place(home, on: [screen, left]) == home)
        #expect(Placement.place(home, on: [screen]) == CGRect(x: 0, y: 300, width: 260, height: 240))
        #expect(Placement.place(home, on: [screen, left]) == home)
    }

    @Test func theNearestDisplayIsChosen() {
        let right = CGRect(x: 1440, y: 0, width: 1000, height: 800)
        let home = CGRect(x: 2600, y: 900, width: 260, height: 240)
        #expect(Placement.place(home, on: [left, screen, right]) == CGRect(x: 2180, y: 560, width: 260, height: 240))
        let farLeft = CGRect(x: -2400, y: -900, width: 260, height: 240)
        #expect(Placement.place(farLeft, on: [screen, left]) == CGRect(x: -1920, y: -200, width: 260, height: 240))
    }

    @Test func aNoteLargerThanTheScreenIsShrunk() {
        let home = CGRect(x: -3000, y: 50, width: 2000, height: 1200)
        #expect(Placement.place(home, on: [screen]) == screen)
    }

    @Test func withoutAScreenNothingMoves() {
        let home = CGRect(x: 10, y: 10, width: 260, height: 240)
        #expect(Placement.place(home, on: []) == home)
    }
}

@Suite struct NewNotes {
    @Test func opensInTheCentre() {
        #expect(Placement.newFrame(size: note, on: screen, avoiding: [])
            == CGRect(x: 590, y: 330, width: 260, height: 240))
        #expect(Placement.newFrame(size: note, on: left, avoiding: [])
            == CGRect(x: -1090, y: 220, width: 260, height: 240))
    }

    @Test func stepsAwayFromANoteThatIsThere() {
        let first = Placement.newFrame(size: note, on: screen, avoiding: [])
        #expect(Placement.newFrame(size: note, on: screen, avoiding: [first])
            == CGRect(x: 618, y: 302, width: 260, height: 240))
    }

    @Test(arguments: [screen, left, CGRect(x: 0, y: 0, width: 800, height: 780)])
    func manyNotesAreAllOnTheScreenAndApart(on screen: CGRect) {
        var frames: [CGRect] = []
        for _ in 0..<100 { frames.append(Placement.newFrame(size: note, on: screen, avoiding: frames)) }
        #expect(frames.allSatisfy { screen.contains($0) })
        #expect(Set(frames.map { [$0.minX, $0.maxY] }).count == 100)
    }

    @Test func aNoteLargerThanTheScreenIsShrunk() {
        #expect(Placement.newFrame(size: CGSize(width: 5000, height: 5000), on: screen, avoiding: [screen]) == screen)
    }
}

@Suite struct Tidying {
    @Test func fillsColumnsFromTheTopRight() {
        let frames = Placement.tidy(Array(repeating: note, count: 4), on: screen)
        #expect(frames == [
            CGRect(x: 1164, y: 644, width: 260, height: 240),
            CGRect(x: 1164, y: 388, width: 260, height: 240),
            CGRect(x: 1164, y: 132, width: 260, height: 240),
            CGRect(x: 888, y: 644, width: 260, height: 240),
        ])
    }

    @Test func aColumnIsAsWideAsItsWidestNote() {
        let frames = Placement.tidy(
            [note, CGSize(width: 400, height: 500), CGSize(width: 200, height: 300)], on: screen)
        #expect(frames == [
            CGRect(x: 1164, y: 644, width: 260, height: 240),
            CGRect(x: 1024, y: 128, width: 400, height: 500),
            CGRect(x: 808, y: 584, width: 200, height: 300),
        ])
    }

    @Test func aSmallNoteTakesTheRoomThatIsLeft() {
        let small = CGRect(x: 0, y: 0, width: 600, height: 500)
        let frames = Placement.tidy([
            CGSize(width: 260, height: 300), CGSize(width: 260, height: 460), CGSize(width: 260, height: 100),
        ], on: small)
        #expect(frames == [
            CGRect(x: 324, y: 184, width: 260, height: 300),
            CGRect(x: 48, y: 24, width: 260, height: 460),
            CGRect(x: 324, y: 68, width: 260, height: 100),
        ])
    }

    @Test(arguments: [screen, left])
    func notesThatFitDoNotOverlap(on screen: CGRect) {
        let sizes: [CGSize] = (0..<12).map { index in
            CGSize(width: [160, 190, 220, 250][index % 4], height: [90, 130, 170, 210, 250][index % 5])
        }
        let frames = Placement.tidy(sizes, on: screen)
        #expect(frames.map(\.size) == sizes)
        #expect(!overlaps(frames))
        #expect(frames.allSatisfy { screen.insetBy(dx: 16, dy: 16).contains($0) })
    }

    @Test func moreNotesThanFitStayOnTheScreen() {
        let frames = Placement.tidy(Array(repeating: note, count: 60), on: screen)
        #expect(frames.count == 60)
        #expect(frames.allSatisfy { screen.contains($0) })
        #expect(!overlaps(Array(frames.prefix(15))))
        #expect(Set(frames.map { [$0.minX, $0.maxY] }).count == 60, "no note is exactly over another")
    }

    @Test func aNoteLargerThanTheScreenIsShrunk() {
        #expect(Placement.tidy([CGSize(width: 3000, height: 100)], on: screen)
            == [CGRect(x: 16, y: 784, width: 1408, height: 100)])
    }

    @Test func nothingToDo() {
        #expect(Placement.tidy([], on: screen) == [])
        #expect(Placement.stack([], on: screen) == [])
    }
}

@Suite struct Stacking {
    @Test func theFrontNoteIsLowestAndEveryHeaderShows() {
        let frames = Placement.stack([note, CGSize(width: 300, height: 400), note], on: screen)
        #expect(frames == [
            CGRect(x: 1164, y: 588, width: 260, height: 240),
            CGRect(x: 1124, y: 456, width: 300, height: 400),
            CGRect(x: 1164, y: 644, width: 260, height: 240),
        ])
    }

    @Test func aHighPileStaysOnTheScreen() {
        let frames = Placement.stack(Array(repeating: note, count: 80), on: left)
        #expect(frames.allSatisfy { left.contains($0) })
        #expect(Set(frames.map { [$0.minX, $0.maxY] }).count == 80)
    }

    @Test func aNoteAsTallAsTheScreenLeavesTheOthersVisible() {
        let frames = Placement.stack([CGSize(width: 300, height: 2000), note], on: screen)
        #expect(frames == [
            CGRect(x: 1096, y: 16, width: 300, height: 868),
            CGRect(x: 1164, y: 644, width: 260, height: 240),
        ])
    }
}

@Suite struct TidyAroundLockedNotes {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 860)
    private func check(_ others: [CGRect], _ count: Int = 9) {
        let frames = Placement.tidy(Array(repeating: CGSize(width: 260, height: 240), count: count), on: screen, avoiding: others)
        #expect(frames.count == count)
        for (index, frame) in frames.enumerated() {
            #expect(screen.contains(frame))
            #expect(!others.contains(where: frame.intersects))
            #expect(!frames[..<index].contains(where: frame.intersects))
        }
    }
    @Test func goesAroundOneInTheCorner() { check([CGRect(x: 1164, y: 604, width: 260, height: 240)]) }
    @Test func goesAroundOneBetweenTheColumns() { check([CGRect(x: 1000, y: 300, width: 300, height: 200)], 6) }
    @Test func skipsAColumnThatIsFull() { check([CGRect(x: 1100, y: 0, width: 340, height: 860)]) }
    @Test func aNoteElsewhereChangesNothing() {
        let sizes = Array(repeating: CGSize(width: 260, height: 240), count: 5)
        #expect(Placement.tidy(sizes, on: screen, avoiding: [CGRect(x: 2000, y: 0, width: 300, height: 300)]) == Placement.tidy(sizes, on: screen))
    }
}
