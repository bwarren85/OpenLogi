import CoreGraphics

/// Where the button map's parts go: the render in the middle and the
/// callouts in a column either side, each beside its button's height, pushed
/// apart so none overlap.
struct ButtonMapLayout {
    /// The line from a callout to its button: level out of the callout for
    /// `bend` points, then straight to the button.
    struct Leader: Equatable {
        var from: CGPoint
        var to: CGPoint
        let bend: CGFloat
    }

    /// The stage the map is laid out in.
    let size: CGSize
    let image: CGRect
    private(set) var callouts: [MouseControl: CGRect] = [:]
    /// Each button's place on the render.
    private(set) var points: [MouseControl: CGPoint] = [:]

    private let heights: [MouseControl: CGFloat]

    private static let gap: CGFloat = 16
    /// How much of the stage's height the mouse may take.
    private static let heightShare: CGFloat = 0.78
    /// Space between stacked callouts.
    private static let spacing: CGFloat = 6
    /// The largest and smallest a button's dot is to click, as a radius. The
    /// dot drawn is 4.
    private static let targetRadii: ClosedRange<CGFloat> = 6...18

    /// `heights` holds every control shown and its callout's height.
    init(size: CGSize, aspect: Double, markers: [MouseControl: ControlMarker],
         heights: [MouseControl: CGFloat], calloutWidth: CGFloat) {
        self.heights = heights
        self.size = size
        let controls = Array(heights.keys)
        let maxWidth = max(size.width - 2 * (calloutWidth + Self.gap), 120)
        // Short of the stage's height, to stand clear of the heading above
        // and the line of help below.
        let height = min(size.height * Self.heightShare, maxWidth / aspect)
        let width = height * aspect
        image = CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2,
                       width: width, height: height)
        for control in controls {
            guard let marker = markers[control] else { continue }
            points[control] = CGPoint(x: image.minX + marker.x * image.width,
                                      y: image.minY + marker.y * image.height)
        }
        // Buttons on the render's left half label on the left, and so on.
        let left = controls.filter { (markers[$0]?.x ?? 0) < 0.5 }
        let right = controls.filter { (markers[$0]?.x ?? 0) >= 0.5 }
        place(left, x: max(0, image.minX - Self.gap - calloutWidth), width: calloutWidth)
        place(right, x: min(size.width - calloutWidth, image.maxX + Self.gap), width: calloutWidth)
    }

    private mutating func place(_ controls: [MouseControl], x: CGFloat, width: CGFloat) {
        let sorted = controls.sorted { (points[$0]?.y ?? 0) < (points[$1]?.y ?? 0) }
        let sizes = sorted.map { heights[$0] ?? 46 }
        var ys = zip(sorted, sizes).map { (points[$0]?.y ?? 0) - $1 / 2 }
        // Push down past the one above, then back up to fit the bottom.
        for index in ys.indices.dropFirst() {
            ys[index] = max(ys[index], ys[index - 1] + sizes[index - 1] + Self.spacing)
        }
        if let last = ys.indices.last, ys[last] + sizes[last] > size.height {
            ys[last] = size.height - sizes[last]
            for index in ys.indices.dropLast().reversed() {
                ys[index] = min(ys[index], ys[index + 1] - sizes[index] - Self.spacing)
            }
        }
        for (index, control) in sorted.enumerated() {
            callouts[control] = CGRect(x: x, y: max(0, ys[index]), width: width, height: sizes[index])
        }
    }

    /// The controls in the order to read their callouts, and for the keyboard
    /// to visit them: down the leading column, then down the trailing one.
    func reading(_ controls: [MouseControl]) -> [MouseControl] {
        controls.filter { callouts[$0] != nil }.sorted {
            let a = callouts[$0] ?? .zero, b = callouts[$1] ?? .zero
            return (a.minX, a.minY) < (b.minX, b.minY)
        }
    }

    /// How far from a button's dot a click still counts as on it: as far as
    /// it can without reaching the nearest other button's.
    func targetRadius(for control: MouseControl) -> CGFloat {
        guard let point = points[control] else { return 0 }
        let nearest = points.filter { $0.key != control }
            .map { hypot($0.value.x - point.x, $0.value.y - point.y) }
            .min() ?? .infinity
        return min(max(nearest / 2 - 1, Self.targetRadii.lowerBound), Self.targetRadii.upperBound)
    }

    /// Whether a control's callout is under panels floating over the stage's
    /// trailing `covered` points, where it can't be seen or reached. One
    /// that's in view stays a button whatever has become of its dot.
    func isCalloutCovered(_ control: MouseControl, by covered: CGFloat) -> Bool {
        covered > 0 && (callouts[control]?.maxX ?? 0) > size.width - covered
    }

    /// Whether a control's dot on the mouse can be clicked with those panels
    /// over the stage: it's in view, and so is its callout, which is where
    /// its editor opens from.
    func isDotInReach(_ control: MouseControl, under covered: CGFloat) -> Bool {
        guard covered > 0 else { return true }
        return (points[control]?.x ?? 0) <= size.width - covered && !isCalloutCovered(control, by: covered)
    }

    func leader(for control: MouseControl) -> Leader? {
        guard let frame = callouts[control], let point = points[control] else { return nil }
        let onLeft = frame.midX < point.x
        let from = CGPoint(x: onLeft ? frame.maxX : frame.minX, y: frame.midY)
        return Leader(from: from, to: point, bend: onLeft ? 10 : -10)
    }
}
