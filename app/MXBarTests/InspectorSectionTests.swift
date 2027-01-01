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
                       brightness: Int? = nil, kelvin: Int? = nil) -> LightTouch {
        LightTouch(curve: curve, selectedPoint: point, turnsOnWithCamera: automation,
                   handBrightness: brightness, handKelvin: kelvin)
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
    @Test func levelsGoingBackToAutoAreNot() {
        #expect(!touch().isEdit(since: touch(brightness: 40, kelvin: 4000)))
    }
}

/// The same, read from the light's model.
@MainActor
struct KeyLightModelTouchTests {
    private final class SilentLight: KeyLightSending {
        var isDonglePresent = true
        var failure: KeyLightFailure?
        var channel = KeyLightChannel.all
        var onDongleChange: ((Bool) -> Void)?
        func send(_ commands: [KeyLightCommand]) {}
        func sendNow(_ commands: [KeyLightCommand]) {}
        func drag(_ command: KeyLightCommand) {}
    }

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

    @Test func useAutoIsNoEdit() {
        let light = model()
        light.setOn(true)
        light.commitBrightness(40)
        let before = light.touch(selectedPoint: nil)
        light.useAutoBrightness()
        #expect(!light.touch(selectedPoint: nil).isEdit(since: before))
    }
}
