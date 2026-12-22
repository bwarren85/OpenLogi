import CoreGraphics
import Testing

struct CornerSnapTests {
    /// A 1710 × 1112 screen with a 38 pt menu bar and the Dock at the bottom.
    private let snap = CornerSnap(area: CGRect(x: 0, y: 111, width: 1710, height: 963))
    private let size = CGSize(width: 400, height: 225)

    private func at(_ x: CGFloat, _ y: CGFloat) -> CGRect {
        CGRect(x: x - size.width / 2, y: y - size.height / 2, width: size.width, height: size.height)
    }

    @Test func aGentleDropGoesToTheNearestCorner() {
        #expect(snap.corner(for: at(300, 900)) == .topLeft)
        #expect(snap.corner(for: at(1400, 900)) == .topRight)
        #expect(snap.corner(for: at(800, 200)) == .bottomLeft)
        #expect(snap.corner(for: at(900, 200)) == .bottomRight)
    }

    @Test func aFlickCarriesItAcross() {
        let start = at(1450, 250)
        #expect(snap.corner(for: start, velocity: CGVector(dx: -3000, dy: 0)) == .bottomLeft)
        #expect(snap.corner(for: start, velocity: CGVector(dx: 0, dy: 2000)) == .topRight)
        #expect(snap.corner(for: start, velocity: CGVector(dx: -3000, dy: 2000)) == .topLeft)
        #expect(snap.corner(for: start, velocity: CGVector(dx: -200, dy: 100)) == .bottomRight)
    }

    @Test(arguments: ScreenCorner.allCases) func everyCornerKeepsTheInset(corner: ScreenCorner) {
        let frame = snap.frame(for: corner, size: size)
        #expect(frame.size == size)
        #expect((corner.isLeft ? frame.minX - snap.area.minX : snap.area.maxX - frame.maxX) == CornerSnap.inset)
        #expect((corner.isTop ? snap.area.maxY - frame.maxY : frame.minY - snap.area.minY) == CornerSnap.inset)
        // At rest there, it stays.
        #expect(snap.corner(for: frame) == corner)
    }

    @Test func aPreviewTooLargeForTheScreenShrinksInShape() {
        let frame = snap.frame(for: .topLeft, size: CGSize(width: 3200, height: 1800))
        #expect(snap.area.contains(frame))
        #expect(abs(frame.width / frame.height - 16.0 / 9) < 0.001)
    }

    /// The second is to the left of the first and lower.
    @Test func itStaysOnTheScreenWithMostOfIt() {
        let screens = [CGRect(x: 0, y: 0, width: 1710, height: 1112),
                       CGRect(x: -1920, y: -300, width: 1920, height: 1080)]
        #expect(CornerSnap.screen(for: at(100, 400), among: screens) == 0)
        #expect(CornerSnap.screen(for: at(-20, 400), among: screens) == 1)
        // Left behind by a display that's been unplugged.
        #expect(CornerSnap.screen(for: at(4000, 400), among: screens) == 0)
        #expect(CornerSnap.screen(for: at(-5000, 400), among: screens) == 1)
        #expect(CornerSnap.screen(for: at(0, 0), among: []) == nil)
        let left = CornerSnap(area: screens[1])
        #expect(left.frame(for: .topRight, size: size).maxX == -CornerSnap.inset)
    }

    @Test func theSpeedIsTheLastMomentsOfTheDrag() {
        var track = DragTrack()
        track.add(CGPoint(x: 0, y: 0), at: 0)
        track.add(CGPoint(x: 500, y: 0), at: 1)
        track.add(CGPoint(x: 550, y: -25), at: 1.05)
        let velocity = track.velocity(at: 1.05)
        #expect(abs(velocity.dx - 1000) < 0.01)
        #expect(abs(velocity.dy + 500) < 0.01)
    }

    @Test func aPauseBeforeLettingGoIsNotAFlick() {
        var track = DragTrack()
        track.add(CGPoint(x: 0, y: 0), at: 1)
        track.add(CGPoint(x: 200, y: 0), at: 1.05)
        #expect(track.velocity(at: 1.5) == .zero)
        #expect(DragTrack().velocity(at: 1) == .zero)
    }
}
