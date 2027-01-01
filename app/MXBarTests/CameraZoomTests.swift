import CoreGraphics
import Foundation
import Testing

/// Everything that sets the zoom, against a turn of the wheel that hasn't
/// been saved yet: the last one has the last word. What's checked is what the
/// camera ends up with and what's saved for it.
@MainActor
struct CameraZoomTests {
    private let bridge = FakeBridge()
    private let model: CameraModel
    private let scroll = ScrollZoom(rest: .milliseconds(20))

    init() { model = CameraModel(bridge: bridge) }

    private func connect() async {
        bridge.save(.init(profiles: ["Desk": [.zoom: 150]]), for: "one")
        model.seen("A")
        #expect(await eventually { model.panel != nil && !model.isWorking })
    }

    /// The wheel has been still for long enough, and all it led to is done.
    private func rested() async {
        #expect(await eventually { scroll.zoom == nil })
        #expect(await eventually { !model.isWorking })
    }

    private var zoomWrites: [FakeBridge.Call] {
        bridge.writes.filter { if case .commit(.zoom, _) = $0 { true } else { false } }
    }

    private func expectZoom(_ zoom: Int32) {
        #expect(bridge.saved(for: "one").controls[.zoom] == zoom)
        #expect(bridge.live(.zoom, on: "one") == zoom)
    }

    @Test func aTurnOfTheWheelIsSavedOnceItRests() async {
        await connect()
        scroll.zoom(model, by: 1.1)
        scroll.zoom(model, by: 1.1)
        scroll.zoom(model, by: 1.1)
        #expect(scroll.zoom == 266)
        await rested()
        #expect(zoomWrites == [.commit(.zoom, 266)])
        expectZoom(266)
    }

    /// The defect: the picture was double-clicked back to its default, and
    /// 400 ms later the wheel's zoom was saved over it.
    @Test func aResetAfterTheWheelStaysReset() async {
        await connect()
        scroll.zoom(model, by: 1.5)
        model.resetFraming()
        await rested()
        #expect(zoomWrites == [.commit(.zoom, 100)])
        expectZoom(100)
    }

    @Test func aProfileAfterTheWheelStaysAsItIs() async {
        await connect()
        scroll.zoom(model, by: 1.5)
        model.applyProfile("Desk")
        await rested()
        #expect(zoomWrites.isEmpty)
        expectZoom(150)
    }

    /// The zoom was still gliding as the profile was chosen.
    @Test func aProfileEndsTheGlide() async {
        await connect()
        model.drag(.zoom, to: 400, on: model.connection)
        #expect(model.glide())
        model.applyProfile("Desk")
        #expect(await eventually { !model.isWorking })
        #expect(!model.glide())
        expectZoom(150)
    }

    /// Still held as the wheel's time comes, and then let go.
    @Test func aSliderAfterTheWheelHasTheLastWord() async {
        await connect()
        scroll.zoom(model, by: 1.5)
        model.drag(.zoom, to: 120, on: model.connection)
        await rested()
        #expect(zoomWrites.isEmpty)
        model.commit(.zoom, 120, on: model.connection)
        await rested()
        #expect(zoomWrites == [.commit(.zoom, 120)])
        expectZoom(120)
    }

    @Test func aPinchAfterTheWheelHasTheLastWord() async {
        await connect()
        scroll.zoom(model, by: 1.5)
        var hold = FramingHold()
        let connection = model.connection
        let isFollowed = hold.moved(.pinch, from: .zero, on: connection)
        #expect(isFollowed)
        hold.sent(130, to: .zoom, by: .pinch)
        model.drag(.zoom, to: 130, on: connection)
        await rested()
        #expect(zoomWrites.isEmpty)
        for (control, value) in hold.ended(.pinch, on: connection) { model.commit(control, value) }
        await rested()
        #expect(zoomWrites == [.commit(.zoom, 130)])
        expectZoom(130)
    }

    /// Moving the picture isn't zooming it, so both are saved.
    @Test func movingThePictureLeavesTheWheelsZoom() async {
        await connect()
        scroll.zoom(model, by: 1.5)
        model.commit(.pan, 3600)
        await rested()
        #expect(bridge.saved(for: "one").controls == [.pan: 3600, .zoom: 300])
    }

    /// The next turn starts from the camera's zoom, not the one given up.
    @Test func theWheelStartsAgainFromWhatReplacedIt() async {
        await connect()
        scroll.zoom(model, by: 1.5)
        model.commit(.zoom, 120)
        #expect(await eventually { !model.isWorking })
        scroll.zoom(model, by: 1.5)
        #expect(scroll.zoom == 180)
        await rested()
        #expect(zoomWrites == [.commit(.zoom, 120), .commit(.zoom, 180)])
    }

    /// Another tab, or the window closed: saved at once, and only once.
    @Test func leavingThePageSavesTheWheelsZoomOnce() async throws {
        await connect()
        scroll.zoom(model, by: 1.5)
        scroll.stop()
        await rested()
        scroll.stop()
        try await Task.sleep(for: .milliseconds(60))
        #expect(await eventually { !model.isWorking })
        #expect(zoomWrites == [.commit(.zoom, 300)])
        expectZoom(300)
    }

    @Test(arguments: [false, true])
    func leavingAfterAResetKeepsTheReset(isSavingFirst: Bool) async {
        await connect()
        scroll.zoom(model, by: 1.5)
        model.resetFraming()
        scroll.stop(saving: isSavingFirst)
        await rested()
        expectZoom(100)
    }

    @Test func anotherCameraGetsNoneOfIt() async {
        await connect()
        scroll.zoom(model, by: 1.5)
        bridge.plug("two")
        model.seen("B")
        await rested()
        #expect(zoomWrites.isEmpty)
        #expect(bridge.saved(for: "two") == .init())
    }
}
