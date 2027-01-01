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
        /// A different camera, with settings of its own, and no gap.
        case anotherCamera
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
        case .anotherCamera:
            bridge.plug("two")
            model.seen("B")
        }
    }

    private func settled() async -> Bool { await eventually { !model.isWorking } }

    /// Holds the camera's queue with a read, for calls to wait behind.
    private func busyQueue() async -> FakeBridge.Door {
        let door = bridge.hold(.cameraPanel)
        model.refresh()
        #expect(await eventually { door.hasArrived })
        return door
    }

    private var sendsLive: Bool { bridge.calls.contains { if case .preview = $0 { true } else { false } } }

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
    /// the same point. This covers what follows from being told a pinch is
    /// over. That SwiftUI says so of an interrupted one is for the desk.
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

    /// A slider or gesture that goes on sending live values. The glide's
    /// tick is taken here, so nothing hangs on a timer.
    @Test(arguments: Change.allCases)
    func liveValuesForTheCameraBeforeAreNotSent(change: Change) async {
        await connect()
        let connection = model.connection
        replace(change)
        #expect(await settled())
        model.drag(.zoom, to: 400, on: connection)
        #expect(!model.glide())
        // Anything sent would be done before this is.
        model.refresh()
        #expect(await settled())
        #expect(!sendsLive)
    }

    @Test func liveValuesForTheCameraThatIsThereAreSent() async {
        await connect()
        model.drag(.zoom, to: 400, on: model.connection)
        #expect(model.glide())
        model.refresh()
        #expect(await settled())
        #expect(sendsLive)
    }

    // MARK: Calls already waiting

    /// The read holds the queue, the writes wait behind it, and the camera is
    /// replaced before their turn.
    @Test(arguments: Change.allCases)
    func aWriteStillWaitingWhenTheCameraChangesIsNotMade(change: Change) async {
        await connect()
        let door = await busyQueue()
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
    @Test(arguments: Change.allCases)
    func aLiveValueStillWaitingWhenTheCameraChangesIsNotSent(change: Change) async {
        await connect()
        let door = await busyQueue()
        model.drag(.zoom, to: 400, on: model.connection)
        #expect(model.glide())
        replace(change)
        door.open()
        #expect(await settled())
        #expect(!sendsLive)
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

    // MARK: What's saved for each camera

    private static let hd = PreviewMode(width: 1280, height: 720, fps: 30)
    private static let uhd = PreviewMode(width: 3840, height: 2160, fps: 30)

    /// A change to what's saved for a camera, and nothing else.
    enum SavedChange: CaseIterable { case delete, rename, previewMode }

    /// Two cameras with a profile of the same name, each its own.
    private func saveBoth() {
        bridge.save(.init(profiles: ["Desk": [.zoom: 150]], previewMode: Self.hd), for: "one")
        bridge.save(.init(profiles: ["Desk": [.zoom: 350]], previewMode: Self.hd), for: "two")
    }

    private func make(_ change: SavedChange) {
        switch change {
        case .delete: model.deleteProfile("Desk")
        case .rename: model.renameProfile("Desk", to: "Office")
        case .previewMode: model.setPreviewMode(Self.uhd)
        }
    }

    /// The defect: the bridge looks for the camera as it runs the call, so
    /// deleting one camera's Desk deleted the other's.
    @Test(arguments: SavedChange.allCases, Change.allCases)
    func aSavedChangeStillWaitingIsMadeToNoCamera(saved: SavedChange, change: Change) async {
        saveBoth()
        let before = (bridge.saved(for: "one"), bridge.saved(for: "two"))
        await connect()
        let door = await busyQueue()
        make(saved)
        replace(change)
        door.open()
        #expect(await settled())
        #expect(bridge.saved(for: "one") == before.0)
        #expect(bridge.saved(for: "two") == before.1)
        // The camera that's there is on show, with its profile.
        #expect(model.panel?.profiles.map(\.id) == ["Desk"])
        #expect(model.problem == nil)
    }

    /// Gone, and not back: nothing changes, nothing is left working, and the
    /// change is not made when the camera returns.
    @Test(arguments: SavedChange.allCases)
    func aSavedChangeStillWaitingWhenTheCameraGoesIsNotMade(saved: SavedChange) async {
        saveBoth()
        let before = bridge.saved(for: "one")
        await connect()
        let door = await busyQueue()
        make(saved)
        bridge.plug(nil)
        model.seen(nil)
        door.open()
        #expect(await settled())
        #expect(model.panel == nil)
        #expect(model.problem == nil)
        bridge.plug("one")
        await connect()
        #expect(bridge.saved(for: "one") == before)
        #expect(model.panel?.profiles.map(\.id) == ["Desk"])
    }

    @Test func savedChangesAreMadeToTheCameraTheyAreFor() async {
        saveBoth()
        let other = bridge.saved(for: "two")
        await connect()
        // The agent reporting the same camera again is no change of camera.
        let door = await busyQueue()
        make(.rename)
        make(.previewMode)
        model.seen("A")
        door.open()
        #expect(await settled())
        #expect(bridge.saved(for: "one") == .init(profiles: ["Office": [.zoom: 150]], previewMode: Self.uhd))
        model.deleteProfile("Office")
        #expect(await settled())
        #expect(bridge.saved(for: "one").profiles.isEmpty)
        #expect(model.panel?.profiles.isEmpty == true)
        #expect(bridge.saved(for: "two") == other)
    }

    /// What can't be helped from here: a deletion already inside the bridge
    /// is made, to the camera it was for. Its answer changes nothing.
    @Test func aDeletionAlreadyInTheBridgeIsMadeToItsOwnCamera() async {
        saveBoth()
        await connect()
        let door = bridge.hold(.delete)
        make(.delete)
        #expect(await eventually { door.hasArrived })
        replace(.anotherCamera)
        door.open()
        #expect(await settled())
        #expect(bridge.saved(for: "one").profiles.isEmpty)
        #expect(bridge.saved(for: "two").profiles.keys.sorted() == ["Desk"])
        #expect(model.panel?.profiles.map(\.id) == ["Desk"])
    }
}
