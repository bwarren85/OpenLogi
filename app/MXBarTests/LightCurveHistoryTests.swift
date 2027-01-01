import Foundation
import Testing

@MainActor
final class LightCurveHistoryTests {
    private final class SilentLight: KeyLightSending {
        let isDonglePresent = true
        let failure: KeyLightFailure? = nil
        var channel = KeyLightChannel.all
        var onDongleChange: ((Bool) -> Void)?
        var sent: [KeyLightCommand] = []

        func send(_ commands: [KeyLightCommand]) { sent += commands }
        func sendNow(_ commands: [KeyLightCommand]) { sent += commands }
        func drag(_ command: KeyLightCommand) { sent.append(command) }
    }

    private final class Clock {
        var now: Date
        init(_ now: Date) { self.now = now }
    }

    private let light = SilentLight()
    private let clock: Clock
    private let manager = UndoManager()
    private let store = TestStore()
    private let model: KeyLightModel
    private var history: LightCurveHistory { model.curveHistory }

    init() throws {
        // As the window's, but without waiting for the event loop to end each step.
        manager.groupsByEvent = false
        let clock = Clock(try #require(
            Calendar.current.date(from: DateComponents(year: 2026, month: 5, day: 5, hour: 12))))
        self.clock = clock
        model = KeyLightModel(driver: light, store: store, now: { clock.now }, keepDelay: .zero)
        model.curveHistory.use(manager)
    }


    /// The default curve with its two points either side of noon at `brightness`.
    private func curve(_ brightness: Int) -> LightCurve {
        var curve = LightCurve()
        for id in [4, 5] { curve.setBrightness(brightness, of: id) }
        return curve
    }

    @Test func aDragIsOneStep() {
        for brightness in [70, 60, 50] { model.dragCurve(curve(brightness), as: .movePoint(1)) }
        #expect(!history.canUndo)
        model.commitCurve(curve(50), as: .movePoint(1))
        #expect(manager.undoActionName == "Move Point")
        manager.undo()
        #expect(model.schedule.curve == LightCurve())
        #expect(!history.canUndo)
        #expect(manager.redoActionName == "Move Point")
        manager.redo()
        #expect(model.schedule.curve == curve(50))
        #expect(history.canUndo)
    }

    /// The defect: a slider still held when Escape, ⌃⌘I or ⌘W took it away
    /// left the light on a curve that was never saved, and the next change's
    /// undo went back past it.
    @Test func aDragWhoseViewGoesAwayIsSavedAsOneStep() {
        for brightness in [70, 60, 50] { model.dragCurve(curve(brightness), as: .changeBrightness(4)) }
        #expect(savedCurve != curve(50))
        model.finishCurveDrag()
        #expect(savedCurve == curve(50))
        #expect(manager.undoActionName == "Change Brightness")
        manager.undo()
        #expect(model.schedule.curve == LightCurve())
        #expect(!history.canUndo)
    }

    @Test func theNextChangeAfterAnUnfinishedDragIsItsOwnStep() {
        model.dragCurve(curve(50), as: .changeBrightness(4))
        model.finishCurveDrag()
        model.commitCurve(curve(30), as: .movePoint(1))
        manager.undo()
        #expect(model.schedule.curve == curve(50))
        manager.undo()
        #expect(model.schedule.curve == LightCurve())
    }

    @Test func finishingWithNoDragUnderWayDoesNothing() {
        model.finishCurveDrag()
        #expect(!manager.canUndo)
        // Nor after one that was let go in the ordinary way.
        model.dragCurve(curve(50), as: .movePoint(1))
        model.commitCurve(curve(50), as: .movePoint(1))
        model.finishCurveDrag()
        manager.undo()
        #expect(model.schedule.curve == LightCurve())
        #expect(!manager.canUndo)
    }

    /// The defect: Escape with a point held on the chart took its sliders
    /// away, which finished the chart's drag at 60. Going on to 50 was then a
    /// second step, and Undo went back to 60.
    @Test func aPointDraggedOnAfterEscapeIsStillOneStep() {
        model.setOn(true)
        model.beginCurveDrag()
        model.dragCurve(curve(60), as: .movePoint(4))
        let saves = curveSaves
        model.finishPointSliderDrag()
        #expect(!manager.canUndo)
        #expect(curveSaves == saves)
        model.dragCurve(curve(50), as: .movePoint(4))
        #expect(light.sent.last == .brightness(50))
        model.endCurveDrag(curve(50), as: .movePoint(4))
        #expect(savedCurve == curve(50))
        #expect(curveSaves == saves + 1)
        #expect(manager.undoActionName == "Move Point")
        manager.undo()
        #expect(model.schedule.curve == LightCurve())
        #expect(!manager.canUndo)
    }

    /// Let go where Escape found it: saved once, by the letting go.
    @Test func aPointLetGoRightAfterEscapeIsSavedOnce() {
        model.beginCurveDrag()
        model.dragCurve(curve(60), as: .movePoint(4))
        let saves = curveSaves
        model.finishPointSliderDrag()
        model.endCurveDrag(curve(60), as: .movePoint(4))
        #expect(curveSaves == saves + 1)
        manager.undo()
        #expect(model.schedule.curve == LightCurve())
        #expect(!manager.canUndo)
    }

    /// A slider's drag is the one Escape does end.
    @Test(arguments: [LightCurveEdit.changeBrightness(4), .changeTemperature(4)])
    func aPointsSliderHeldThroughEscapeIsSaved(edit: LightCurveEdit) {
        model.beginCurveDrag()
        model.dragCurve(curve(60), as: edit)
        model.finishPointSliderDrag()
        #expect(savedCurve == curve(60))
        #expect(manager.undoActionName == edit.title)
    }

    /// The tab changed or the window closed with the hand still moving: what
    /// it had set is saved, and nothing it says afterwards counts, until the
    /// next drag.
    @Test func aDragFinishedForItChangesNothingMore() {
        model.setOn(true)
        model.beginCurveDrag()
        model.dragCurve(curve(60), as: .movePoint(4))
        model.finishCurveDrag()
        let saves = curveSaves, sent = light.sent
        model.dragCurve(curve(50), as: .movePoint(4))
        model.finishCurveDrag()
        model.endCurveDrag(curve(50), as: .movePoint(4))
        model.endCurveDrag(curve(50), as: .movePoint(4))
        #expect(model.schedule.curve == curve(60))
        #expect(curveSaves == saves)
        #expect(light.sent == sent)

        model.beginCurveDrag()
        model.dragCurve(curve(40), as: .movePoint(4))
        model.endCurveDrag(curve(40), as: .movePoint(4))
        #expect(savedCurve == curve(40))
        manager.undo()
        #expect(model.schedule.curve == curve(60))
        manager.undo()
        #expect(model.schedule.curve == LightCurve())
        #expect(!manager.canUndo)
    }

    /// An interrupted drag never says it ended. Picking up another point
    /// finishes it, as a step of its own.
    @Test func aDragThatNeverEndedIsItsOwnStepWhenTheNextBegins() {
        model.beginCurveDrag()
        model.dragCurve(curve(60), as: .changeBrightness(4))
        model.beginCurveDrag()
        #expect(savedCurve == curve(60))
        model.dragCurve(curve(50), as: .movePoint(5))
        model.endCurveDrag(curve(50), as: .movePoint(5))
        manager.undo()
        #expect(model.schedule.curve == curve(60))
        manager.undo()
        #expect(model.schedule.curve == LightCurve())
    }

    /// ⌘Z with the point still held: letting go without moving doesn't put
    /// back what was undone.
    @Test func lettingGoAfterAnUndoDoesNotRedoIt() {
        model.commitCurve(curve(70), as: .movePoint(4))
        model.beginCurveDrag()
        model.dragCurve(curve(60), as: .movePoint(4))
        manager.undo()
        let undone = model.schedule.curve
        model.endCurveDrag(curve(60), as: .movePoint(4))
        #expect(model.schedule.curve == undone)
    }

    /// A click on a point picks it up and lets it go without moving it.
    @Test func pickingUpAPointChangesNothing() {
        let saves = curveSaves
        model.beginCurveDrag()
        model.endCurveDrag(curve(60), as: .movePoint(4))
        #expect(curveSaves == saves)
        #expect(!manager.canUndo)
    }

    @Test func aDragBackToWhereItBeganIsNoStep() {
        model.dragCurve(curve(60), as: .movePoint(1))
        model.dragCurve(LightCurve(), as: .movePoint(1))
        model.commitCurve(LightCurve(), as: .movePoint(1))
        #expect(!manager.canUndo)
    }

    @Test func aRunOfTheSameStepIsOne() {
        for brightness in [79, 78, 77] {
            model.adjustCurve(curve(brightness), as: .changeBrightness(1))
            clock.now += 0.3
        }
        manager.undo()
        #expect(model.schedule.curve == LightCurve())
        manager.redo()
        #expect(model.schedule.curve == curve(77))
    }

    @Test(arguments: [
        (LightCurveEdit.changeBrightness(1), 5.0),
        (.changeBrightness(2), 0),
        (.changeTemperature(1), 0),
    ])
    func aPauseOrAnotherControlEndsTheRun(next: LightCurveEdit, pause: TimeInterval) {
        model.adjustCurve(curve(79), as: .changeBrightness(1))
        clock.now += pause
        model.adjustCurve(curve(78), as: next)
        manager.undo()
        #expect(model.schedule.curve == curve(79))
        manager.undo()
        #expect(model.schedule.curve == LightCurve())
    }

    /// Otherwise it couldn't be undone, and an outdated redo would stay.
    @Test func aStepRightAfterAnUndoIsItsOwn() {
        model.adjustCurve(curve(79), as: .changeBrightness(1))
        manager.undo()
        model.adjustCurve(curve(75), as: .changeBrightness(1))
        #expect(!manager.canRedo)
        manager.undo()
        #expect(model.schedule.curve == LightCurve())
    }

    @Test func resetGoesBackToTheStartingCurveAndCanBeUndone() throws {
        let sydney = try #require(SunSchedule.Location(checking: -33.8688, 151.2093, name: "Sydney"))
        model.setLocation(sydney)
        model.setChannel(.one(3))
        model.setAutomation(false)
        var changed = curve(30)
        changed.remove(0)
        model.commitCurve(changed, as: .deletePoint)
        model.resetCurve()
        #expect(model.schedule.curve == LightCurve())
        #expect(savedCurve == LightCurve())
        #expect(model.schedule.location == sydney)
        #expect(model.channel == .one(3))
        #expect(!model.isAutomationOn)
        #expect(manager.undoActionName == "Reset Curve")
        manager.undo()
        #expect(model.schedule.curve == changed)
        #expect(savedCurve == changed)
    }

    @Test func theLightAndWhatIsSavedFollow() {
        model.setOn(true)
        model.commitCurve(curve(30), as: .movePoint(1))
        history.undo()
        #expect(light.sent.last == .brightness(95))
        #expect(savedCurve == LightCurve())
        manager.redo()
        #expect(light.sent.last == .brightness(30))
        #expect(savedCurve == curve(30))
    }

    @Test func aKeepAndItsUndoAreSteps() async throws {
        model.setOn(true)
        model.commitCurve(curve(60), as: .movePoint(1))
        model.commitBrightness(90)
        for _ in 0..<200 where model.keepPrompt == nil { try await Task.sleep(for: .milliseconds(10)) }
        model.keep()
        let kept = model.schedule.curve
        #expect(manager.undoActionName == "Keep Light")
        model.undoKeep()
        #expect(model.schedule.curve == curve(60))
        manager.undo()
        #expect(model.schedule.curve == kept)
        manager.undo()
        #expect(model.schedule.curve == curve(60))
        manager.undo()
        #expect(model.schedule.curve == LightCurve())
        #expect(!history.canUndo)
    }

    /// The panel's Keep, with no window that has shown the curve.
    @Test func withoutAWindowNothingIsRecorded() throws {
        let model = KeyLightModel(driver: light, store: store)
        model.commitCurve(curve(40), as: .movePoint(1))
        #expect(!model.curveHistory.canUndo)
    }

    @Test func anotherWindowStartsAgain() {
        model.commitCurve(curve(40), as: .movePoint(1))
        history.use(manager)
        #expect(history.canUndo)
        history.use(UndoManager())
        #expect(!history.canUndo)
    }

    /// The window's own manager groups what happens in one event.
    @Test func itsNameShowsInAWindowsOwnManager() {
        let manager = UndoManager()
        history.use(manager)
        model.commitCurve(curve(40), as: .deletePoint)
        #expect(manager.undoActionName == "Delete Point")
        history.undo()
        #expect(model.schedule.curve == LightCurve())
        #expect(manager.redoActionName == "Delete Point")
    }

    private var curveSaves: Int { store.writes(of: "keyLight.curve") }

    private var savedCurve: LightCurve? {
        store.data(forKey: "keyLight.curve").flatMap { try? JSONDecoder().decode(LightCurve.self, from: $0) }
    }
}
