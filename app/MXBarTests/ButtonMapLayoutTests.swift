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
                        labels: Self.markers.mapValues { _ in ButtonMapLayout.Label(full: height) },
                        calloutWidth: 170)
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
                                     labels: [.middle: .init(full: 50)], calloutWidth: 170)
        #expect(layout.targetRadius(for: .middle) == 18)
    }

    /// Buttons closer together than two of the least radius, which the MX
    /// Master 4's never are in a window it can have: each gets less than the
    /// least, and a click is still on one button only.
    @Test func dotsTooCloseForTheLeastRadiusShareTheGapBetweenThem() throws {
        let layout = layout(CGSize(width: 400, height: 300))
        let forward = try #require(layout.points[.forward]), back = try #require(layout.points[.back])
        let apart = hypot(forward.x - back.x, forward.y - back.y)
        #expect(apart < 12)
        #expect(layout.targetRadius(for: .forward) + layout.targetRadius(for: .back) <= apart)
        #expect(layout.targetRadius(for: .forward) > 0)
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

/// The MX Master 4 as its render marks it: four buttons down the left of the
/// picture and three down the right, with whatever their labels have to say.
struct ButtonMapCrowdingTests {
    /// From the render's own metadata (636 × 1024).
    private static let aspect = 636.0 / 1024.0
    private static let markers: [MouseControl: ControlMarker] = [
        .middle: ControlMarker(control: .middle, x: 0.755, y: 0.19),
        .modeShift: ControlMarker(control: .modeShift, x: 0.805, y: 0.395),
        .thumbWheel: ControlMarker(control: .thumbWheel, x: 0.565, y: 0.564),
        .forward: ControlMarker(control: .forward, x: 0.425, y: 0.47),
        .back: ControlMarker(control: .back, x: 0.473, y: 0.60),
        .gestureButton: ControlMarker(control: .gestureButton, x: 0.386, y: 0.361),
        .hapticPanel: ControlMarker(control: .hapticPanel, x: 0.304, y: 0.489),
    ]
    private static let left: [MouseControl] = [.gestureButton, .forward, .hapticPanel, .back]
    private static let right: [MouseControl] = [.middle, .modeShift]
    /// A press and four swipes, and its shorter form.
    private static let gesture = ButtonMapLayout.Label(full: 115, compact: 62)

    /// The map at the window's smallest (720 × 540 gives it 382 pt; 360 is
    /// the least it's ever given), at 700 tall, and at the window's usual size.
    static let sizes = [CGSize(width: 672, height: 360), CGSize(width: 672, height: 382),
                        CGSize(width: 880, height: 542), CGSize(width: 1076, height: 737)]

    /// `gestures` hold a press and four swipes; every other button's label is
    /// `plain` tall, and the thumb wheel's is two lines and `wheel` tall.
    private func layout(_ size: CGSize, gestures: Set<MouseControl>, plain: CGFloat = 50,
                        wheel: CGFloat = 64) -> ButtonMapLayout {
        var labels = Self.markers.mapValues { _ in ButtonMapLayout.Label(full: plain) }
        for control in gestures { labels[control] = Self.gesture }
        labels[.thumbWheel] = .init(full: wheel)
        return ButtonMapLayout(size: size, aspect: Self.aspect, markers: Self.markers, labels: labels,
                               calloutWidth: 170)
    }

    /// Every choice of which of the six buttons have gestures.
    private static var everyMix: [Set<MouseControl>] {
        let controls = left + right
        return (0..<(1 << controls.count)).map { bits in
            Set(controls.indices.filter { bits & (1 << $0) != 0 }.map { controls[$0] })
        }
    }

    /// The defect: three or four gesture labels down the left of a short
    /// window were stacked on each other at the top.
    @Test(arguments: sizes, [50, 62, 65, 77] as [CGFloat])
    func labelsNeverOverlapOrLeaveTheMap(size: CGSize, plain: CGFloat) {
        for gestures in Self.everyMix {
            // 79: the thumb wheel's two lines and the app's note.
            let layout = layout(size, gestures: gestures, plain: plain, wheel: plain > 62 ? 79 : 64)
            let frames = Array(layout.callouts.values)
            #expect(frames.count == Self.markers.count)
            var isSound = true
            for (index, frame) in frames.enumerated() {
                if frame.minY < -0.001 || frame.maxY > size.height + 0.001 { isSound = false }
                for other in frames[(index + 1)...] where frame.insetBy(dx: 0, dy: 0.5).intersects(other) {
                    isSound = false
                }
            }
            #expect(isSound, "\(gestures.count) gesture buttons at \(size.height) pt: \(layout.callouts)")
        }
    }

    @Test func aColumnThatFitsKeepsItsLabelsWhole() {
        // The usual window, every button a gesture.
        let roomy = layout(Self.sizes[3], gestures: Set(Self.left + Self.right))
        #expect(roomy.compact.isEmpty)
        #expect(roomy.callouts[.gestureButton]?.height == 115)
        // The smallest, as the mouse arrives: one gesture button.
        let usual = layout(Self.sizes[0], gestures: [.gestureButton])
        #expect(usual.compact.isEmpty)
        // And with two.
        #expect(layout(Self.sizes[0], gestures: [.gestureButton, .hapticPanel]).compact.isEmpty)
    }

    @Test func aColumnTooTallForTheMapUsesTheShorterLabels() {
        let gestures: Set<MouseControl> = [.gestureButton, .forward, .hapticPanel]
        let crowded = layout(Self.sizes[0], gestures: gestures)
        #expect(crowded.compact == gestures)
        #expect(crowded.callouts[.gestureButton]?.height == 62)
        // A label with no shorter form is left as it is.
        #expect(crowded.callouts[.back]?.height == 50)
    }

    @Test func onlyTheCrowdedColumnIsShortened() {
        let crowded = layout(Self.sizes[0], gestures: Set(Self.left + [.middle]))
        #expect(crowded.compact == Set(Self.left))
        #expect(crowded.callouts[.middle]?.height == 115)
    }

    /// The sizes the map has, and two narrower than any: 496 pt is what it
    /// would have with the settings beside it at 920 pt, which a mouse's page
    /// no longer does below 1060. The render is then 124 pt wide, and Back
    /// and the thumb wheel 13.5 pt apart.
    @Test(arguments: sizes + [CGSize(width: 496, height: 360), CGSize(width: 496, height: 737)])
    func aClickOnOneButtonsDotIsNeverOnItsNeighbours(size: CGSize) throws {
        let layout = layout(size, gestures: [])
        let controls = Array(layout.points.keys)
        for (index, control) in controls.enumerated() {
            let radius = layout.targetRadius(for: control)
            #expect(radius >= 6)
            for other in controls[(index + 1)...] {
                let a = try #require(layout.points[control]), b = try #require(layout.points[other])
                #expect(radius + layout.targetRadius(for: other) <= hypot(a.x - b.x, a.y - b.y),
                        "\(control) and \(other) at \(size)")
            }
        }
    }

    /// Nothing the map is ever given, but the rule shouldn't depend on it: a
    /// column with no room runs off the bottom, and still doesn't stack.
    @Test func aColumnThatCantFitRunsOffTheBottomWithoutStacking() {
        let layout = layout(CGSize(width: 672, height: 200), gestures: Set(Self.left))
        let frames = Self.left.compactMap { layout.callouts[$0] }.sorted { $0.minY < $1.minY }
        #expect(frames.first?.minY == 0)
        for (above, below) in zip(frames, frames.dropFirst()) {
            #expect(below.minY >= above.maxY)
        }
    }
}

/// How tall a callout is for what it says.
struct ButtonMapLabelTests {
    private static let swipes: [DirectionAction] = [
        (Direction.click, "Mission Control"), (.up, "Launchpad"), (.down, "App Exposé"),
        (.left, "Previous Desktop"), (.right, "Next Desktop"),
    ].map { DirectionAction(direction: $0.0, action: ButtonFixture.action($0.1)) }

    private func label(_ binding: ControlBinding, _ control: MouseControl = .gestureButton, own: String? = nil,
                       inApp: Bool = false) -> ButtonMapLayout.Label {
        ButtonMapLayout.label(for: ControlSummary(ButtonFixture.control(control, binding, own: own), inApp: inApp))
    }

    @Test func aPressAndFourSwipesHasAShorterForm() {
        #expect(label(.gesture(directions: Self.swipes)) == .init(full: 115, compact: 62))
    }

    @Test func aShortLabelHasNone() {
        #expect(label(.single(action: ButtonFixture.action("Back")), .back) == .init(full: 50))
        #expect(label(.gesture(directions: Array(Self.swipes.prefix(2)))).compact == nil)
        let wheel = ControlBinding.thumbWheel(up: ButtonFixture.action("Scroll Left"),
                                              down: ButtonFixture.action("Scroll Right"))
        #expect(label(wheel, .thumbWheel) == .init(full: 64))
    }

    @Test func longTextTakesASecondLineAndAnAppsNoteAThird() {
        let long = ControlBinding.single(action: ButtonFixture.action("Keyboard Shortcut: Shift Command 4"))
        #expect(label(long, .back).full == 62)
        #expect(label(.single(action: ButtonFixture.action("Back")), .back, own: "Forward", inApp: true).full == 65)
    }

    @Test func theShorterFormLeadsWithThePressAndCountsTheSwipes() throws {
        let summary = ControlSummary(ButtonFixture.control(.gestureButton, .gesture(directions: Self.swipes)),
                                     inApp: false)
        let compact = try #require(summary.compact)
        #expect(compact.lead.text == "Mission Control")
        #expect(compact.more == "and 4 swipes")
        // Nothing is lost to VoiceOver or the help tag.
        #expect(summary.spoken.contains("Swipe right: Next Desktop"))
    }

    /// Defensive: the bridge sends a press with every set of swipes.
    @Test func swipesWithoutThePressTheBridgeAlwaysSendsAreCountedAsMore() throws {
        let binding = ControlBinding.gesture(directions: Array(Self.swipes.dropFirst()))
        let compact = try #require(ControlSummary(ButtonFixture.control(.gestureButton, binding), inApp: false).compact)
        #expect(compact.lead.text == "Launchpad")
        #expect(compact.more == "and 3 more")
    }
}
