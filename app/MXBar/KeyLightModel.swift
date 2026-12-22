import Foundation
import Observation

/// The key light for the views, the camera and the clock. The light never
/// reports anything, so every value here is what MXBar last sent, or would
/// send.
@MainActor
@Observable
final class KeyLightModel {
    /// How long the camera has to stay stopped before the light goes dark, so
    /// a handover between apps doesn't blink. To be tuned on the real light.
    nonisolated static let gracePeriod: Duration = .seconds(4)
    /// The same for a light the camera lit before MXBar last stopped. Longer,
    /// because finding the camera at launch takes a few seconds.
    nonisolated static let launchGracePeriod: Duration = .seconds(15)
    /// How often to check what Auto gives while the light follows it.
    nonisolated static let scheduleInterval: Duration = .seconds(60)
    /// The least time between two runs of the room sensor's shortcut.
    nonisolated static let sensorInterval: Duration = .seconds(60)
    /// How old a reading can be and still count, in seconds.
    nonisolated static let readingLifetime: TimeInterval = 5 * 60

    private var light: KeyLightAutomation
    /// The temperature and brightness by day and by night, and the location for
    /// sun times.
    private(set) var schedule: SunSchedule
    /// Which lights listen.
    private(set) var channel: KeyLightChannel
    /// The shortcut that reads the room's light, and what to make of it.
    private(set) var roomSensor: RoomSensor
    /// Why the sensor's last run gave no reading; `nil` once one does.
    private(set) var sensorFailure: RoomSensorFailure?
    /// The last run's reading; `nil` if it failed.
    private var reading: (lux: Double, date: Date)?

    @ObservationIgnored private let driver: any KeyLightSending
    @ObservationIgnored private let sensor: any RoomSensorReading
    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let gracePeriod: Duration
    @ObservationIgnored private let launchGracePeriod: Duration
    @ObservationIgnored private let scheduleInterval: Duration
    @ObservationIgnored private let sensorInterval: Duration
    @ObservationIgnored private var grace: Task<Void, Never>?
    @ObservationIgnored private var ticking: Task<Void, Never>?
    @ObservationIgnored private var sensing: Task<Void, Never>?
    @ObservationIgnored private var lastSensorRun: ContinuousClock.Instant?

    /// How a change's commands go to the driver.
    private enum Delivery {
        case ordered
        /// At a rate the light can take, for a slider on the move.
        case throttled
        /// Before returning, for quitting and sleep.
        case atOnce
    }

    private static let lightKey = "keyLight.state"
    private static let scheduleKey = "keyLight.schedule"
    private static let channelKey = "keyLight.channel"
    private static let roomSensorKey = "keyLight.roomSensor"

    init(driver: any KeyLightSending, sensor: any RoomSensorReading = ShortcutSensor(),
         store: UserDefaults = .standard, now: @escaping () -> Date = { .now },
         gracePeriod: Duration = KeyLightModel.gracePeriod,
         launchGracePeriod: Duration = KeyLightModel.launchGracePeriod,
         scheduleInterval: Duration = KeyLightModel.scheduleInterval,
         sensorInterval: Duration = KeyLightModel.sensorInterval) {
        self.driver = driver
        self.sensor = sensor
        self.store = store
        self.now = now
        self.gracePeriod = gracePeriod
        self.launchGracePeriod = launchGracePeriod
        self.scheduleInterval = scheduleInterval
        self.sensorInterval = sensorInterval
        light = Self.load(Self.lightKey, from: store) ?? KeyLightAutomation()
        schedule = Self.load(Self.scheduleKey, from: store) ?? SunSchedule()
        roomSensor = Self.load(Self.roomSensorKey, from: store) ?? RoomSensor()
        channel = (store.object(forKey: Self.channelKey) as? Int).flatMap(KeyLightChannel.init) ?? .all
        driver.channel = channel
        driver.onDongleChange = { [weak self] present in
            if present { self?.handle(.dongleAppeared) } else { self?.followSensor() }
        }
        // Changes nothing that's saved.
        handle(.launched, saves: false)
    }

    // MARK: What the views show

    var isDonglePresent: Bool { driver.isDonglePresent }
    /// Why the last change didn't reach the dongle; `nil` once one does.
    var failure: KeyLightFailure? { driver.failure }
    var isOn: Bool { light.isOn }
    /// The level in effect, 1–100: what was last sent while the light is on,
    /// or what switching it on would send.
    var brightness: Int {
        light.brightnessMode == .auto && !light.isOn ? auto.brightness : light.brightness
    }
    var brightnessMode: KeyLightAutomation.BrightnessMode { light.brightnessMode }
    /// Where Auto's brightness comes from right now.
    var brightnessSource: KeyLightAutomation.Auto.Source { auto.brightnessSource }
    /// Whether brightness has an Auto at all.
    var adjustsBrightness: Bool { light.adjustsBrightness }
    var temperatureMode: KeyLightAutomation.TemperatureMode { light.temperatureMode }
    /// Whether the camera switches the light on and off.
    var isAutomationOn: Bool { light.automationOn }

    /// The Kelvin in effect: what was last sent while the light is on, or what
    /// switching it on would send.
    var kelvin: Int {
        switch light.temperatureMode {
        case .manual(let kelvin): kelvin
        case .schedule: (light.isOn ? light.lastSentKelvin : nil) ?? auto.kelvin
        }
    }

    private var auto: KeyLightAutomation.Auto {
        let now = now()
        let kelvin = schedule.kelvin(at: now)
        if let reading, now.timeIntervalSince(reading.date) < Self.readingLifetime {
            return KeyLightAutomation.Auto(
                kelvin: kelvin, brightness: roomSensor.curve.brightness(at: reading.lux),
                brightnessSource: .roomSensor)
        }
        return KeyLightAutomation.Auto(
            kelvin: kelvin, brightness: schedule.brightness(at: now), brightnessSource: .timeOfDay)
    }

    // MARK: What the user does

    func setOn(_ on: Bool) { handle(.setOn(on)) }

    /// The brightness slider moved. Saved when it's let go.
    func dragBrightness(_ percent: Int) { handle(.setBrightness(percent), delivery: .throttled, saves: false) }
    func commitBrightness(_ percent: Int) { handle(.setBrightness(percent)) }
    /// A key or VoiceOver moved the slider. There's no letting go, so each
    /// step is saved; a held key repeats faster than the light can take.
    func adjustBrightness(_ percent: Int) { handle(.setBrightness(percent), delivery: .throttled) }

    /// "Auto": set the brightness automatically again.
    func useAutoBrightness() { handle(.useAutoBrightness) }
    /// Off, brightness is one remembered level.
    func setAdjustsBrightness(_ on: Bool) { handle(.setAdjustsBrightness(on)) }

    /// The temperature slider moved. Saved when it's let go.
    func dragTemperature(_ kelvin: Int) { handle(.setTemperature(kelvin), delivery: .throttled, saves: false) }
    func commitTemperature(_ kelvin: Int) { handle(.setTemperature(kelvin)) }
    /// As `adjustBrightness`.
    func adjustTemperature(_ kelvin: Int) { handle(.setTemperature(kelvin), delivery: .throttled) }

    /// "Auto": follow the time of day again.
    func useSchedule() { handle(.useSchedule) }

    func setAutomation(_ on: Bool) { handle(.setAutomation(on)) }

    func setDayKelvin(_ kelvin: Int) {
        schedule.day = KeyLightCommand.steppedKelvin(kelvin)
        scheduleChanged()
    }

    func setEveningKelvin(_ kelvin: Int) {
        schedule.evening = KeyLightCommand.steppedKelvin(kelvin)
        scheduleChanged()
    }

    func setDayBrightness(_ percent: Int) {
        schedule.dayBrightness = percent.clamped(to: KeyLightAutomation.brightnessRange)
        scheduleChanged()
    }

    func setNightBrightness(_ percent: Int) {
        schedule.nightBrightness = percent.clamped(to: KeyLightAutomation.brightnessRange)
        scheduleChanged()
    }

    /// `nil` goes back to the fixed sunrise and sunset.
    func setLocation(_ location: SunSchedule.Location?) {
        schedule.location = location
        scheduleChanged()
    }

    /// Off, the shortcut never runs. Its name is kept.
    func setUsesRoomSensor(_ on: Bool) {
        roomSensor.isOn = on
        shortcutChanged()
    }

    func setSensorShortcut(_ name: String) {
        roomSensor.shortcut = name.trimmingCharacters(in: .whitespacesAndNewlines)
        shortcutChanged()
    }

    func setLuxCurve(_ curve: LuxCurve) {
        roomSensor.curve = curve
        roomSensorChanged()
    }

    /// A light that's on is sent its settings again on the new channel.
    func setChannel(_ channel: KeyLightChannel) {
        guard channel != self.channel else { return }
        self.channel = channel
        store.set(channel.rawValue, forKey: Self.channelKey)
        driver.channel = channel
        handle(.dongleAppeared)
    }

    // MARK: What happens around it

    /// The Brio started or stopped streaming, to any app.
    func cameraChanged(isStreaming: Bool) { handle(isStreaming ? .cameraStarted : .cameraStopped) }

    /// MXBar is quitting or the Mac is going to sleep: a light the camera
    /// switched on goes dark before this returns.
    func suspend() { handle(.suspending, delivery: .atOnce) }

    private func handle(_ event: KeyLightAutomation.Event, delivery: Delivery = .ordered, saves: Bool = true) {
        let response = light.handle(event, auto: auto)
        switch response.grace {
        case .start: startGrace(gracePeriod)
        case .startAtLaunch: startGrace(launchGracePeriod)
        case .cancel: grace?.cancel()
        case nil: break
        }
        send(response.commands, delivery)
        if saves { save(light, Self.lightKey) }
        followAuto()
        followSensor()
    }

    private func send(_ commands: [KeyLightCommand], _ delivery: Delivery) {
        guard let first = commands.first else { return }
        switch delivery {
        case .throttled where commands.count == 1: driver.drag(first)
        // A slider that switches the light on sends two, and in order.
        case .ordered, .throttled: driver.send(commands)
        case .atOnce: driver.sendNow(commands)
        }
    }

    private func scheduleChanged() {
        save(schedule, Self.scheduleKey)
        handle(.autoChanged)
    }

    /// What the old shortcut said no longer counts.
    private func shortcutChanged() {
        reading = nil
        sensorFailure = nil
        sensing?.cancel()
        sensing = nil
        roomSensorChanged()
    }

    private func roomSensorChanged() {
        save(roomSensor, Self.roomSensorKey)
        handle(.autoChanged)
    }

    private func startGrace(_ period: Duration) {
        grace?.cancel()
        grace = Task { [weak self] in
            try? await Task.sleep(for: period)
            guard !Task.isCancelled else { return }
            self?.handle(.graceElapsed)
        }
    }

    /// Check what Auto gives each minute, but only while the light follows it.
    private func followAuto() {
        guard light.isOn, light.temperatureMode == .schedule || light.brightnessMode == .auto else {
            ticking?.cancel()
            ticking = nil
            return
        }
        guard ticking == nil else { return }
        ticking = Task { [weak self, scheduleInterval] in
            while true {
                try? await Task.sleep(for: scheduleInterval)
                guard !Task.isCancelled, let self else { return }
                self.handle(.tick)
            }
        }
    }

    /// Read the room sensor now and each minute, but only while there's a
    /// light whose brightness follows it.
    private func followSensor() {
        guard driver.isDonglePresent, light.isOn, light.brightnessMode == .auto,
              roomSensor.shortcutToRun != nil else {
            sensing?.cancel()
            sensing = nil
            return
        }
        guard sensing == nil else { return }
        sensing = Task { [weak self, sensorInterval] in
            while true {
                // The last run may have been for a light since switched off.
                if let last = self?.lastSensorRun {
                    try? await Task.sleep(until: last + sensorInterval, clock: .continuous)
                }
                guard !Task.isCancelled, let self else { return }
                await self.readSensor()
            }
        }
    }

    /// A run that outlasts the light being on still leaves its reading for the
    /// next time.
    private func readSensor() async {
        guard let shortcut = roomSensor.shortcutToRun else { return }
        lastSensorRun = .now
        let result: Result<Double, RoomSensorFailure>
        do throws(RoomSensorFailure) {
            result = .success(try await sensor.lux(from: shortcut))
        } catch {
            result = .failure(error)
        }
        // Switched off or renamed meanwhile.
        guard shortcut == roomSensor.shortcutToRun else { return }
        switch result {
        case .success(let lux):
            reading = (lux, now())
            sensorFailure = nil
            handle(.sensorRead)
        case .failure(let failure):
            reading = nil
            sensorFailure = failure
        }
    }

    private func save(_ value: some Encodable, _ key: String) {
        store.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private static func load<Value: Decodable>(_ key: String, from store: UserDefaults) -> Value? {
        store.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }
}
