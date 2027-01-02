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

    /// The preview with a page on show: `CameraPreview`'s own request and
    /// start, on a stand-in camera. Every start is written down.
    private final class Preview {
        struct Start: Equatable {
            /// `nil` for the usual resolution.
            let mode: PreviewMode?
            var setsFormat = true
        }

        private var request = PreviewRequest()
        private var camera: String?
        private(set) var starts: [Start] = []
        /// Who else has the camera, and whether its lock can be had.
        var use = CameraUse.free
        var isLockable = true

        var opening: PreviewOpening { request.opening }

        func open(_ opening: PreviewOpening) { if request.open(opening) { start() } }

        func setCamera(_ id: String?) {
            guard id != camera else { return }
            camera = id
            reopen()
        }

        func pick(_ mode: PreviewMode) {
            request.pick(mode, isShowing: true)
            reopen()
        }

        /// Closed and opened again, or Try Again.
        func reopen() {
            request.stopped()
            start()
        }

        private func start() {
            let picked = request.takePick()
            guard camera != nil, let mode = request.start() else { return }
            let hardware = PreviewStartTests.Camera(use, locks: [isLockable])
            _ = hardware.start(picked: picked)
            starts.append(Start(mode: mode, setsFormat: hardware.setsFormat))
        }
    }

    private let bridge = FakeBridge()
    private let model: CameraModel
    private let preview = Preview()

    init() {
        // No test waits for the limit unless it's about the limit.
        model = CameraModel(bridge: bridge, patience: .seconds(60))
        follow(model)
        bridge.save(.init(previewMode: Self.hd), for: "one")
    }

    private func follow(_ model: CameraModel) {
        model.onPreviewOpening = { [preview] in preview.open($0) }
    }

    /// The agent's report, passed on in the order `AgentModel` does.
    private func report(_ id: String?) {
        model.seen(id)
        preview.setCamera(id)
    }

    /// As the Format menus do.
    private func pick(_ mode: PreviewMode) {
        preview.pick(mode)
        model.setPreviewMode(mode)
    }

    private var modes: [PreviewMode?] { preview.starts.map(\.mode) }

    private var saved: PreviewMode? { bridge.saved(for: "one").previewMode }
    private func settled() async -> Bool { await eventually { !model.isWorking } }

    /// A read that has the old resolution in hand and hasn't answered yet.
    private func readUnderWay() async -> FakeBridge.Door {
        let door = bridge.hold(.cameraPanel)
        report("A")
        #expect(await eventually { door.hasArrived })
        return door
    }

    @Test func theSavedResolutionIsTakenUp() async {
        report("A")
        #expect(await settled())
        #expect(preview.opening == .at(Self.hd))
    }

    /// The defect: 4K picked while the settings were being read. They said
    /// 720p, which the preview then reopened at although 4K was saved.
    @Test func aReadFromBeforeAPickDoesNotUndoIt() async {
        let door = await readUnderWay()
        let save = bridge.hold(.setPreviewMode(Self.uhd))
        pick(Self.uhd)
        door.open()
        // The read has answered, and the pick isn't saved yet.
        #expect(await settled())
        #expect(saved == Self.hd)
        preview.reopen()
        #expect(modes == [Self.uhd, Self.uhd])
        save.open()
        #expect(await eventually { saved == Self.uhd })
        #expect(preview.opening == .at(Self.uhd))
        // And one from after agrees.
        model.refresh()
        #expect(await settled())
        #expect(preview.opening == .at(Self.uhd))
    }

    @Test func theLastOfSeveralPicksStands() async {
        let door = await readUnderWay()
        pick(Self.uhd)
        pick(Self.fullHD)
        // A change that answers with the settings as they are between picks.
        model.commit(.zoom, 150)
        pick(Self.hd)
        pick(Self.uhd)
        // The first of the two for 4K goes through, and the last waits.
        let first = bridge.hold(.setPreviewMode(Self.uhd)), last = bridge.hold(.setPreviewMode(Self.uhd))
        first.open()
        door.open()
        #expect(await settled())
        #expect(await eventually { last.hasArrived })
        #expect(saved == Self.hd)
        preview.reopen()
        #expect(modes.last == Self.uhd)
        last.open()
        #expect(await eventually { bridge.calls.last == .setPreviewMode(Self.uhd) && saved == Self.uhd })
        #expect(preview.opening == .at(Self.uhd))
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
        #expect(preview.opening == .at(Self.hd))

        // The next that works clears it.
        bridge.failWrites(false)
        pick(Self.fullHD)
        #expect(await eventually { model.problem == nil })
        #expect(saved == Self.fullHD)
        #expect(preview.opening == .at(Self.fullHD))
        // Which is then what a failure goes back to.
        bridge.failWrites()
        pick(Self.uhd)
        #expect(await eventually { model.problem != nil })
        #expect(preview.opening == .at(Self.fullHD))
    }

    /// The first pick's save fails and the second's works, or the reverse.
    /// The one that was saved stands, and a failure says nothing of a later
    /// pick still on its way.
    @Test func eachOfTwoPicksAnswersForItself() {
        var preference = PreviewPreference()
        preference.connectionChanged(to: "A")
        preference.read(Self.hd)
        let first = preference.picked(Self.uhd), second = preference.picked(Self.fullHD)
        var other = preference
        preference.answered(first, isSaved: false)
        #expect(preference.opening == .at(Self.fullHD))
        preference.answered(second, isSaved: true)
        #expect(preference.opening == .at(Self.fullHD))
        other.answered(first, isSaved: true)
        #expect(other.opening == .at(Self.fullHD))
        other.answered(second, isSaved: false)
        #expect(other.opening == .at(Self.uhd))
    }

    /// The same through the app's calls, with the preview closed and opened.
    @Test func aFailedPickThenOneThatIsSaved() async {
        report("A")
        #expect(await settled())
        bridge.failWrites()
        let door = bridge.hold(.setPreviewMode(Self.uhd))
        pick(Self.uhd)
        #expect(await eventually { door.hasArrived })
        pick(Self.fullHD)
        let later = bridge.hold(.setPreviewMode(Self.fullHD))
        door.open()
        #expect(await eventually { later.hasArrived && model.problem != nil })
        #expect(preview.opening == .at(Self.fullHD))
        bridge.failWrites(false)
        later.open()
        #expect(await eventually { model.problem == nil })
        preview.reopen()
        #expect(modes.last == Self.fullHD)
        #expect(saved == Self.fullHD)
    }

    /// The defect: nothing was known to be saved, so a pick that failed was
    /// kept, and the preview reopened at it.
    @Test func withNothingKnownAFailedPickIsForgotten() async {
        let door = await readUnderWay()
        pick(Self.uhd)
        #expect(preview.starts == [.init(mode: Self.uhd)])
        // The read fails, and so does the save.
        bridge.failPanelReads(1)
        bridge.failWrites()
        door.open()
        #expect(await eventually { bridge.calls.last == .setPreviewMode(Self.uhd) && model.problem != nil })
        #expect(await eventually { preview.opening == .at(nil) })
        // What's running is left alone.
        #expect(preview.starts.count == 1)
        preview.use = .inUse
        preview.reopen()
        #expect(preview.starts.last == .init(mode: nil, setsFormat: false))
        // And what's saved is used once it's known.
        model.refresh()
        #expect(await settled())
        preview.reopen()
        #expect(modes.last == Self.hd)
    }

    /// The camera went before anything was known and before the pick was
    /// saved. Back, it's opened at what's saved, and not before that's known.
    @Test(arguments: ["A", "B"])
    func withNothingKnownAPickLostWithTheCameraIsForgotten(id: String) async {
        let door = await readUnderWay()
        pick(Self.uhd)
        report(nil)
        report(id)
        #expect(modes == [Self.uhd])
        door.open()
        #expect(await settled())
        #expect(modes == [Self.uhd, Self.hd])
        #expect(saved == Self.hd)
    }

    /// The camera went with the pick still waiting to be saved: it's dropped,
    /// and the next start, as the camera comes back, is at what's saved.
    @Test func aPickLostWithTheCameraIsForgotten() async {
        report("A")
        #expect(await settled())
        let door = bridge.hold(.cameraPanel)
        model.refresh()
        #expect(await eventually { door.hasArrived })
        pick(Self.uhd)
        report(nil)
        #expect(preview.opening != .at(Self.uhd))
        report("A")
        door.open()
        #expect(await settled())
        #expect(saved == Self.hd)
        #expect(modes == [Self.hd, Self.uhd, Self.hd])
        #expect(preview.opening == .at(Self.hd))
    }

    /// The camera went as the pick was being saved. It was saved, so the next
    /// start is at it, though the answer came after the camera had gone.
    @Test func aPickSavedAsTheCameraWentIsKept() async {
        report("A")
        #expect(await settled())
        let door = bridge.hold(.setPreviewMode(Self.uhd))
        pick(Self.uhd)
        #expect(await eventually { door.hasArrived })
        bridge.plug(nil)
        report(nil)
        door.open()
        #expect(await eventually { saved == Self.uhd })
        // This read fails, after the save has answered.
        model.refresh()
        #expect(await settled())
        // What the preview starts at, before the camera has been read.
        bridge.plug("one")
        let read = bridge.hold(.cameraPanel)
        report("A")
        #expect(preview.opening == .at(Self.uhd))
        read.open()
        #expect(await settled())
        #expect(preview.opening == .at(Self.uhd))
    }

    /// Back while the save is still under way: what's saved isn't certain, so
    /// the start waits for its answer, which comes before the camera's.
    @Test(arguments: [true, false])
    func aCameraBackBeforeTheSaveAnswersWaitsForIt(isSaved: Bool) async {
        report("A")
        #expect(await settled())
        bridge.failWrites(!isSaved)
        let door = bridge.hold(.setPreviewMode(Self.uhd))
        pick(Self.uhd)
        #expect(await eventually { door.hasArrived })
        report(nil)
        report("A")
        #expect(modes == [Self.hd, Self.uhd])
        let read = bridge.hold(.cameraPanel)
        door.open()
        #expect(await eventually { modes.count == 3 })
        #expect(modes.last == (isSaved ? Self.uhd : Self.hd))
        read.open()
        #expect(await settled())
        #expect(modes.count == 3)
    }

    // MARK: Another camera

    /// The defect: the first camera's 4K was still in hand as the second
    /// appeared, which was started at it before it could say 1080p.
    @Test(arguments: [false, true])
    func anotherCameraBringsItsOwn(hasGap: Bool) async {
        bridge.save(.init(previewMode: Self.uhd), for: "one")
        bridge.save(.init(previewMode: Self.fullHD), for: "two")
        report("A")
        #expect(await settled())
        #expect(modes == [Self.uhd])
        if hasGap {
            bridge.plug(nil)
            report(nil)
        }
        let read = bridge.hold(.cameraPanel)
        bridge.plug("two")
        report("B")
        #expect(await eventually { read.hasArrived })
        #expect(modes == [Self.uhd])
        #expect(preview.opening == .awaited)
        read.open()
        #expect(await settled())
        // Started once, at its own.
        #expect(modes == [Self.uhd, Self.fullHD])
    }

    /// The same Brio on another port has another capture id.
    @Test func theSameCameraUnderAnotherIDOpensAtWhatIsSaved() async {
        report("A")
        #expect(await settled())
        report("B")
        #expect(modes == [Self.hd])
        #expect(await settled())
        #expect(modes == [Self.hd, Self.hd])
    }

    /// The everyday KVM switch: nothing to wait for.
    @Test func aCameraThatComesBackOpensAtOnce() async {
        report("A")
        #expect(await settled())
        bridge.plug(nil)
        report(nil)
        bridge.plug("one")
        let read = bridge.hold(.cameraPanel)
        report("A")
        #expect(modes == [Self.hd, Self.hd])
        read.open()
        #expect(await settled())
        #expect(modes.count == 2)
    }

    /// The first camera's save answers once the second is there.
    @Test func aSaveForTheCameraBeforeSaysNothingOfThisOne() async {
        bridge.save(.init(previewMode: Self.fullHD), for: "two")
        report("A")
        #expect(await settled())
        let save = bridge.hold(.setPreviewMode(Self.uhd))
        pick(Self.uhd)
        #expect(await eventually { save.hasArrived })
        let read = bridge.hold(.cameraPanel)
        bridge.plug("two")
        report("B")
        save.open()
        // The read has begun, so the save has answered or is about to.
        #expect(await eventually { read.hasArrived && saved == Self.uhd })
        #expect(preview.opening == .awaited)
        read.open()
        #expect(await settled())
        #expect(modes == [Self.hd, Self.uhd, Self.fullHD])
        #expect(bridge.saved(for: "two").previewMode == Self.fullHD)
    }

    /// The same, answer by answer.
    @Test func aSaveCountsOnlyForItsOwnCamera() {
        var preference = PreviewPreference()
        preference.connectionChanged(to: "A")
        let pick = preference.picked(Self.uhd)
        preference.connectionChanged(to: "B")
        preference.answered(pick, isSaved: true)
        #expect(preference.opening == .awaited)
        preference.read(Self.fullHD)
        preference.answered(pick, isSaved: true)
        #expect(preference.opening == .at(Self.fullHD))
    }

    // MARK: A camera that hasn't said

    /// Having none saved is an answer, and not the same as not knowing.
    @Test func aCameraWithNoneSavedOpensAtTheUsual() async {
        bridge.save(.init(), for: "one")
        let door = await readUnderWay()
        #expect(preview.starts.isEmpty)
        door.open()
        #expect(await settled())
        #expect(preview.starts == [.init(mode: nil)])
        // So it has nothing to wait for when it comes back.
        report(nil)
        report("A")
        #expect(preview.starts.count == 2)
        #expect(await settled())
    }

    @Test func aCameraThatCannotBeReadOpensAtTheUsual() async {
        bridge.failPanelReads(1)
        report("A")
        #expect(await settled())
        #expect(preview.starts == [.init(mode: nil)])
        // Read after all: for the next start, not this one.
        model.refresh()
        #expect(await settled())
        #expect(preview.opening == .at(Self.hd))
        #expect(preview.starts.count == 1)
    }

    /// The wait has a limit, and the answer that comes after it changes
    /// nothing that's running.
    @Test func aCameraThatIsSlowToSayOpensAtTheUsual() async {
        let model = CameraModel(bridge: bridge, patience: .milliseconds(20))
        follow(model)
        let door = bridge.hold(.cameraPanel)
        model.seen("A")
        preview.setCamera("A")
        #expect(preview.starts.isEmpty)
        #expect(await eventually { preview.starts == [.init(mode: nil)] })
        door.open()
        #expect(await eventually { !model.isWorking })
        #expect(preview.opening == .at(Self.hd))
        #expect(preview.starts.count == 1)
    }

    /// Closed while it waited: nothing starts when the answer comes.
    @Test func aHeldStartGoesWithThePreview() {
        var request = PreviewRequest()
        let first = request.start()
        request.stopped()
        let isDue = request.open(.at(Self.hd))
        #expect(first == nil)
        #expect(!isDue)
    }

    // MARK: Permission to change another app's picture

    /// Held or not, a start of its own sets the format only of a camera
    /// nobody else is using.
    @Test(arguments: [CameraUse.free, .inUse, .unknown])
    func aStartOfItsOwnChangesNobodysPicture(use: CameraUse) async {
        preview.use = use
        let door = await readUnderWay()
        door.open()
        #expect(await settled())
        report(nil)
        report("A")
        #expect(preview.starts == Array(repeating: .init(mode: Self.hd, setsFormat: use == .free), count: 2))
        #expect(await settled())
    }

    /// A pick is set at once, even with the settings still to come, and for
    /// that start only.
    @Test func aPickCountsForOneStart() async {
        preview.use = .inUse
        let door = await readUnderWay()
        pick(Self.uhd)
        preview.reopen()
        #expect(preview.starts == [.init(mode: Self.uhd), .init(mode: Self.uhd, setsFormat: false)])
        door.open()
        #expect(await settled())
    }

    /// Refused, as the camera couldn't be had, then Try Again.
    @Test func tryingAgainAfterARefusedPickSetsNothing() async {
        report("A")
        #expect(await settled())
        preview.use = .inUse
        preview.isLockable = false
        pick(Self.uhd)
        preview.isLockable = true
        preview.reopen()
        #expect(preview.starts.suffix(2).allSatisfy { $0 == .init(mode: Self.uhd, setsFormat: false) })
        #expect(await eventually { saved == Self.uhd })
    }

    /// With nothing showing there's no start for it to count for, and the
    /// next one is automatic.
    @Test func aPickWithNothingShowingGivesNoPermission() {
        var request = PreviewRequest()
        request.pick(Self.uhd, isShowing: false)
        let isPicked = request.takePick()
        #expect(!isPicked)
        #expect(request.opening == .at(Self.uhd))
    }
}
