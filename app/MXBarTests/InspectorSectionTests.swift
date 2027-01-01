import Foundation
import Testing

/// Which section of the MX Brio's inspector shows (`docs/plans/phase-12.md`).
struct InspectorChoiceTests {
    @Test func theFirstVisitShowsFrame() {
        #expect(InspectorChoice().effective(hasCamera: true) == .frame)
    }

    @Test(arguments: InspectorSection.allCases)
    func aChoiceIsKept(section: InspectorSection) {
        var choice = InspectorChoice()
        choice.choose(section)
        #expect(choice.effective(hasCamera: true) == section)
    }

    @Test(arguments: InspectorSection.allCases)
    func withoutTheCameraOnlyLightShows(section: InspectorSection) {
        var choice = InspectorChoice()
        choice.choose(section)
        #expect(choice.effective(hasCamera: false) == .light)
    }

    @Test(arguments: InspectorSection.allCases)
    func theEarlierSectionReturnsWithTheCamera(section: InspectorSection) {
        var choice = InspectorChoice()
        choice.choose(section)
        _ = choice.effective(hasCamera: false)
        #expect(choice.effective(hasCamera: true) == section)
    }

    @Test func lightEditedWhileTheCameraWasAwayStaysOnItsReturn() {
        var choice = InspectorChoice()
        choice.choose(.image)
        choice.lightEdited(hasCamera: false)
        #expect(choice.effective(hasCamera: true) == .light)
    }

    /// With the camera there, Light was chosen to be edited at all.
    @Test func lightEditedWithTheCameraChangesNothing() {
        var choice = InspectorChoice()
        choice.choose(.light)
        choice.lightEdited(hasCamera: true)
        choice.choose(.frame)
        #expect(choice.effective(hasCamera: true) == .frame)
    }
}

/// Telling a person's edits to the light from the light's own changes.
struct LightTouchTests {
    private func touch(curve: LightCurve = LightCurve(), point: Int? = nil, automation: Bool = true,
                       brightness: Int? = nil, kelvin: Int? = nil, isOn: Bool = true) -> LightTouch {
        LightTouch(curve: curve, selectedPoint: point, turnsOnWithCamera: automation,
                   handBrightness: brightness, handKelvin: kelvin, isOn: isOn)
    }

    @Test func nothingChangedIsNoEdit() {
        #expect(!touch(point: 2, brightness: 40).isEdit(since: touch(point: 2, brightness: 40)))
    }

    @Test func aChangedCurveIsAnEdit() throws {
        var curve = LightCurve()
        let point = try #require(curve.points.first)
        curve.setBrightness(point.brightness == 50 ? 60 : 50, of: point.id)
        #expect(touch(curve: curve).isEdit(since: touch()))
    }

    @Test func pickingAPointIsAnEdit() {
        #expect(touch(point: 3).isEdit(since: touch()))
        #expect(touch(point: 3).isEdit(since: touch(point: 2)))
    }

    @Test func aPointNoLongerSelectedIsNot() {
        #expect(!touch().isEdit(since: touch(point: 3)))
    }

    @Test func theSwitchIsAnEdit() {
        #expect(touch(automation: false).isEdit(since: touch()))
    }

    @Test func aLevelSetByHandIsAnEdit() {
        #expect(touch(brightness: 40).isEdit(since: touch()))
        #expect(touch(brightness: 45).isEdit(since: touch(brightness: 40)))
        #expect(touch(kelvin: 4000).isEdit(since: touch()))
        #expect(touch(kelvin: 4200).isEdit(since: touch(kelvin: 4000)))
    }

    /// The light turns off a few seconds after the camera leaves, and its
    /// levels go back to Auto with it. Nobody did that.
    @Test func levelsGoingBackToAutoAsTheLightGoesDarkAreNot() {
        #expect(!touch(isOn: false).isEdit(since: touch(brightness: 40, kelvin: 4000)))
    }

    /// Use Auto, which only a person presses.
    @Test func aLevelHandedBackToAutoIsAnEdit() {
        #expect(touch(kelvin: 4000).isEdit(since: touch(brightness: 40, kelvin: 4000)))
        #expect(touch().isEdit(since: touch(kelvin: 4000)))
        #expect(touch(isOn: false).isEdit(since: touch(brightness: 40, isOn: false)))
    }

    /// It comes on and goes off with the camera.
    @Test func theLightComingOnOrGoingOffIsNot() {
        #expect(!touch(isOn: false).isEdit(since: touch()))
        #expect(!touch().isEdit(since: touch(isOn: false)))
    }
}

/// The same, read from the light's model.
@MainActor
struct KeyLightModelTouchTests {
    private func model() -> KeyLightModel {
        KeyLightModel(driver: SilentLight(), store: TestStore(), keepDelay: .seconds(60))
    }

    @Test func levelsSetByHandAndTheSwitchAreEdits() {
        let light = model()
        light.setOn(true)
        var before = light.touch(selectedPoint: nil)
        light.commitBrightness(40)
        #expect(light.touch(selectedPoint: nil).isEdit(since: before))

        before = light.touch(selectedPoint: nil)
        light.commitTemperature(5200)
        #expect(light.touch(selectedPoint: nil).isEdit(since: before))

        before = light.touch(selectedPoint: nil)
        light.setAutomation(!light.isAutomationOn)
        #expect(light.touch(selectedPoint: nil).isEdit(since: before))
    }

    /// What happens on its own once the camera has gone.
    @Test func theLightGoingDarkWithTheCameraIsNoEdit() {
        let light = model()
        light.cameraChanged(isStreaming: true)
        light.commitBrightness(40)
        light.commitTemperature(5200)
        let before = light.touch(selectedPoint: nil)
        light.cameraChanged(isStreaming: false)
        light.suspend()
        light.setOn(false)
        #expect(!light.touch(selectedPoint: nil).isEdit(since: before))
    }

    /// The same, left to the few seconds' wait that follows the camera.
    @Test func theLightGoingDarkAfterItsWaitIsNoEdit() async throws {
        let light = KeyLightModel(driver: SilentLight(), store: TestStore(), gracePeriod: .milliseconds(20),
                                  keepDelay: .seconds(60))
        light.cameraChanged(isStreaming: true)
        light.commitBrightness(40)
        light.commitTemperature(5200)
        #expect(light.isOn)
        let before = light.touch(selectedPoint: nil)
        light.cameraChanged(isStreaming: false)
        for _ in 0..<100 where light.isOn { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!light.isOn)
        #expect(!light.touch(selectedPoint: nil).isEdit(since: before))
    }

    @Test func useAutoIsAnEdit() {
        let light = model()
        light.setOn(true)
        light.commitBrightness(40)
        let before = light.touch(selectedPoint: nil)
        light.useAutoBrightness()
        #expect(light.touch(selectedPoint: nil).isEdit(since: before))
    }

    @Test func changingTheCurveUndoingItAndResettingItAreEdits() throws {
        let light = model()
        let undo = UndoManager()
        undo.groupsByEvent = false
        light.curveHistory.use(undo)
        var curve = light.schedule.curve
        let point = try #require(curve.points.first)
        curve.setBrightness(point.brightness == 50 ? 60 : 50, of: point.id)

        var before = light.touch(selectedPoint: nil)
        light.commitCurve(curve, as: .changeBrightness(point.id))
        #expect(light.touch(selectedPoint: nil).isEdit(since: before))

        before = light.touch(selectedPoint: nil)
        light.curveHistory.undo()
        #expect(light.touch(selectedPoint: nil).isEdit(since: before))

        light.commitCurve(curve, as: .changeBrightness(point.id))
        before = light.touch(selectedPoint: nil)
        light.resetCurve()
        #expect(light.touch(selectedPoint: nil).isEdit(since: before))
    }
}

/// A selected point never outlives its point.
struct CurveSelectionTests {
    @Test func aPointStillOnTheCurveStaysSelected() throws {
        let curve = LightCurve()
        let point = try #require(curve.points.first)
        #expect(curve.selection(keeping: point.id) == point.id)
    }

    @Test func aDeletedPointIsNoLongerSelected() throws {
        var curve = LightCurve()
        let point = try #require(curve.points.first)
        curve.remove(point.id)
        #expect(curve.selection(keeping: point.id) == nil)
    }

    @Test func noSelectionStaysNone() {
        #expect(LightCurve().selection(keeping: nil) == nil)
    }
}
