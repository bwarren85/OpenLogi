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

    /// A click on a button's dot is never also on its neighbour's.
    @Test(arguments: [CGSize(width: 1000, height: 700), CGSize(width: 1400, height: 800)])
    func dotsToClickNeverReachEachOther(size: CGSize) throws {
        let layout = layout(size)
        let controls = Array(layout.points.keys)
        for (index, control) in controls.enumerated() {
            let radius = layout.targetRadius(for: control)
            #expect((6...18).contains(radius))
            for other in controls[(index + 1)...] {
                let a = try #require(layout.points[control]), b = try #require(layout.points[other])
                #expect(radius + layout.targetRadius(for: other) <= hypot(a.x - b.x, a.y - b.y))
            }
        }
    }

    @Test func aDotOnItsOwnIsAsEasyToClickAsItGets() {
        let marker = ControlMarker(control: .middle, x: 0.5, y: 0.5)
        let layout = ButtonMapLayout(size: CGSize(width: 1000, height: 700), aspect: 0.7, markers: [.middle: marker],
                                     heights: [.middle: 50], calloutWidth: 170)
        #expect(layout.targetRadius(for: .middle) == 18)
    }

    /// The thumb buttons are a few points apart in the smallest window.
    @Test func crowdedDotsStayLargeEnoughToHit() {
        let layout = layout(CGSize(width: 400, height: 300))
        #expect(layout.targetRadius(for: .forward) == 6)
    }

    @Test func nothingIsCoveredWhileThePanelsAreBesideTheStage() {
        let layout = layout()
        #expect(layout.points.keys.allSatisfy {
            !layout.isCalloutCovered($0, by: 0) && layout.isDotInReach($0, under: 0)
        })
    }

    @Test func panelsOverTheStageCoverTheLabelsUnderThem() {
        let layout = layout(CGSize(width: 760, height: 500))
        // The trailing callouts end at the stage's edge.
        #expect(layout.isCalloutCovered(.middle, by: 376))
        #expect(layout.isCalloutCovered(.thumbWheel, by: 376))
        #expect(!layout.isCalloutCovered(.back, by: 376))
    }

    /// A label in view still opens its editor when only its dot is under
    /// the panels.
    @Test func aLabelInViewIsNotCoveredWithItsDot() throws {
        let layout = layout(CGSize(width: 760, height: 500))
        let dot = try #require(layout.points[.back])
        let covered = layout.size.width - dot.x + 1
        #expect(!layout.isDotInReach(.back, under: covered))
        #expect(!layout.isCalloutCovered(.back, by: covered))
    }

    /// Its editor opens from its label, so a dot in view with its label
    /// under the panels would open an editor nobody can see.
    @Test func aDotInViewIsOutOfReachWithItsLabelCovered() throws {
        let layout = layout(CGSize(width: 900, height: 600))
        let dot = try #require(layout.points[.middle])
        let label = try #require(layout.callouts[.middle])
        // Panels that stop between the dot and the end of its label.
        let covered = layout.size.width - (dot.x + label.maxX) / 2
        #expect(dot.x < label.maxX)
        #expect(layout.isCalloutCovered(.middle, by: covered))
        #expect(!layout.isDotInReach(.middle, under: covered))
    }

    /// Whatever order the agent lists the controls in.
    @Test func calloutsAreReadDownOneColumnThenTheOther() throws {
        let layout = layout()
        let order = layout.reading(Array(layout.points.keys))
        let frames = try order.map { try #require(layout.callouts[$0]) }
        #expect(order.count == layout.points.count)
        for (before, after) in zip(frames, frames.dropFirst()) {
            #expect(before.minX < after.minX || (before.minX == after.minX && before.minY < after.minY))
        }
    }

    @Test func aControlWithoutAMarkerHasNoLine() {
        #expect(layout().leader(for: .hapticPanel) == nil)
    }
}
