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
                       interval: Duration = .seconds(60), keepDelay: Duration = .seconds(60)) -> KeyLightModel {
        KeyLightModel(driver: driver, store: store, now: { [unowned self] in time },
                      gracePeriod: grace, launchGracePeriod: launchGrace, scheduleInterval: interval, keepDelay: keepDelay)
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
        #expect(driver.sent == [.ordered([.temperature(5600), .brightness(95)]), .ordered([.brightness(0)])])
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
        time += 6 * 3600 // 18:00, an hour before sunset
        try await wait { model.kelvin == 3900 }
        #expect(driver.sent.last == .ordered([.temperature(3900)]))
        #expect(driver.sent.count == 2)
    }

    @Test func theBrightnessFollowsTheClock() async throws {
        let model = model(interval: .milliseconds(10))
        model.setOn(true)
        time += 6 * 3600 // 18:00, an hour before sunset
        try await wait { model.brightness == 48 }
        #expect(driver.sent.last == .ordered([.temperature(3900), .brightness(48)]))
        #expect(driver.sent.count == 2)
    }

    /// A curve with its two points furthest into the day, those either side
    /// of noon, at `brightness` and `kelvin`.
    private func curve(_ curve: LightCurve, brightness: Int = 80, kelvin: Int = 5600) -> LightCurve {
        let furthest = curve.points.map { abs($0.offsetMinutes) }.max()
        var curve = curve
        for id in curve.points.filter({ abs($0.offsetMinutes) == furthest }).map(\.id) {
            curve.setBrightness(brightness, of: id)
            curve.setKelvin(kelvin, of: id)
        }
        return curve
    }

    @Test func aChangedCurveAppliesAtOnce() {
        let model = model()
        model.setOn(true)
        model.commitCurve(curve(model.schedule.curve, brightness: 30), as: .movePoint(1))
        #expect(driver.sent.last == .ordered([.brightness(30)]))
    }

    /// As with the panel's sliders: throttled, and saved when it's let go.
    @Test func draggingTheCurveIsThrottledAndSavedAtTheEnd() {
        let model = model()
        model.setOn(true)
        let dragged = curve(model.schedule.curve, brightness: 30, kelvin: 5000)
        model.dragCurve(dragged)
        #expect(driver.sent.suffix(2) == [.dragged(.temperature(5000)), .dragged(.brightness(30))])
        #expect(self.model().schedule.curve == LightCurve())
        model.commitCurve(dragged, as: .movePoint(1))
        #expect(self.model().schedule.curve == dragged)
        let stepped = curve(dragged, brightness: 31, kelvin: 5000)
        model.adjustCurve(stepped, as: .changeBrightness(1))
        #expect(driver.sent.last == .dragged(.brightness(31)))
        #expect(self.model().schedule.curve == stepped)
    }

    @Test func aCurveChangedElsewhereInTheDaySendsNothing() throws {
        let model = model()
        model.setOn(true)
        var curve = model.schedule.curve
        curve.setBrightness(5, of: 0)
        model.commitCurve(curve, as: .movePoint(1))
        #expect(driver.sent.count == 1)
    }

    // MARK: Learning

    @Test func aSteadyValueIsOfferedAndKept() async throws {
        let model = model(keepDelay: .milliseconds(20))
        model.setOn(true)
        model.commitBrightness(70)
        #expect(model.keepPrompt == nil)
        let offer = KeepOffer(brightness: 70, kelvin: nil, differences: [.dimmer])
        try await wait { model.keepPrompt == .offer(offer, at: time) }
        driver.sent = []
        model.keep()
        #expect(model.keepPrompt == .kept(offer, at: time, isWholeNight: false))
        #expect(model.brightnessMode == .auto)
        #expect(model.brightness == 70)
        #expect(model.schedule.level(at: time).percent == 70)
        // The light already has it.
        #expect(driver.sent.isEmpty)
        #expect(self.model().schedule.curve == model.schedule.curve)
    }

    @Test func undoPutsTheCurveBackAndLeavesTheLightAsItIs() async throws {
        let model = model(keepDelay: .milliseconds(20))
        model.setOn(true)
        model.commitBrightness(70)
        model.commitTemperature(4000)
        try await wait { model.keepPrompt != nil }
        model.keep()
        model.undoKeep()
        #expect(model.schedule.curve == LightCurve())
        #expect(self.model().schedule.curve == LightCurve())
        #expect(model.brightnessMode == .manual)
        #expect(model.brightness == 70)
        #expect(model.temperatureMode == .manual(4000))
        // Taken back, so not offered again until something else is set.
        try await Task.sleep(for: .milliseconds(60))
        #expect(model.keepPrompt == nil)
        model.commitBrightness(20)
        try await wait { model.keepPrompt != nil }
        #expect(model.keepPrompt != nil)
    }

    @Test func aKeptNightIsSaidAndUndoPutsBothEndsBack() async throws {
        let model = model(keepDelay: .milliseconds(20))
        time += 11 * 3600 // 23:00
        model.commitBrightness(15)
        let offer = KeepOffer(brightness: 15, kelvin: nil, differences: [.brighter])
        try await wait { model.keepPrompt == .offer(offer, at: time) }
        driver.sent = []
        model.keep()
        #expect(model.keepPrompt == .kept(offer, at: time, isWholeNight: true))
        #expect(model.schedule.curve.points.map(\.brightness) == LightCurve().points.map { $0.brightness == 10 ? 15 : $0.brightness })
        #expect(model.brightnessMode == .auto)
        #expect(driver.sent.isEmpty)
        model.undoKeep()
        #expect(model.schedule.curve == LightCurve())
        #expect(self.model().schedule.curve == LightCurve())
        #expect(model.brightness == 15)
    }

    @Test func undoAfterTheLightWentDarkOnlyPutsTheCurveBack() async throws {
        let model = model(keepDelay: .milliseconds(20))
        model.commitBrightness(70)
        try await wait { model.keepPrompt != nil }
        model.keep()
        model.setOn(false)
        driver.sent = []
        model.undoKeep()
        #expect(model.schedule.curve == LightCurve())
        #expect(!model.isOn)
        #expect(driver.sent.isEmpty)
    }

    @Test func theOfferGoesWithAutoOrTheLight() async throws {
        let model = model(keepDelay: .milliseconds(20))
        for end in [{ model.useAutoBrightness() }, { model.setOn(false) }] {
            model.commitBrightness(70)
            try await wait { model.keepPrompt != nil }
            #expect(model.keepPrompt != nil)
            end()
            #expect(model.keepPrompt == nil)
        }
    }

    @Test func undoIsThereUntilThePanelClosesOrTheCurveChanges() async throws {
        let model = model(keepDelay: .milliseconds(20))
        for (percent, end) in [(95, { model.panelClosed() }), (30, { model.commitCurve(LightCurve(), as: .movePoint(1)) })] {
            model.commitBrightness(percent)
            try await wait { model.keepPrompt != nil }
            model.keep()
            end()
            #expect(model.keepPrompt == nil)
            let curve = model.schedule.curve
            model.undoKeep()
            #expect(model.schedule.curve == curve)
        }
    }

    /// The curve moves on while the light stays as set.
    @Test func theOfferFollowsTheClock() async throws {
        let model = model(interval: .milliseconds(10), keepDelay: .zero)
        model.commitBrightness(95)
        model.commitTemperature(5600)
        #expect(model.keepPrompt == nil)
        time += 7 * 3600
        try await wait { model.keepPrompt != nil }
        let offer = KeepOffer(brightness: 95, kelvin: 5600, differences: [.brighter, .cooler])
        #expect(model.keepPrompt == .offer(offer, at: time))
    }

    // MARK: By hand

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
        #expect(driver.sent == Array(repeating: .ordered([.temperature(5600), .brightness(95)]), count: 2))
    }

    @Test func settingsSurviveARelaunch() throws {
        let place = SunSchedule.Location(latitude: 51.5, longitude: -0.1, name: "London")
        let channel = try #require(KeyLightChannel(rawValue: 3))
        let first = model()
        let curve = curve(first.schedule.curve, brightness: 60, kelvin: 6000)
        first.commitBrightness(70)
        first.setAutomation(false)
        first.commitCurve(curve, as: .movePoint(1))
        first.setLocation(place)
        first.setChannel(channel)
        driver.channel = .all

        let next = model()
        #expect(next.isOn)
        #expect(next.brightness == 70)
        #expect(!next.isAutomationOn)
        #expect(next.schedule == SunSchedule(curve: curve, location: place))
        #expect(next.channel == channel)
        #expect(driver.channel == channel)
        next.setLocation(nil)
        #expect(self.model().schedule.location == nil)
    }

    // MARK: What older versions saved

    @Test func theFourOldValuesBecomeTheCurveOnce() {
        let saved = #"{"day":6000,"evening":3000,"dayBrightness":70,"nightBrightness":5,"location":{"latitude":-33.8,"longitude":151.2}}"#
        store.set(Data(saved.utf8), forKey: "keyLight.schedule")
        let first = model()
        #expect(first.schedule == SunSchedule(
            curve: LightCurve(day: 6000, evening: 3000, dayBrightness: 70, nightBrightness: 5),
            location: .init(latitude: -33.8, longitude: 151.2)))
        first.setLocation(nil)
        let edited = curve(first.schedule.curve, brightness: 20)
        first.commitCurve(edited, as: .movePoint(1))
        // The old values are still there, and aren't read again.
        #expect(model().schedule == SunSchedule(curve: edited))
    }

    private var savedCurve: LightCurve? {
        store.data(forKey: "keyLight.curve").flatMap { try? JSONDecoder().decode(LightCurve.self, from: $0) }
    }

    /// The four points every setup began with, until the curve of ten.
    @Test func aSavedCurveNeverChangedFromTheFirstDefaultGetsTheNewOne() throws {
        store.set(try JSONEncoder().encode(LightCurve.firstDefault), forKey: "keyLight.curve")
        #expect(model().schedule.curve == LightCurve())
        #expect(savedCurve == LightCurve())
        #expect(model().schedule.curve == LightCurve())
    }

    @Test func aSavedCurveThatWasChangedIsLeftAlone() throws {
        var changed = LightCurve.firstDefault
        changed.setBrightness(81, of: 1)
        store.set(try JSONEncoder().encode(changed), forKey: "keyLight.curve")
        #expect(model().schedule.curve == changed)
        #expect(savedCurve == changed)
    }

    @Test func aSavedCurveThatCannotBeReadFallsBack() {
        store.set(Data(#"{"points":[]}"#.utf8), forKey: "keyLight.curve")
        #expect(model().schedule == SunSchedule())
    }

    @Test func theCameraSwitchesItOnUnlessToldOtherwise() {
        #expect(model().isAutomationOn)
    }

    @Test func whatAnOlderVersionSavedForItsLightMeterIsRemoved() {
        store.set(Data("{}".utf8), forKey: "keyLight.roomSensor")
        _ = model()
        #expect(store.object(forKey: "keyLight.roomSensor") == nil)
    }
}
