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

@MainActor
final class KeyLightModelTests {
    private let suite = "mxbar-tests-\(UUID().uuidString)"
    private let store: UserDefaults
    private let driver = FakeLight()
    /// Noon, by the clock the fixed times use.
    private var time: Date

    init() throws {
        store = try #require(UserDefaults(suiteName: suite))
        time = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 5, day: 5, hour: 12)))
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    private func model(grace: Duration = .seconds(60), launchGrace: Duration = .seconds(60),
                       interval: Duration = .seconds(60)) -> KeyLightModel {
        KeyLightModel(driver: driver, store: store, now: { [unowned self] in time },
                      gracePeriod: grace, launchGracePeriod: launchGrace, scheduleInterval: interval)
    }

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

    @Test func whatAnOlderVersionSavedForItsLightMeterIsRemoved() {
        store.set(Data("{}".utf8), forKey: "keyLight.roomSensor")
        _ = model()
        #expect(store.object(forKey: "keyLight.roomSensor") == nil)
    }
}
