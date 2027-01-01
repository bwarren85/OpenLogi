import Foundation
import Testing

/// The resolution the preview opens at, with what the camera reports and what
/// the owner picks arriving out of step. `CameraModel` runs as it does in the
/// app; `request` stands for the preview, and follows it as the preview does.
@MainActor
struct PreviewPreferenceTests {
    private static let hd = PreviewMode(width: 1280, height: 720, fps: 30)
    private static let fullHD = PreviewMode(width: 1920, height: 1080, fps: 30)
    private static let uhd = PreviewMode(width: 3840, height: 2160, fps: 30)

    private final class Preview {
        var request = PreviewRequest()
    }

    private let bridge = FakeBridge()
    private let model: CameraModel
    private let preview = Preview()

    init() {
        model = CameraModel(bridge: bridge)
        model.onPreviewMode = { [preview] in preview.request.mode = $0 }
        bridge.save(.init(previewMode: Self.hd), for: "one")
    }

    /// As the Format menus do.
    private func pick(_ mode: PreviewMode) {
        preview.request.pick(mode, isShowing: true)
        model.setPreviewMode(mode)
    }

    private var saved: PreviewMode? { bridge.saved(for: "one").previewMode }
    private func settled() async -> Bool { await eventually { !model.isWorking } }

    /// A read that has the old resolution in hand and hasn't answered yet.
    private func readUnderWay() async -> FakeBridge.Door {
        let door = bridge.hold(.cameraPanel)
        model.seen("A")
        #expect(await eventually { door.hasArrived })
        return door
    }

    @Test func theSavedResolutionIsTakenUp() async {
        model.seen("A")
        #expect(await settled())
        #expect(preview.request.mode == Self.hd)
    }

    /// The defect: 4K picked while the settings were being read. They said
    /// 720p, which the preview then reopened at although 4K was saved.
    @Test func aReadFromBeforeAPickDoesNotUndoIt() async {
        let door = await readUnderWay()
        pick(Self.uhd)
        door.open()
        #expect(await settled())
        #expect(await eventually { saved == Self.uhd })
        #expect(preview.request.mode == Self.uhd)
        // And one from after agrees.
        model.refresh()
        #expect(await settled())
        #expect(preview.request.mode == Self.uhd)
    }

    @Test func theLastOfSeveralPicksStands() async {
        let door = await readUnderWay()
        pick(Self.uhd)
        pick(Self.fullHD)
        // A change that answers with the settings as they are between picks.
        model.commit(.zoom, 150)
        pick(Self.hd)
        pick(Self.uhd)
        door.open()
        #expect(await settled())
        #expect(await eventually { bridge.calls.last == .setPreviewMode(Self.uhd) && saved == Self.uhd })
        #expect(preview.request.mode == Self.uhd)
    }

    /// Nothing was saved, so the next start is at what is, and the page says
    /// why.
    @Test func aPickThatIsNotSavedGivesWayToWhatIs() async {
        let door = await readUnderWay()
        bridge.failWrites()
        pick(Self.uhd)
        door.open()
        #expect(await eventually { model.problem != nil })
        #expect(saved == Self.hd)
        #expect(preview.request.mode == Self.hd)

        // The next that works clears it.
        bridge.failWrites(false)
        pick(Self.fullHD)
        #expect(await eventually { model.problem == nil })
        #expect(saved == Self.fullHD)
        #expect(preview.request.mode == Self.fullHD)
        // Which is then what a failure goes back to.
        bridge.failWrites()
        pick(Self.uhd)
        #expect(await eventually { model.problem != nil })
        #expect(preview.request.mode == Self.fullHD)
    }

    /// An earlier pick's failure says nothing about the one after it.
    @Test func aPicksFailureLeavesALaterOneAlone() {
        var preference = PreviewPreference()
        _ = preference.read(Self.hd, asked: preference.now)
        let first = preference.picked(), second = preference.picked()
        #expect(preference.failed(first) == nil)
        #expect(preference.failed(second) == .some(Self.hd))
    }

    /// A camera that has never been read: there's nothing to go back to.
    @Test func withNothingKnownAPickIsKept() {
        var preference = PreviewPreference()
        let pick = preference.picked()
        #expect(preference.failed(pick) == nil)
        let afterChange = preference.connectionChanged()
        #expect(afterChange == nil)
    }

    /// The camera went with the pick still waiting to be saved: it's dropped,
    /// and the next start, as the camera comes back, is at what's saved.
    @Test func aPickLostWithTheCameraIsForgotten() async {
        model.seen("A")
        #expect(await settled())
        let door = bridge.hold(.cameraPanel)
        model.refresh()
        #expect(await eventually { door.hasArrived })
        pick(Self.uhd)
        model.seen(nil)
        #expect(preview.request.mode == Self.hd)
        model.seen("A")
        door.open()
        #expect(await settled())
        #expect(saved == Self.hd)
        #expect(preview.request.mode == Self.hd)
    }

    /// The camera went as the pick was being saved. It was saved, so the next
    /// start is at it, though the answer came after the camera had gone.
    @Test func aPickSavedAsTheCameraWentIsKept() async {
        model.seen("A")
        #expect(await settled())
        let door = bridge.hold(.setPreviewMode(Self.uhd))
        pick(Self.uhd)
        #expect(await eventually { door.hasArrived })
        bridge.plug(nil)
        model.seen(nil)
        door.open()
        #expect(await eventually { saved == Self.uhd })
        // This read fails, after the save has answered.
        model.refresh()
        #expect(await settled())
        // What the preview starts at, before the camera has been read.
        bridge.plug("one")
        let read = bridge.hold(.cameraPanel)
        model.seen("A")
        #expect(preview.request.mode == Self.uhd)
        read.open()
        #expect(await settled())
        #expect(preview.request.mode == Self.uhd)
    }

    @Test func anotherCameraBringsItsOwn() async {
        bridge.save(.init(previewMode: Self.fullHD), for: "two")
        let door = await readUnderWay()
        pick(Self.uhd)
        bridge.plug("two")
        model.seen("B")
        door.open()
        #expect(await settled())
        #expect(preview.request.mode == Self.fullHD)
        #expect(bridge.saved(for: "two").previewMode == Self.fullHD)
    }

    // MARK: Permission to change another app's picture

    @Test func aPickCountsForOneStart() {
        var request = PreviewRequest()
        request.pick(Self.uhd, isShowing: true)
        let starts = [request.takePick(), request.takePick()]
        #expect(starts == [true, false])
        #expect(request.mode == Self.uhd)
    }

    /// With nothing showing there's no start for it to count for, and the
    /// next one is automatic.
    @Test func aPickWithNothingShowingGivesNoPermission() {
        var request = PreviewRequest()
        request.pick(Self.uhd, isShowing: false)
        let isPicked = request.takePick()
        #expect(!isPicked)
        #expect(request.mode == Self.uhd)
    }

    @Test func aSavedResolutionGivesNoPermission() {
        var request = PreviewRequest()
        request.mode = Self.uhd
        let isPicked = request.takePick()
        #expect(!isPicked)
    }
}
