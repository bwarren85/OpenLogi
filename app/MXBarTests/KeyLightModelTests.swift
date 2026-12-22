import Foundation
import Testing

/// Remembers what was sent, and which way.
@MainActor
private final class FakeLight: KeyLightSending {
    enum Sent: Equatable {
        case ordered([KeyLightCommand])
        case dragged(KeyLightCommand)
        case now([KeyLightCommand])
    }

    var isDonglePresent = true
    var failure: KeyLightFailure?
    var channel = KeyLightChannel.all
    var onDongleChange: ((Bool) -> Void)?
    var sent: [Sent] = []

    func send(_ commands: [KeyLightCommand]) { sent.append(.ordered(commands)) }
    func sendNow(_ commands: [KeyLightCommand]) { sent.append(.now(commands)) }
    func drag(_ command: KeyLightCommand) { sent.append(.dragged(command)) }
}

/// Answers with `result`, and counts the runs.
@MainActor
private final class FakeSensor: RoomSensorReading {
    var result: Result<Double, RoomSensorFailure> = .success(16)
    /// Until this is `false`, a run doesn't end.
    var isHeld = false
    var runs: [String] = []

    func lux(from shortcut: String) async throws(RoomSensorFailure) -> Double {
        runs.append(shortcut)
        while isHeld { try? await Task.sleep(for: .milliseconds(2)) }
        return try result.get()
    }
}

@MainActor
final class KeyLightModelTests {
    private let suite = "mxbar-tests-\(UUID().uuidString)"
    private let store: UserDefaults
    private let driver = FakeLight()
    private let sensor = FakeSensor()
    /// Noon, by the clock the fixed times use.
    private var time: Date

    init() throws {
        store = try #require(UserDefaults(suiteName: suite))
        time = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 5, day: 5, hour: 12)))
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    private func model(grace: Duration = .seconds(60), launchGrace: Duration = .seconds(60),
                       interval: Duration = .seconds(60), sensorInterval: Duration = .seconds(60))
        -> KeyLightModel {
        KeyLightModel(driver: driver, sensor: sensor, store: store, now: { [unowned self] in time },
                      gracePeriod: grace, launchGracePeriod: launchGrace, scheduleInterval: interval,
                      sensorInterval: sensorInterval)
    }

    /// Noon, when the time of day gives 80%, with the sensor in use: 16 lux
    /// gives 10%.
    private func sensorModel(interval: Duration = .seconds(60), sensorInterval: Duration = .seconds(60))
        -> KeyLightModel {
        let model = model(interval: interval, sensorInterval: sensorInterval)
        model.setSensorShortcut(" Room Lux ")
        model.setUsesRoomSensor(true)
        return model
    }

    /// Long enough for a run that shouldn't happen to happen.
    private func settle() async throws { try await Task.sleep(for: .milliseconds(50)) }

    private func wait(for done: () -> Bool) async throws {
        for _ in 0..<200 where !done() { try await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func theCameraLightsItAndItGoesDarkAfterTheGracePeriod() async throws {
        let model = model(grace: .milliseconds(20))
        model.cameraChanged(isStreaming: true)
        model.cameraChanged(isStreaming: false)
        #expect(model.isOn)
        try await wait { !model.isOn }
        #expect(driver.sent == [.ordered([.temperature(5600), .brightness(80)]), .ordered([.brightness(0)])])
    }

    @Test func aHandoverStopsTheGraceTimer() async throws {
        let model = model(grace: .milliseconds(20))
        model.cameraChanged(isStreaming: true)
        model.cameraChanged(isStreaming: false)
        model.cameraChanged(isStreaming: true)
        try await Task.sleep(for: .milliseconds(60))
        #expect(model.isOn)
        #expect(driver.sent.count == 1)
    }

    @Test func aLightLeftOnByACallThatEndedWhileMXBarWasDownGoesDark() async throws {
        model().cameraChanged(isStreaming: true)
        driver.sent = []
        let relaunched = model(launchGrace: .milliseconds(20))
        #expect(relaunched.isOn)
        try await wait { !relaunched.isOn }
        #expect(driver.sent == [.ordered([.brightness(0)])])
    }

    @Test func aCallStillGoingAtLaunchKeepsItsLight() async throws {
        model().cameraChanged(isStreaming: true)
        driver.sent = []
        // The usual grace period would be over before the camera is found.
        let relaunched = model(grace: .zero, launchGrace: .milliseconds(200))
        try await Task.sleep(for: .milliseconds(20))
        relaunched.cameraChanged(isStreaming: true)
        try await Task.sleep(for: .milliseconds(300))
        #expect(relaunched.isOn)
        #expect(driver.sent.isEmpty)
    }

    @Test func theTemperatureFollowsTheClockWhileTheLightIsOn() async throws {
        let model = model(interval: .milliseconds(10))
        model.commitBrightness(50)
        #expect(model.kelvin == 5600)
        time += 6.5 * 3600 // 18:30, halfway down
        try await wait { model.kelvin == 4400 }
        #expect(driver.sent.last == .ordered([.temperature(4400)]))
        #expect(driver.sent.count == 2)
    }

    @Test func theBrightnessFollowsTheClockInSteps() async throws {
        let model = model(interval: .milliseconds(10))
        model.setOn(true)
        time += 9 * 3600
        try await wait { model.brightness == 10 }
        let levels = driver.sent.dropFirst().flatMap { sent -> [KeyLightCommand] in
            if case .ordered(let commands) = sent { commands.filter { $0.kind == .brightness } } else { [] }
        }
        #expect(levels == stride(from: 70, through: 10, by: -10).map { .brightness($0) })
    }

    @Test func aChangedBrightnessSettingAppliesAtOnce() {
        let model = model()
        model.setOn(true)
        model.setDayBrightness(30)
        #expect(driver.sent.last == .ordered([.brightness(30)]))
    }

    @Test func withoutAutoTheBrightnessIsRemembered() {
        let model = model()
        model.setAdjustsBrightness(false)
        model.commitBrightness(35)
        model.setOn(false)
        #expect(model.brightness == 35)
        let relaunched = self.model()
        #expect(!relaunched.adjustsBrightness)
        relaunched.setOn(true)
        #expect(driver.sent.last == .ordered([.temperature(5600), .brightness(35)]))
    }

    /// A key or VoiceOver never lets go of the slider, so nothing else saves.
    @Test func adjustingIsThrottledAndSaved() {
        let model = model()
        model.setOn(true)
        model.adjustBrightness(41)
        model.adjustTemperature(4300)
        #expect(driver.sent.suffix(2) == [.dragged(.brightness(41)), .dragged(.temperature(4300))])
        let relaunched = self.model()
        #expect(relaunched.brightness == 41)
        #expect(relaunched.temperatureMode == .manual(4300))
    }

    @Test func whileOffItShowsWhatSwitchingOnWouldSend() {
        let model = model()
        #expect(model.kelvin == 5600)
        time += 12 * 3600
        #expect(model.kelvin == 3200)
        #expect(model.brightness == 10)
        model.commitTemperature(5000)
        #expect(model.kelvin == 5000)
        #expect(driver.sent.isEmpty)
    }

    @Test func slidersAreThrottledUntilLetGo() {
        let model = model()
        model.dragBrightness(30)
        model.dragBrightness(31)
        model.commitBrightness(32)
        model.dragTemperature(5000)
        model.commitTemperature(5100)
        #expect(driver.sent == [
            .ordered([.temperature(5600), .brightness(30)]), .dragged(.brightness(31)), .ordered([.brightness(32)]),
            .dragged(.temperature(5000)), .ordered([.temperature(5100)]),
        ])
    }

    @Test func changingTheScheduleSendsOnlyWhenItMatters() {
        let model = model()
        model.setDayKelvin(6000)
        #expect(driver.sent.isEmpty)
        model.setOn(true)
        model.setEveningKelvin(3000)
        #expect(driver.sent.count == 1)
        model.setDayKelvin(5000)
        #expect(driver.sent.last == .ordered([.temperature(5000)]))
    }

    @Test func suspendingSendsAtOnce() {
        let model = model()
        model.suspend()
        #expect(driver.sent.isEmpty)
        model.cameraChanged(isStreaming: true)
        model.suspend()
        #expect(driver.sent.last == .now([.brightness(0)]))
        #expect(!model.isOn)
    }

    @Test func aReturningDongleIsSentTheLightsState() {
        let model = model()
        driver.onDongleChange?(true)
        #expect(driver.sent.isEmpty)
        model.setOn(true)
        driver.onDongleChange?(false)
        driver.onDongleChange?(true)
        #expect(driver.sent == Array(repeating: .ordered([.temperature(5600), .brightness(80)]), count: 2))
    }

    @Test func settingsSurviveARelaunch() throws {
        let place = SunSchedule.Location(latitude: 51.5, longitude: -0.1)
        let channel = try #require(KeyLightChannel(rawValue: 3))
        let first = model()
        first.commitBrightness(70)
        first.setAutomation(false)
        first.setDayKelvin(6000)
        first.setEveningKelvin(3000)
        first.setDayBrightness(60)
        first.setNightBrightness(5)
        first.setLocation(place)
        first.setChannel(channel)
        driver.channel = .all

        let next = model()
        #expect(next.isOn)
        #expect(next.brightness == 70)
        #expect(!next.isAutomationOn)
        #expect(next.schedule == SunSchedule(day: 6000, evening: 3000, dayBrightness: 60, nightBrightness: 5,
                                             location: place))
        #expect(next.channel == channel)
        #expect(driver.channel == channel)
    }

    // MARK: The room sensor

    @Test func theLightStartsFromTheTimeOfDayThenTakesTheFirstReading() async throws {
        let model = sensorModel()
        model.setOn(true)
        #expect(model.brightness == 80)
        #expect(model.brightnessSource == .timeOfDay)
        try await wait { model.brightness == 10 }
        #expect(model.brightnessSource == .roomSensor)
        #expect(driver.sent == [.ordered([.temperature(5600), .brightness(80)]), .ordered([.brightness(10)])])
        #expect(sensor.runs == ["Room Lux"])
    }

    @Test func aRecentReadingIsUsedAtOnceAndAnOldOneIsNot() async throws {
        let model = sensorModel()
        model.setOn(true)
        try await wait { model.brightness == 10 }
        model.setOn(false)
        time += 4 * 60
        model.setOn(true)
        #expect(driver.sent.last == .ordered([.temperature(5600), .brightness(10)]))
        model.setOn(false)
        time += 2 * 60
        model.setOn(true)
        #expect(driver.sent.last == .ordered([.temperature(5600), .brightness(80)]))
        // Within a minute of the last run, so no other.
        try await settle()
        #expect(sensor.runs.count == 1)
    }

    @Test func theSensorIsReadAgainWhileTheLightIsOnAndNeverWhileItsOff() async throws {
        let model = sensorModel(sensorInterval: .milliseconds(10))
        try await settle()
        #expect(sensor.runs.isEmpty)
        model.setOn(true)
        try await wait { sensor.runs.count >= 3 }
        #expect(sensor.runs.count >= 3)
        model.setOn(false)
        let runs = sensor.runs.count
        try await settle()
        #expect(sensor.runs.count == runs)
    }

    @Test func aBrightnessSetByHandStopsTheSensorUntilAuto() async throws {
        let model = sensorModel(sensorInterval: .milliseconds(10))
        model.commitBrightness(60)
        try await settle()
        #expect(sensor.runs.isEmpty)
        model.useAutoBrightness()
        try await wait { model.brightness == 10 }
        #expect(model.brightness == 10)
    }

    @Test(arguments: [RoomSensorFailure.timedOut, .noNumber, .failed(1), .notStarted])
    func aFailedRunFallsBackToTheTimeOfDayInSteps(failure: RoomSensorFailure) async throws {
        let model = sensorModel(interval: .milliseconds(20), sensorInterval: .milliseconds(10))
        model.setOn(true)
        try await wait { model.brightness == 10 }
        sensor.result = .failure(failure)
        try await wait { model.brightness == 80 }
        #expect(model.brightness == 80)
        #expect(model.brightnessSource == .timeOfDay)
        #expect(model.sensorFailure == failure)
        #expect(driver.sent.contains(.ordered([.brightness(20)])))
        sensor.result = .success(16)
        try await wait { model.sensorFailure == nil }
        #expect(model.sensorFailure == nil)
    }

    @Test func aReadingThatArrivesInTheDarkSendsNothing() async throws {
        let model = sensorModel()
        sensor.isHeld = true
        model.setOn(true)
        try await wait { !sensor.runs.isEmpty }
        model.setOn(false)
        sensor.isHeld = false
        try await wait { model.brightnessSource == .roomSensor }
        #expect(!model.isOn)
        #expect(driver.sent.last == .ordered([.brightness(0)]))
        #expect(model.brightness == 10)
    }

    @Test func switchingTheSensorOffDropsItsReadingButKeepsItsName() async throws {
        let model = sensorModel(sensorInterval: .milliseconds(10))
        model.setOn(true)
        try await wait { model.brightness == 10 }
        model.setUsesRoomSensor(false)
        #expect(model.brightness == 80)
        #expect(model.brightnessSource == .timeOfDay)
        #expect(model.roomSensor.shortcut == "Room Lux")
        try await settle()
        let runs = sensor.runs.count
        try await settle()
        #expect(sensor.runs.count == runs)
    }

    @Test func aReadingFromARunSwitchedOffMeanwhileIsIgnored() async throws {
        let model = sensorModel()
        sensor.isHeld = true
        model.setOn(true)
        try await wait { !sensor.runs.isEmpty }
        model.setUsesRoomSensor(false)
        sensor.isHeld = false
        try await settle()
        #expect(model.brightness == 80)
        #expect(model.brightnessSource == .timeOfDay)
    }

    @Test func theSensorNeedsBothItsSwitchAndAName() async throws {
        let model = model(sensorInterval: .milliseconds(10))
        #expect(!model.roomSensor.isOn)
        model.setOn(true)
        model.setSensorShortcut("Room Lux")
        try await settle()
        model.setSensorShortcut("  ")
        model.setUsesRoomSensor(true)
        try await settle()
        #expect(sensor.runs.isEmpty)
    }

    @Test func withoutAutoTheSensorIsNeverRead() async throws {
        let model = sensorModel(interval: .milliseconds(10), sensorInterval: .milliseconds(10))
        model.setAdjustsBrightness(false)
        model.commitBrightness(35)
        try await settle()
        #expect(sensor.runs.isEmpty)
        #expect(model.brightness == 35)
    }

    @Test func theSensorIsOnlyReadWithTheDonglePluggedIn() async throws {
        let model = sensorModel(sensorInterval: .milliseconds(10))
        driver.isDonglePresent = false
        model.setOn(true)
        try await settle()
        #expect(sensor.runs.isEmpty)
        driver.isDonglePresent = true
        driver.onDongleChange?(true)
        try await wait { !sensor.runs.isEmpty }
        #expect(!sensor.runs.isEmpty)
        driver.isDonglePresent = false
        driver.onDongleChange?(false)
        let runs = sensor.runs.count
        try await settle()
        #expect(sensor.runs.count == runs)
    }

    @Test func aChangedCurveAppliesAtOnce() async throws {
        let model = sensorModel()
        model.setOn(true)
        try await wait { model.brightness == 10 }
        var curve = LuxCurve()
        curve.dim.brightness = 25
        model.setLuxCurve(curve)
        #expect(driver.sent.last == .ordered([.brightness(25)]))
    }

    @Test func theSensorsSettingsSurviveARelaunch() {
        let model = sensorModel()
        let curve = LuxCurve(dim: .init(lux: 10, brightness: 5), bright: .init(lux: 300, brightness: 80))
        model.setLuxCurve(curve)
        #expect(self.model().roomSensor == RoomSensor(isOn: true, shortcut: "Room Lux", curve: curve))
    }
}
