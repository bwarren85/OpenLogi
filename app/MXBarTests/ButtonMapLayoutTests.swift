import CoreGraphics
import Testing

/// Where the button map puts the render, the callouts and their lines.
struct ButtonMapLayoutTests {
    /// Three buttons close together on the render's left, as the MX Master
    /// 4's thumb buttons are, and two on its right.
    private static let markers: [MouseControl: ControlMarker] = [
        .gestureButton: ControlMarker(control: .gestureButton, x: 0.30, y: 0.30),
        .forward: ControlMarker(control: .forward, x: 0.33, y: 0.36),
        .back: ControlMarker(control: .back, x: 0.36, y: 0.42),
        .middle: ControlMarker(control: .middle, x: 0.60, y: 0.20),
        .thumbWheel: ControlMarker(control: .thumbWheel, x: 0.55, y: 0.45),
    ]

    private func layout(_ size: CGSize = CGSize(width: 1000, height: 700), height: CGFloat = 50) -> ButtonMapLayout {
        ButtonMapLayout(size: size, aspect: 0.7, markers: Self.markers,
                        heights: Self.markers.mapValues { _ in height }, calloutWidth: 170)
    }

    @Test func theRenderKeepsItsShapeInTheMiddle() {
        let layout = layout()
        #expect(abs(layout.image.width / layout.image.height - 0.7) < 0.001)
        #expect(abs(layout.image.midX - 500) < 0.001)
        #expect(abs(layout.image.midY - 350) < 0.001)
    }

    @Test func eachButtonIsWhereItsMarkerSaysOnTheRender() throws {
        let layout = layout()
        let point = try #require(layout.points[.middle])
        #expect(abs(point.x - (layout.image.minX + 0.60 * layout.image.width)) < 0.001)
        #expect(abs(point.y - (layout.image.minY + 0.20 * layout.image.height)) < 0.001)
    }

    @Test func calloutsSitOnTheirButtonsSide() throws {
        let layout = layout()
        for control in [MouseControl.gestureButton, .forward, .back] {
            #expect(try #require(layout.callouts[control]).maxX <= layout.image.minX)
        }
        for control in [MouseControl.middle, .thumbWheel] {
            #expect(try #require(layout.callouts[control]).minX >= layout.image.maxX)
        }
    }

    @Test(arguments: [CGSize(width: 1000, height: 700), CGSize(width: 680, height: 400), CGSize(width: 1400, height: 800)])
    func calloutsNeverOverlapOrLeaveTheStage(size: CGSize) {
        let layout = layout(size, height: 64)
        let frames = Array(layout.callouts.values)
        for (index, frame) in frames.enumerated() {
            #expect(frame.minY >= 0)
            #expect(frame.maxY <= size.height + 0.001)
            for other in frames[(index + 1)...] {
                #expect(!frame.insetBy(dx: 0, dy: 0.5).intersects(other))
            }
        }
    }

    @Test func aLineLeavesItsCalloutOnTheRendersSideAndEndsOnTheButton() throws {
        let layout = layout()
        let left = try #require(layout.leader(for: .back))
        #expect(left.from.x == layout.callouts[.back]?.maxX)
        #expect(left.to == layout.points[.back])
        #expect(left.bend > 0)
        let right = try #require(layout.leader(for: .middle))
        #expect(right.from.x == layout.callouts[.middle]?.minX)
        #expect(right.bend < 0)
    }

    @Test func aControlWithoutAMarkerHasNoLine() {
        #expect(layout().leader(for: .hapticPanel) == nil)
    }
}
