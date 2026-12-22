import CoreGraphics
import Testing

struct ChartTagPlacementTests {
    private let placement = ChartTagPlacement(plot: CGSize(width: 310, height: 210))

    private func frame(_ point: CGPoint, others: [CGPoint] = [], line: [CGPoint] = []) -> CGRect {
        let tag = placement.tag, center = placement.center(for: point, others: others, line: line)
        return CGRect(x: center.x - tag.width / 2, y: center.y - tag.height / 2, width: tag.width, height: tag.height)
    }

    @Test func itGoesOnTheOutsideWithRoom() {
        #expect(frame(CGPoint(x: 140, y: 100)).maxX == 126)
        #expect(frame(CGPoint(x: 170, y: 100)).minX == 184)
    }

    @Test func itGoesInsideAtTheEdge() {
        #expect(frame(CGPoint(x: 60, y: 100)).minX == 74)
        #expect(frame(CGPoint(x: 250, y: 100)).maxX == 236)
    }

    @Test func itGoesAboveBetweenTwoNeighbours() {
        let others = [CGPoint(x: 100, y: 100), CGPoint(x: 200, y: 100)]
        #expect(frame(CGPoint(x: 150, y: 100), others: others).maxY == 86)
    }

    @Test func itGoesBelowAtTheTop() {
        let others = [CGPoint(x: 100, y: 5), CGPoint(x: 200, y: 5)]
        #expect(frame(CGPoint(x: 150, y: 5), others: others).minY == 19)
    }

    @Test func itPrefersASideOffTheLine() {
        let line = stride(from: 0.0, through: 310, by: 2).map { CGPoint(x: $0, y: 100) }
        #expect(frame(CGPoint(x: 150, y: 100), line: line).maxY == 86)
    }

    @Test func aLineOnEverySideDoesNotMoveIt() {
        let line = stride(from: 0.0, through: 310, by: 2).flatMap { x in
            stride(from: 0.0, through: 210, by: 10).map { CGPoint(x: x, y: $0) }
        }
        #expect(frame(CGPoint(x: 140, y: 100), line: line).maxX == 126)
    }

    /// Up to the eight points a curve holds, anywhere, bunched or spread.
    @Test(arguments: [20.0, 60, 310]) func itNeverCoversAPoint(spread: Double) {
        var random = SeededRandom()
        for _ in 0..<500 {
            let left = Double.random(in: 0...(310 - spread), using: &random)
            let points = (0..<8).map { _ in
                CGPoint(x: left + .random(in: 0...spread, using: &random), y: .random(in: 0...210, using: &random))
            }
            for (index, point) in points.enumerated() {
                var others = points
                others.remove(at: index)
                let frame = frame(point, others: others)
                #expect(CGRect(x: 0, y: 0, width: 310, height: 210).contains(frame))
                #expect(!points.contains { frame.insetBy(dx: -8, dy: -8).contains($0) })
            }
        }
    }
}

/// The same numbers every run.
private struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64 = 1

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state ^ (state >> 33)
    }
}
