import Foundation
import Testing

struct KeyLightAutomationTests {
    private var light = KeyLightAutomation()

    private static let on: [KeyLightCommand] = [.temperature(4300), .brightness(40)]
    private static let nothing = KeyLightAutomation.Response()

    /// Has the light handle `event` while the schedule says `scheduled` and
    /// Auto gives `brightness`.
    @discardableResult
    private mutating func on(_ event: KeyLightAutomation.Event, scheduled: Int = 4300, brightness: Int = 40,
                             from source: KeyLightAutomation.Auto.Source = .timeOfDay)
        -> KeyLightAutomation.Response {
        light.handle(event, auto: .init(kelvin: scheduled, brightness: brightness, brightnessSource: source))
    }

    // MARK: The camera

    @Test mutating func aCameraStartLightsAtTheScheduledTemperatureThenAutosBrightness() {
        let response = on(.cameraStarted)
        #expect(response.commands == Self.on)
        #expect(light.isOn)
    }

    @Test mutating func aCameraStartUsesAManualTemperature() {
        on(.setTemperature(6000))
        let response = on(.cameraStarted)
        #expect(response.commands == [.temperature(6000), .brightness(40)])
    }

    @Test mutating func aCameraStopGoesDarkOnlyAfterTheGracePeriod() {
        on(.cameraStarted)
        let stop = on(.cameraStopped)
        #expect(stop == .init(grace: .start))
        #expect(light.isOn)
        let elapsed = on(.graceElapsed)
        #expect(elapsed.commands == [.brightness(0)])
        #expect(!light.isOn)
        #expect(light.brightness == 40)
    }

    @Test mutating func aHandoverInsideTheGracePeriodSendsNothing() {
        on(.cameraStarted)
        on(.cameraStopped)
        let restart = on(.cameraStarted)
        #expect(restart == .init(grace: .cancel))
        let late = on(.graceElapsed)
        #expect(late == Self.nothing)
        #expect(light.isOn)
    }

    @Test mutating func aRepeatedStartOrStopIsIgnored() {
        let idleStop = on(.cameraStopped)
        on(.cameraStarted)
        let start = on(.cameraStarted)
        on(.cameraStopped)
        let stop = on(.cameraStopped)
        #expect(idleStop == Self.nothing)
        #expect(start == Self.nothing)
        #expect(stop == Self.nothing)
    }

    @Test mutating func aLightSwitchedOnByHandAlsoGoesDarkWhenTheCameraStops() {
        on(.setOn(true))
        let start = on(.cameraStarted)
        #expect(start.commands == Self.on)
        on(.cameraStopped)
        let elapsed = on(.graceElapsed)
        #expect(elapsed.commands == [.brightness(0)])
    }

    // MARK: Automation switched off

    @Test mutating func withAutomationOffTheCameraChangesNothing() {
        on(.setAutomation(false))
        let start = on(.cameraStarted)
        let stop = on(.cameraStopped)
        #expect(start == Self.nothing)
        #expect(stop == Self.nothing)
        #expect(!light.isOn)
    }

    @Test mutating func switchingAutomationOffMidStreamLeavesTheLightOn() {
        on(.cameraStarted)
        let off = on(.setAutomation(false))
        let stop = on(.cameraStopped)
        #expect(off == Self.nothing)
        #expect(stop == Self.nothing)
        #expect(light.isOn)
    }

    @Test mutating func switchingAutomationOffCancelsTheGracePeriod() {
        on(.cameraStarted)
        on(.cameraStopped)
        let off = on(.setAutomation(false))
        let late = on(.graceElapsed)
        #expect(off == .init(grace: .cancel))
        #expect(late == Self.nothing)
        #expect(light.isOn)
    }

    @Test mutating func switchingAutomationOnMidStreamLightsAtOnce() {
        on(.setAutomation(false))
        on(.cameraStarted)
        let response = on(.setAutomation(true))
        #expect(response.commands == Self.on)
        #expect(light.isOn)
    }

    @Test mutating func switchingAutomationOnWithTheCameraIdleSendsNothing() {
        on(.setAutomation(false))
        let response = on(.setAutomation(true))
        #expect(response == Self.nothing)
    }

    // MARK: By hand

    @Test mutating func theSwitchSendsTemperatureThenBrightnessAndOffIsBrightnessZero() {
        let on = on(.setOn(true))
        #expect(on.commands == Self.on)
        let off = self.on(.setOn(false))
        #expect(off.commands == [.brightness(0)])
        #expect(!light.isOn)
        #expect(light.brightness == 40)
    }

    @Test mutating func offMidCallStaysOffUntilTheNextStart() {
        on(.cameraStarted)
        on(.setOn(false))
        let tick = on(.tick, scheduled: 4200)
        let stop = on(.cameraStopped)
        #expect(tick == Self.nothing)
        #expect(stop == Self.nothing)
        #expect(!light.isOn)
        let start = on(.cameraStarted)
        #expect(start.commands == Self.on)
    }

    /// Switched on again after a call, it's no longer the call's light.
    @Test mutating func offInTheGracePeriodEndsIt() {
        on(.cameraStarted)
        on(.cameraStopped)
        let off = on(.setOn(false))
        on(.setOn(true))
        let late = on(.graceElapsed)
        #expect(off == .init(commands: [.brightness(0)], grace: .cancel))
        #expect(late == Self.nothing)
        #expect(light.isOn)
    }

    @Test mutating func theBrightnessSliderSends() {
        on(.setOn(true))
        let response = on(.setBrightness(70))
        #expect(response.commands == [.brightness(70)])
        #expect(light.brightness == 70)
    }

    @Test mutating func theBrightnessSliderSwitchesTheLightOn() {
        let first = on(.setBrightness(70))
        let second = on(.setBrightness(71))
        #expect(first.commands == [.temperature(4300), .brightness(70)])
        #expect(second.commands == [.brightness(71)])
        #expect(light.isOn)
    }

    /// 0 would be off, which is the switch's job.
    @Test mutating func brightnessStaysWithinOneToAHundred() {
        on(.setBrightness(0))
        #expect(light.brightness == 1)
        on(.setBrightness(140))
        #expect(light.brightness == 100)
    }

    // MARK: Brightness Auto

    @Test(arguments: [KeyLightAutomation.Event.cameraStarted, .setOn(true)])
    mutating func switchingOnUsesAutosBrightnessInFull(lit: KeyLightAutomation.Event) {
        let first = on(lit, brightness: 10)
        on(.setOn(false))
        let later = on(.setOn(true), brightness: 90)
        #expect(first.commands == [.temperature(4300), .brightness(10)])
        #expect(later.commands == [.temperature(4300), .brightness(90)])
    }

    @Test mutating func ticksMoveTheBrightnessByTenAtMost() {
        on(.setOn(true), brightness: 40)
        let up = (1...4).map { _ in on(.tick, brightness: 65).commands }
        #expect(up == [[.brightness(50)], [.brightness(60)], [.brightness(65)], []])
        let down = (1...3).map { _ in on(.tick, brightness: 48).commands }
        #expect(down == [[.brightness(55)], [.brightness(48)], []])
    }

    @Test mutating func aTickSendsTemperatureThenBrightness() {
        on(.setOn(true))
        let tick = on(.tick, scheduled: 4200, brightness: 41)
        #expect(tick.commands == [.temperature(4200), .brightness(41)])
    }

    @Test mutating func ticksAndReadingsLeaveADarkLightAlone() {
        let tick = on(.tick, brightness: 90)
        let reading = on(.sensorRead, brightness: 90, from: .roomSensor)
        let settings = on(.autoChanged, brightness: 90)
        #expect(tick == Self.nothing)
        #expect(reading == Self.nothing)
        #expect(settings == Self.nothing)
        #expect(!light.isOn)
    }

    @Test mutating func theFirstReadingAfterAStartFromTheTimeOfDayAppliesInFull() {
        on(.setOn(true), brightness: 80)
        let first = on(.sensorRead, brightness: 10, from: .roomSensor)
        let next = on(.sensorRead, brightness: 60, from: .roomSensor)
        let tick = on(.tick, brightness: 60, from: .roomSensor)
        #expect(first.commands == [.brightness(10)])
        #expect(next == Self.nothing)
        #expect(tick.commands == [.brightness(20)])
    }

    @Test mutating func theFirstReadingStillAppliesInFullAfterFailedOnes() {
        on(.setOn(true), brightness: 80)
        on(.tick, brightness: 80)
        let first = on(.sensorRead, brightness: 10, from: .roomSensor)
        #expect(first.commands == [.brightness(10)])
    }

    @Test mutating func aStartFromAReadingIsFollowedByGradualChanges() {
        on(.setOn(true), brightness: 10, from: .roomSensor)
        let reading = on(.sensorRead, brightness: 60, from: .roomSensor)
        #expect(reading == Self.nothing)
    }

    @Test mutating func aSensorThatFailsAndRecoversChangesTheLightGradually() {
        on(.setOn(true), brightness: 10, from: .roomSensor)
        let failed = on(.tick, brightness: 80)
        let recovered = on(.sensorRead, brightness: 50, from: .roomSensor)
        let tick = on(.tick, brightness: 50, from: .roomSensor)
        #expect(failed.commands == [.brightness(20)])
        #expect(recovered == Self.nothing)
        #expect(tick.commands == [.brightness(30)])
    }

    @Test mutating func aBrightnessSetByHandHoldsUntilTheLightGoesDark() {
        on(.cameraStarted)
        on(.setBrightness(70))
        let tick = on(.tick, brightness: 10)
        let reading = on(.sensorRead, brightness: 10, from: .roomSensor)
        let settings = on(.autoChanged, brightness: 10)
        #expect(tick == Self.nothing)
        #expect(reading == Self.nothing)
        #expect(settings == Self.nothing)
        on(.cameraStopped)
        #expect(light.brightnessMode == .manual)
        on(.graceElapsed)
        #expect(light.brightnessMode == .auto)
        let next = on(.cameraStarted, brightness: 10)
        #expect(next.commands == [.temperature(4300), .brightness(10)])
    }

    @Test mutating func autoBrightnessReturnsInFullAndLeavesTheTemperature() {
        on(.setOn(true))
        on(.setBrightness(90))
        on(.setTemperature(5000))
        let auto = on(.useAutoBrightness, brightness: 10)
        #expect(auto.commands == [.brightness(10)])
        #expect(light.brightnessMode == .auto)
        #expect(light.temperatureMode == .manual(5000))
    }

    @Test mutating func aChangedSettingAppliesInFull() {
        on(.setOn(true))
        let response = on(.autoChanged, scheduled: 5000, brightness: 90)
        #expect(response.commands == [.temperature(5000), .brightness(90)])
    }

    /// Only a light that was dark takes a new brightness in full.
    @Test(arguments: [KeyLightAutomation.Event.cameraStarted, .dongleAppeared])
    mutating func aLightAlreadyOnIsSentTheBrightnessItHas(event: KeyLightAutomation.Event) {
        on(.setOn(true))
        let response = on(event, brightness: 90)
        #expect(response.commands == Self.on)
    }

    // MARK: Brightness Auto switched off

    @Test mutating func withoutAutoTheBrightnessIsOneRememberedLevel() {
        on(.setAdjustsBrightness(false))
        on(.setBrightness(70))
        on(.setOn(false))
        #expect(light.brightnessMode == .manual)
        let lit = on(.cameraStarted, brightness: 10)
        let tick = on(.tick, brightness: 10)
        let reading = on(.sensorRead, brightness: 10, from: .roomSensor)
        let auto = on(.useAutoBrightness, brightness: 10)
        #expect(lit.commands == [.temperature(4300), .brightness(70)])
        #expect(tick == Self.nothing)
        #expect(reading == Self.nothing)
        #expect(auto == Self.nothing)
    }

    @Test mutating func withoutAutoTheTemperatureStillFollowsTheDay() {
        on(.setAdjustsBrightness(false))
        on(.setOn(true))
        let tick = on(.tick, scheduled: 4200, brightness: 10)
        #expect(tick.commands == [.temperature(4200)])
    }

    @Test mutating func switchingAutoOffKeepsTheLevelAndOnAppliesItInFull() {
        on(.setOn(true))
        let off = on(.setAdjustsBrightness(false), brightness: 90)
        #expect(off == Self.nothing)
        #expect(light.brightness == 40)
        let back = on(.setAdjustsBrightness(true), brightness: 90)
        #expect(back.commands == [.brightness(90)])
        #expect(light.brightnessMode == .auto)
    }

    // MARK: Temperature

    @Test mutating func theTemperatureSliderIsManualAndSendsInSteps() {
        on(.setOn(true))
        let response = on(.setTemperature(5049))
        #expect(response.commands == [.temperature(5000)])
        #expect(light.temperatureMode == .manual(5000))
        let tick = on(.tick, scheduled: 4200)
        #expect(tick == Self.nothing)
    }

    @Test mutating func aTemperatureSetWhileOffWaitsForTheNextSwitchOn() {
        let response = on(.setTemperature(5000))
        #expect(response == Self.nothing)
        #expect(!light.isOn)
        let on = on(.setOn(true))
        #expect(on.commands == [.temperature(5000), .brightness(40)])
    }

    @Test mutating func aManualTemperatureEndsWhenTheLightGoesDark() {
        on(.cameraStarted)
        on(.setTemperature(5000))
        on(.cameraStopped)
        #expect(light.temperatureMode == .manual(5000))
        on(.graceElapsed)
        #expect(light.temperatureMode == .schedule)

        on(.setOn(true))
        on(.setTemperature(5000))
        on(.setOn(false))
        #expect(light.temperatureMode == .schedule)
    }

    @Test mutating func aManualTemperatureSurvivesAHandover() {
        on(.cameraStarted)
        on(.setTemperature(5000))
        on(.cameraStopped)
        on(.cameraStarted)
        #expect(light.temperatureMode == .manual(5000))
    }

    @Test mutating func autoReturnsToTheSchedule() {
        on(.setTemperature(5000))
        let whileOff = on(.useSchedule)
        #expect(whileOff == Self.nothing)
        #expect(light.temperatureMode == .schedule)

        on(.setOn(true))
        on(.setTemperature(5000))
        let whileOn = on(.useSchedule, scheduled: 4200)
        #expect(whileOn.commands == [.temperature(4200)])
    }

    @Test(arguments: [KeyLightAutomation.Event.cameraStarted, .setOn(true)])
    mutating func ticksSendOnlyWhenTheStepChanges(lit: KeyLightAutomation.Event) {
        let dark = on(.tick, scheduled: 4200)
        on(lit)
        let same = on(.tick)
        let changed = on(.tick, scheduled: 4200)
        let again = on(.tick, scheduled: 4200)
        #expect(dark == Self.nothing)
        #expect(same == Self.nothing)
        #expect(changed.commands == [.temperature(4200)])
        #expect(again == Self.nothing)
    }

    // MARK: Launch

    /// What a relaunch restores after MXBar stopped without a goodbye.
    private mutating func relaunch() throws {
        light = try JSONDecoder().decode(KeyLightAutomation.self, from: JSONEncoder().encode(light))
    }

    @Test mutating func aLightTheCameraLitBeforeARelaunchGoesDarkAfterTheLaunchGrace() throws {
        on(.cameraStarted)
        try relaunch()
        let launch = on(.launched)
        #expect(launch == .init(grace: .startAtLaunch))
        #expect(light.isOn)
        let elapsed = on(.graceElapsed)
        #expect(elapsed.commands == [.brightness(0)])
        #expect(!light.isOn)
    }

    @Test mutating func aCallStillGoingAfterARelaunchKeepsTheLightWithoutSending() throws {
        on(.cameraStarted)
        try relaunch()
        on(.launched)
        let start = on(.cameraStarted)
        let late = on(.graceElapsed)
        #expect(start == .init(grace: .cancel))
        #expect(late == Self.nothing)
        #expect(light.isOn)
        let stop = on(.cameraStopped)
        #expect(stop == .init(grace: .start))
    }

    @Test mutating func aDongleFoundInTheLaunchGraceIsSentTheLightsState() throws {
        on(.cameraStarted)
        try relaunch()
        on(.launched)
        let dongle = on(.dongleAppeared)
        let elapsed = on(.graceElapsed)
        #expect(dongle == .init(commands: Self.on))
        #expect(elapsed.commands == [.brightness(0)])
    }

    @Test mutating func launchingLeavesAnyOtherLightAlone() throws {
        let dark = on(.launched)
        on(.setOn(true))
        try relaunch()
        let byHand = on(.launched)
        #expect(dark == Self.nothing)
        #expect(byHand == Self.nothing)
        #expect(light.isOn)
    }

    @Test mutating func launchingWithAutomationOffLeavesTheLight() throws {
        on(.cameraStarted)
        on(.setAutomation(false))
        try relaunch()
        let launch = on(.launched)
        #expect(launch == Self.nothing)
        #expect(light.isOn)
    }

    // MARK: The dongle, quitting and sleep

    @Test mutating func aReturningDongleGetsTheLightsStateOnlyIfItWasOn() {
        let off = on(.dongleAppeared)
        #expect(off == Self.nothing)
        on(.setOn(true))
        let lit = on(.dongleAppeared, scheduled: 4200)
        #expect(lit.commands == [.temperature(4200), .brightness(40)])
    }

    @Test mutating func quittingDarkensALightTheCameraLit() {
        on(.cameraStarted)
        on(.setTemperature(5000))
        let response = on(.suspending)
        #expect(response.commands == [.brightness(0)])
        #expect(!light.isOn)
        #expect(light.temperatureMode == .schedule)
    }

    /// On wake MXBar says again whether the camera is streaming.
    @Test mutating func aCallThatOutlastsSleepIsLitAgain() {
        on(.cameraStarted)
        on(.suspending)
        let wake = on(.cameraStarted)
        #expect(wake.commands == Self.on)
        on(.cameraStopped)
        let elapsed = on(.graceElapsed)
        #expect(elapsed.commands == [.brightness(0)])
    }

    @Test mutating func aCallThatEndedInSleepStaysDark() {
        on(.cameraStarted)
        on(.suspending)
        let wake = on(.cameraStopped)
        #expect(wake == Self.nothing)
        #expect(!light.isOn)
    }

    @Test mutating func wakingSendsNothingWhenSleepDarkenedNothing() {
        on(.suspending)
        let idle = on(.cameraStopped)
        on(.cameraStarted)
        on(.setOn(false))
        on(.suspending)
        let switchedOff = on(.cameraStarted)
        #expect(idle == Self.nothing)
        #expect(switchedOff == Self.nothing)
        #expect(!light.isOn)
    }

    @Test mutating func quittingInTheGracePeriodDoesntWaitForIt() {
        on(.cameraStarted)
        on(.cameraStopped)
        let response = on(.suspending)
        #expect(response == .init(commands: [.brightness(0)], grace: .cancel))
    }

    @Test mutating func quittingLeavesALightSwitchedOnByHand() {
        on(.setOn(true))
        let idle = on(.suspending)
        on(.cameraStarted)
        let streaming = on(.suspending)
        #expect(idle == Self.nothing)
        #expect(streaming == Self.nothing)
        #expect(light.isOn)
    }

    @Test mutating func quittingLeavesTheLightWithAutomationOff() {
        on(.cameraStarted)
        on(.setAutomation(false))
        let response = on(.suspending)
        #expect(response == Self.nothing)
        #expect(light.isOn)
    }

    // MARK: Saving

    @Test mutating func whatTheUserSetSurvivesARelaunchButTheCameraDoesnt() throws {
        on(.cameraStarted)
        on(.setTemperature(5000))
        var restored = try JSONDecoder().decode(
            KeyLightAutomation.self, from: JSONEncoder().encode(light))
        #expect(restored.brightness == 40)
        #expect(restored.isOn)
        #expect(restored.automationOn)
        #expect(restored.temperatureMode == .manual(5000))
        #expect(!restored.isStreaming)
        // MXBar crashed mid-call: the light is still the camera's to darken.
        let response = restored.handle(
            .suspending, auto: .init(kelvin: 4300, brightness: 40, brightnessSource: .timeOfDay))
        #expect(response.commands == [.brightness(0)])
    }

    @Test mutating func theBrightnessModeAndItsSwitchAreSaved() throws {
        on(.setBrightness(70))
        try relaunch()
        #expect(light.brightnessMode == .manual)
        on(.setAdjustsBrightness(false))
        try relaunch()
        #expect(!light.adjustsBrightness)
        #expect(light.brightnessMode == .manual)
    }

    /// As saved before brightness had an Auto.
    @Test mutating func anOlderSavedLightComesBackInAuto() throws {
        let saved = #"{"brightness":35,"isOn":true,"temperatureMode":{"manual":{"_0":5000}},"automationOn":false,"isLitByCamera":true}"#
        light = try JSONDecoder().decode(KeyLightAutomation.self, from: Data(saved.utf8))
        #expect(light.brightness == 35)
        #expect(light.brightnessMode == .auto)
        #expect(light.adjustsBrightness)
        #expect(light.isOn)
        #expect(light.temperatureMode == .manual(5000))
        #expect(!light.automationOn)
        #expect(light.isLitByCamera)
    }
}
