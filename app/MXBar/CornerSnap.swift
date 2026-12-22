import CoreGraphics
import Foundation

/// A corner of the screen the floating preview can sit in.
enum ScreenCorner: String, CaseIterable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight

    init(isLeft: Bool, isTop: Bool) {
        self = isTop ? (isLeft ? .topLeft : .topRight) : (isLeft ? .bottomLeft : .bottomRight)
    }

    var isLeft: Bool { self == .topLeft || self == .bottomLeft }
    var isTop: Bool { self == .topLeft || self == .topRight }
}

/// Where the floating preview comes to rest when it's let go, in screen
/// coordinates (y runs upwards).
struct CornerSnap {
    /// Kept clear between the preview and the edges. To be tuned by eye.
    static let inset: CGFloat = 20
    /// How far ahead a flick reaches, in seconds at the speed it was let go.
    /// Longer makes a gentler flick cross the screen. To be tuned by eye.
    static let flickReach: CGFloat = 0.3

    /// The part of the screen windows can use.
    let area: CGRect

    /// The corner nearest to where the preview was heading: where it was let
    /// go, carried on by `velocity`, in points a second.
    func corner(for frame: CGRect, velocity: CGVector = .zero) -> ScreenCorner {
        ScreenCorner(isLeft: frame.midX + velocity.dx * Self.flickReach < area.midX,
                     isTop: frame.midY + velocity.dy * Self.flickReach > area.midY)
    }

    /// A preview of `size` in `corner`, made smaller, in the same shape, if it
    /// doesn't fit.
    func frame(for corner: ScreenCorner, size: CGSize) -> CGRect {
        let room = area.insetBy(dx: Self.inset, dy: Self.inset)
        let scale = min(1, room.width / size.width, room.height / size.height)
        let size = CGSize(width: size.width * scale, height: size.height * scale)
        return CGRect(x: corner.isLeft ? room.minX : room.maxX - size.width,
                      y: corner.isTop ? room.maxY - size.height : room.minY,
                      width: size.width, height: size.height)
    }

    /// Which of `screens` a preview at `frame` is on: the one with most of it,
    /// or the nearest when it's on none.
    static func screen(for frame: CGRect, among screens: [CGRect]) -> Int? {
        func overlap(_ screen: CGRect) -> CGFloat {
            let shared = screen.intersection(frame)
            return shared.isNull ? 0 : shared.width * shared.height
        }
        func distance(_ screen: CGRect) -> CGFloat {
            let x = max(screen.minX - frame.midX, 0, frame.midX - screen.maxX)
            let y = max(screen.minY - frame.midY, 0, frame.midY - screen.maxY)
            return hypot(x, y)
        }
        return screens.indices.min {
            (-overlap(screens[$0]), distance(screens[$0])) < (-overlap(screens[$1]), distance(screens[$1]))
        }
    }
}

/// The pointer's last moments in a drag, for its speed when it's let go.
struct DragTrack {
    /// Only this long before the end counts, in seconds. A pointer that had
    /// already stopped by then has no speed.
    static let window: TimeInterval = 0.1

    private var samples: [(point: CGPoint, time: TimeInterval)] = []

    mutating func add(_ point: CGPoint, at time: TimeInterval) {
        samples.removeAll { time - $0.time > Self.window }
        samples.append((point, time))
    }

    /// Points a second, for a drag that ended at `time`.
    func velocity(at time: TimeInterval) -> CGVector {
        let recent = samples.filter { time - $0.time <= Self.window }
        guard let first = recent.first, let last = recent.last, last.time > first.time else { return .zero }
        // To the end, so a pause before letting go slows it.
        let elapsed = time - first.time
        return CGVector(dx: (last.point.x - first.point.x) / elapsed, dy: (last.point.y - first.point.y) / elapsed)
    }
}
