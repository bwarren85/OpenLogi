import CoreGraphics

/// Where the light chart's tag for the selected point goes: beside it, above
/// it or below it, inside the plot and off every point's handle.
struct ChartTagPlacement {
    let plot: CGSize
    /// The tag at its widest.
    var tag = CGSize(width: 108, height: 22)

    /// Kept clear between the selected point's middle and the tag.
    static let gap: CGFloat = 14
    /// Kept clear around the middle of every other point.
    static let clearance: CGFloat = 9

    /// The tag's middle. It prefers the outside of the day's curve, then the
    /// inside, above and below, and of those a side where it's off `line` too.
    /// Among points packed too close for any of them, it's the nearest free
    /// place.
    func center(for point: CGPoint, others: [CGPoint], line: [CGPoint] = []) -> CGPoint {
        let across = tag.width / 2 + Self.gap, down = tag.height / 2 + Self.gap
        let outward: CGFloat = point.x > plot.width / 2 ? 1 : -1
        let sides = [
            CGPoint(x: point.x + outward * across, y: point.y),
            CGPoint(x: point.x - outward * across, y: point.y),
            CGPoint(x: point.x, y: point.y - down),
            CGPoint(x: point.x, y: point.y + down)
        ].map(inside)
        func isFree(_ center: CGPoint) -> Bool {
            !covers(point, from: center, within: Self.gap)
                && !others.contains { covers($0, from: center, within: Self.clearance) }
        }

        let free = sides.filter(isFree)
        if let side = free.first(where: { side in !line.contains { covers($0, from: side, within: 0) } }) ?? free.first {
            return side
        }
        return everywhere.filter(isFree).min { distance($0, point) < distance($1, point) } ?? sides[2]
    }

    private func inside(_ center: CGPoint) -> CGPoint {
        CGPoint(x: max(tag.width / 2, min(plot.width - tag.width / 2, center.x)),
                y: max(tag.height / 2, min(plot.height - tag.height / 2, center.y)))
    }

    /// Whether a tag there comes nearer to `spot` than `margin`.
    private func covers(_ spot: CGPoint, from center: CGPoint, within margin: CGFloat) -> Bool {
        // The slack is for rounding, where a tag is exactly the margin away.
        abs(spot.x - center.x) < tag.width / 2 + margin - 0.01 && abs(spot.y - center.y) < tag.height / 2 + margin - 0.01
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    /// A grid over the plot, fine enough to find a gap.
    private var everywhere: [CGPoint] {
        stride(from: tag.height / 2, through: plot.height - tag.height / 2, by: 4).flatMap { y in
            stride(from: tag.width / 2, through: plot.width - tag.width / 2, by: 4).map { CGPoint(x: $0, y: y) }
        }
    }
}
