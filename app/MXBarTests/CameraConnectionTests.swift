import CoreGraphics
import Foundation
import Testing

/// `FramingHold` by reference, so an answer can be expected as it's given.
private final class Hand {
    private var hold = FramingHold()

    func moved(_ gesture: FramingHold.Gesture, from origin: CGPoint, on connection: FramingHold.Connection) -> Bool {
        hold.moved(gesture, from: origin, on: connection)
    }
    func start(_ gesture: FramingHold.Gesture, current: [Control: Int32]) -> [Control: Int32] {
        hold.start(gesture, current: current)
    }
    func sent(_ value: Int32, to control: Control, by gesture: FramingHold.Gesture) {
        hold.sent(value, to: control, by: gesture)
    }
    func ended(_ gesture: FramingHold.Gesture, on connection: FramingHold.Connection) -> [Control: Int32] {
        hold.ended(gesture, on: connection)
    }
    func finishAll(on connection: FramingHold.Connection) -> [Control: Int32] { hold.finishAll(on: connection) }
    func isDragging(on connection: FramingHold.Connection) -> Bool { hold.isDragging(on: connection) }
}

/// The Brio replaced under a hand that's still moving, or under calls still
/// waiting: nothing meant for one connection reaches the next. `CameraModel`
/// runs as it does in the app, on a bridge that isn't one.
@MainActor
struct CameraConnectionTests {
    private let bridge = FakeBridge()
    private let model: CameraModel

    init() { model = CameraModel(bridge: bridge) }

    /// How one camera gives way to the next.
    enum Change: CaseIterable {
        /// Away on the KVM and back, under the same id.
        case awayAndBack
        /// Moved to another port between two of the agent's scans.
        case anotherID
    }

    private func connect() async {
        model.seen("A")
        #expect(await eventually { model.panel != nil && !model.isWorking })
    }

    private func replace(_ change: Change) {
        switch change {
        case .awayAndBack:
            model.seen(nil)
            model.seen("A")
        case .anotherID:
            model.seen("B")
        }
    }

    private func settled() async -> Bool { await eventually { !model.isWorking } }

    /// What the picture's gestures do with what they have to save.
    private func save(_ values: [Control: Int32]) { values.forEach { model.commit($0, $1) } }

    // MARK: Gestures

    @Test(arguments: Change.allCases, [FramingHold.Gesture.drag, .pinch])
    func aGestureHeldThroughAChangeOfCameraSavesNothing(change: Change, gesture: FramingHold.Gesture) async {
        await connect()
        let hold = Hand()
        let origin = CGPoint(x: 10, y: 10)
        #expect(hold.moved(gesture, from: origin, on: model.connection))
        for control in gesture == .drag ? [Control.pan, .tilt] : [.zoom] { hold.sent(300, to: control, by: gesture) }

        replace(change)
        #expect(await eventually { model.panel != nil && !model.isWorking })
        // The new camera's settings are read, and the hand is still moving.
        #expect(!hold.moved(gesture, from: origin, on: model.connection))
        #expect(!hold.isDragging(on: model.connection))
        save(hold.ended(gesture, on: model.connection))
        #expect(await settled())
        #expect(bridge.writes.isEmpty)

        // The next one is for the camera that's there.
        #expect(hold.moved(gesture, from: CGPoint(x: 20, y: 10), on: model.connection))
        hold.sent(250, to: .zoom, by: gesture)
        save(hold.ended(gesture, on: model.connection))
        #expect(await settled())
        #expect(bridge.writes == [.commit(.zoom, 250)])
    }

    /// The window closes, or another tab is chosen, after the change and
    /// before the hand lets go.
    @Test(arguments: Change.allCases)
    func closingTheWindowAfterAChangeOfCameraSavesNothing(change: Change) async {
        await connect()
        let hold = Hand()
        _ = hold.moved(.drag, from: .zero, on: model.connection)
        hold.sent(3600, to: .pan, by: .drag)
        replace(change)
        save(hold.finishAll(on: model.connection))
        #expect(await settled())
        #expect(bridge.writes.isEmpty)
    }

    @Test func closingTheWindowOnTheSameCameraSavesTheGestureOnce() async {
        await connect()
        let hold = Hand()
        _ = hold.moved(.drag, from: .zero, on: model.connection)
        hold.sent(3600, to: .pan, by: .drag)
        hold.sent(7200, to: .pan, by: .drag)
        // The agent reporting the same camera again changes nothing.
        model.seen("A")
        save(hold.finishAll(on: model.connection))
        // Moving on, letting go and closing again add nothing.
        #expect(!hold.moved(.drag, from: .zero, on: model.connection))
        save(hold.ended(.drag, on: model.connection))
        save(hold.finishAll(on: model.connection))
        #expect(await settled())
        #expect(bridge.writes == [.commit(.pan, 7200)])
    }

    /// A pinch leaves the pointer where it was, so the next often begins at
    /// the same point. The view says an interrupted one is over, as it says
    /// of one let go; sometimes both.
    @Test(arguments: [false, true])
    func aPinchAtTheSamePointAfterAnInterruptedOneCounts(isFinishedFirst: Bool) async {
        await connect()
        let hold = Hand()
        _ = hold.moved(.pinch, from: .zero, on: model.connection)
        hold.sent(300, to: .zoom, by: .pinch)
        if isFinishedFirst { save(hold.finishAll(on: model.connection)) } else { replace(.awayAndBack) }
        save(hold.ended(.pinch, on: model.connection))
        save(hold.ended(.pinch, on: model.connection))
        #expect(await settled())
        #expect(bridge.writes == (isFinishedFirst ? [.commit(.zoom, 300)] : []))
        #expect(hold.moved(.pinch, from: .zero, on: model.connection))
    }

    @Test func aGestureKeepsTheValuesItBeganFrom() {
        let hold = Hand()
        #expect(hold.moved(.drag, from: .zero, on: model.connection))
        #expect(!hold.isDragging(on: model.connection))
        #expect(hold.start(.drag, current: [.pan: 100]) == [.pan: 100])
        #expect(hold.start(.drag, current: [.pan: 900]) == [.pan: 100])
        #expect(hold.isDragging(on: model.connection))
        // A new one, though the last never said it ended.
        #expect(hold.moved(.drag, from: CGPoint(x: 1, y: 0), on: model.connection))
        #expect(hold.start(.drag, current: [.pan: 900]) == [.pan: 900])
    }

    // MARK: The wheel and the sliders

    @Test(arguments: Change.allCases)
    func aZoomWaitingForTheWheelToRestIsNotSavedToAnotherCamera(change: Change) async throws {
        await connect()
        let scroll = ScrollZoom(rest: .milliseconds(20))
        let connection = model.connection
        scroll.zoomed(to: 300) { model.commit(.zoom, $0, on: connection) }
        replace(change)
        #expect(await eventually { scroll.zoom == nil })
        #expect(await settled())
        #expect(bridge.writes.isEmpty)
    }

    @Test func aZoomIsSavedToTheCameraItWasMadeOn() async {
        await connect()
        let scroll = ScrollZoom(rest: .milliseconds(20))
        let connection = model.connection
        scroll.zoomed(to: 300) { model.commit(.zoom, $0, on: connection) }
        #expect(await eventually { bridge.writes == [.commit(.zoom, 300)] })
    }

    /// A slider or gesture that goes on sending live values.
    @Test(arguments: Change.allCases)
    func liveValuesForTheCameraBeforeAreNotSent(change: Change) async throws {
        await connect()
        let connection = model.connection
        replace(change)
        #expect(await settled())
        model.drag(.zoom, to: 400, on: connection)
        // Several of the glide's ticks.
        try await Task.sleep(for: .milliseconds(150))
        #expect(!bridge.calls.contains { if case .preview = $0 { true } else { false } })
    }

    @Test func liveValuesForTheCameraThatIsThereAreSent() async {
        await connect()
        model.drag(.zoom, to: 400, on: model.connection)
        #expect(await eventually { bridge.calls.contains { if case .preview = $0 { true } else { false } } })
    }

    // MARK: Calls already waiting

    /// The read holds the queue, the writes wait behind it, and the camera is
    /// replaced before their turn.
    @Test(arguments: Change.allCases)
    func aWriteStillWaitingWhenTheCameraChangesIsNotMade(change: Change) async {
        await connect()
        let door = bridge.hold(.cameraPanel)
        model.refresh()
        #expect(await eventually { door.hasArrived })
        model.commit(.zoom, 300)
        model.setAuto(.focus, on: true)
        replace(change)
        door.open()
        #expect(await settled())
        #expect(bridge.writes.isEmpty)
        #expect(bridge.count(.setAuto) == 0)
        // The new camera was read, and its settings are on show.
        #expect(model.panel != nil)
        #expect(model.problem == nil)
    }

    /// A live value waits in the same queue.
    @Test func aLiveValueStillWaitingWhenTheCameraChangesIsNotSent() async throws {
        await connect()
        let door = bridge.hold(.cameraPanel)
        model.refresh()
        #expect(await eventually { door.hasArrived })
        model.drag(.zoom, to: 400, on: model.connection)
        // Long enough for the glide to have queued one.
        try await Task.sleep(for: .milliseconds(150))
        replace(.anotherID)
        door.open()
        #expect(await settled())
        #expect(!bridge.calls.contains { if case .preview = $0 { true } else { false } })
    }

    /// What can't be helped from here: a write already inside the bridge is
    /// made. Its answer still changes nothing.
    @Test func aWriteAlreadyInTheBridgeGoesThroughAndItsAnswerIsDropped() async {
        await connect()
        let door = bridge.hold(.commit(.zoom, 300))
        model.commit(.zoom, 300)
        #expect(await eventually { door.hasArrived })
        model.seen(nil)
        door.open()
        #expect(await settled())
        #expect(bridge.writes == [.commit(.zoom, 300)])
        #expect(model.panel == nil)
    }

    /// Renaming a saved profile isn't the camera's, so it isn't lost.
    @Test func aProfileRenamedAsTheCameraChangesIsStillRenamed() async {
        await connect()
        let door = bridge.hold(.cameraPanel)
        model.refresh()
        #expect(await eventually { door.hasArrived })
        model.renameProfile("Desk", to: "Office")
        replace(.anotherID)
        door.open()
        #expect(await settled())
        #expect(bridge.count(.rename) == 1)
    }
}
