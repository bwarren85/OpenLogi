import Foundation
import Observation
import os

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
    /// How often to check what Auto gives while the light is on.
    nonisolated static let scheduleInterval: Duration = .seconds(60)

    private var light: KeyLightAutomation
    /// The curve through the day, and the location for sun times.
    private(set) var schedule: SunSchedule
    /// Which lights listen.
    private(set) var channel: KeyLightChannel
    /// The panel's line about making what's set by hand the usual.
    private(set) var keepPrompt: KeepPrompt?
    /// Undo and redo for the curve, in the window that shows it.
    let curveHistory = LightCurveHistory()
    /// What a drag of the curve that hasn't been let go will be saved as.
    @ObservationIgnored private var unfinishedDrag: LightCurveEdit?
    /// The drag in hand has been finished for it, and may not know.
    @ObservationIgnored private var isCurveDragOver = false

    enum KeepPrompt: Equatable {
        /// Offered, with the time it would be kept for.
        case offer(KeepOffer, at: Date)
        /// Kept, for that time or the whole night, and can be undone.
        case kept(KeepOffer, at: Date, isWholeNight: Bool)
    }

    @ObservationIgnored private let driver: any KeyLightSending
    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let gracePeriod: Duration
    @ObservationIgnored private let launchGracePeriod: Duration
    @ObservationIgnored private let scheduleInterval: Duration
    @ObservationIgnored private let keepDelay: Duration
    /// When a value was last set by hand, to tell when it's settled.
    @ObservationIgnored private var handSetAt = ContinuousClock.now
    /// The user took back what they kept, so it isn't offered again until they
    /// set something else.
    @ObservationIgnored private var isKeepDeclined = false
    /// The curve before the last Keep, for Undo.
    @ObservationIgnored private var curveBeforeKeep: LightCurve?
    @ObservationIgnored private var settling: Task<Void, Never>?
    @ObservationIgnored private var grace: Task<Void, Never>?
    @ObservationIgnored private var ticking: Task<Void, Never>?

    /// How a change's commands go to the driver.
    private enum Delivery {
        case ordered
        /// At a rate the light can take, for a slider on the move.
        case throttled
        /// Before returning, for quitting and sleep.
        case atOnce
    }

    private static let log = Logger(subsystem: "com.bwarren85.mxbar", category: "KeyLightModel")
    private static let lightKey = "keyLight.state"
    private static let curveKey = "keyLight.curve"
    private static let locationKey = "keyLight.location"
    /// From before there was a curve. Read once, and left for that version.
    private static let oldScheduleKey = "keyLight.schedule"
    private static let channelKey = "keyLight.channel"

    init(driver: any KeyLightSending, store: UserDefaults = .standard, now: @escaping () -> Date = { .now },
         gracePeriod: Duration = KeyLightModel.gracePeriod,
         launchGracePeriod: Duration = KeyLightModel.launchGracePeriod,
         scheduleInterval: Duration = KeyLightModel.scheduleInterval,
         keepDelay: Duration = KeyLightAutomation.keepDelay) {
        self.driver = driver
        self.store = store
        self.now = now
        self.gracePeriod = gracePeriod
        self.launchGracePeriod = launchGracePeriod
        self.scheduleInterval = scheduleInterval
        self.keepDelay = keepDelay
        light = Self.load(Self.lightKey, from: store) ?? KeyLightAutomation()
        channel = (store.object(forKey: Self.channelKey) as? Int).flatMap(KeyLightChannel.init) ?? .all
        var savedCurve: LightCurve? = Self.load(Self.curveKey, from: store)
        // Never changed from the first default, so it gets the one since.
        let isReplaced = savedCurve == .firstDefault
        if isReplaced { savedCurve = LightCurve() }
        schedule = if let savedCurve {
            SunSchedule(curve: savedCurve, location: Self.load(Self.locationKey, from: store))
        } else {
            store.data(forKey: Self.oldScheduleKey).flatMap(SunSchedule.init(migrating:)) ?? SunSchedule()
        }
        if savedCurve == nil || isReplaced {
            save(schedule.curve, Self.curveKey)
            if let location = schedule.location { save(location, Self.locationKey) }
        }
        curveHistory.swap = { [weak self] curve in
            guard let self else { return curve }
            let replaced = schedule.curve
            setCurve(curve)
            return replaced
        }
        driver.channel = channel
        driver.onDongleChange = { [weak self] present in
            if present { self?.handle(.dongleAppeared) }
        }
        // Left by a version that read a room light meter.
        store.removeObject(forKey: "keyLight.roomSensor")
        // Changes nothing that's saved.
        handle(.launched, saves: false)
        settle()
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

    /// The time, for showing the curve's level now.
    var currentDate: Date { now() }

    private var auto: KeyLightAutomation.Auto {
        let level = schedule.level(at: now())
        return KeyLightAutomation.Auto(kelvin: level.steppedKelvin, brightness: level.percent)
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

    /// The temperature slider moved. Saved when it's let go.
    func dragTemperature(_ kelvin: Int) { handle(.setTemperature(kelvin), delivery: .throttled, saves: false) }
    func commitTemperature(_ kelvin: Int) { handle(.setTemperature(kelvin)) }
    /// As `adjustBrightness`.
    func adjustTemperature(_ kelvin: Int) { handle(.setTemperature(kelvin), delivery: .throttled) }

    /// "Auto": follow the time of day again.
    func useSchedule() { handle(.useSchedule) }

    func setAutomation(_ on: Bool) { handle(.setAutomation(on)) }

    /// A point, or one of its sliders, was picked up. One before it that was
    /// interrupted and never said so is finished first, as its own step.
    func beginCurveDrag() {
        finishCurveDrag()
        isCurveDragOver = false
    }

    /// A point is being dragged, or one of its sliders. A light in Auto
    /// follows, and it's saved when the point is let go: as `edit`, which is
    /// also what it's saved as if it's never let go (`finishCurveDrag`).
    func dragCurve(_ curve: LightCurve, as edit: LightCurveEdit) {
        guard !isCurveDragOver else { return }
        curveHistory.dragging(from: schedule.curve)
        setCurve(curve, delivery: .throttled, saves: false)
        unfinishedDrag = edit
    }

    /// What was being dragged was let go. Nothing to do if it was finished
    /// for it, or if what it changed has been saved or undone since.
    func endCurveDrag(_ curve: LightCurve, as edit: LightCurveEdit) {
        guard !isCurveDragOver, unfinishedDrag != nil else { return }
        commitCurve(curve, as: edit)
    }

    /// What was being dragged went away or was hidden before it was let go:
    /// another section or tab, the inspector hidden, the window closed. The
    /// light already follows the dragged curve, so it's saved as if let go,
    /// with its one step to undo. The hand may still be moving: nothing more
    /// it says counts until another drag begins.
    func finishCurveDrag() {
        guard let edit = unfinishedDrag else { return }
        commitCurve(schedule.curve, as: edit)
        isCurveDragOver = true
    }

    /// The selected point's sliders went away, as Escape takes them. Only a
    /// drag of one of them is finished: a point being dragged on the chart is
    /// still in the hand, and is saved when it's let go.
    func finishPointSliderDrag() {
        switch unfinishedDrag {
        case .changeBrightness, .changeTemperature: finishCurveDrag()
        default: break
        }
    }

    func commitCurve(_ curve: LightCurve, as edit: LightCurveEdit) {
        curveHistory.record(edit, from: schedule.curve, to: curve)
        setCurve(curve)
    }

    /// As `adjustBrightness`.
    func adjustCurve(_ curve: LightCurve, as edit: LightCurveEdit) {
        curveHistory.record(edit, from: schedule.curve, to: curve, runTime: now())
        setCurve(curve, delivery: .throttled)
    }

    /// Back to the curve MXBar starts with. The location, the channel and the
    /// camera's switch stay.
    func resetCurve() { commitCurve(LightCurve(), as: .reset) }

    private func setCurve(_ curve: LightCurve, delivery: Delivery = .ordered, saves: Bool = true) {
        // Undoing an earlier Keep would undo this too.
        forgetKept()
        schedule.curve = curve
        if saves {
            save(curve, Self.curveKey)
            // Saved, so whatever was being dragged is as good as let go.
            unfinishedDrag = nil
        }
        handle(.autoChanged, delivery: delivery, saves: saves)
    }

    /// `nil` goes back to the fixed sunrise and sunset.
    func setLocation(_ location: SunSchedule.Location?) {
        schedule.location = location
        if let location {
            save(location, Self.locationKey)
        } else {
            store.removeObject(forKey: Self.locationKey)
        }
        handle(.autoChanged)
    }

    /// A light that's on is sent its settings again on the new channel.
    func setChannel(_ channel: KeyLightChannel) {
        guard channel != self.channel else { return }
        self.channel = channel
        store.set(channel.rawValue, forKey: Self.channelKey)
        driver.channel = channel
        handle(.dongleAppeared)
    }

    // MARK: Learning

    /// "Keep": what's set by hand becomes the usual for this time of day, or
    /// for the whole of a level night, and the light goes back to following the curve.
    func keep() {
        guard case .offer(let offer, _) = keepPrompt else { return }
        let now = now()
        let minute = SunSchedule.minute(of: now), sun = schedule.sunTimes(onDayOf: now)
        let isWholeNight = schedule.curve.keepsWholeNight(at: minute, sun: sun)
        curveBeforeKeep = schedule.curve
        schedule.curve = schedule.curve.keeping(
            brightness: offer.brightness, kelvin: offer.kelvin, at: minute, sun: sun)
        save(schedule.curve, Self.curveKey)
        if let curveBeforeKeep { curveHistory.record(.keep, from: curveBeforeKeep, to: schedule.curve) }
        keepPrompt = .kept(offer, at: now, isWholeNight: isWholeNight)
        handle(.resumeAuto)
    }

    /// Puts the curve back. The light stays as it is, set by hand again,
    /// unless the user has changed it since.
    func undoKeep() {
        guard case .kept(let offer, _, _) = keepPrompt, let curve = curveBeforeKeep else { return }
        forgetKept()
        curveHistory.record(.undoKeep, from: schedule.curve, to: curve)
        schedule.curve = curve
        save(curve, Self.curveKey)
        if light.isOn {
            if let brightness = offer.brightness, light.brightnessMode == .auto { handle(.setBrightness(brightness)) }
            if let kelvin = offer.kelvin, light.temperatureMode == .schedule { handle(.setTemperature(kelvin)) }
        }
        isKeepDeclined = true
        handle(.autoChanged)
    }

    /// The panel closed: too late to undo a Keep from it.
    func panelClosed() { forgetKept() }

    private func forgetKept() {
        curveBeforeKeep = nil
        if case .kept = keepPrompt { keepPrompt = nil }
    }

    /// Checks for something to keep once what's set by hand has stayed put.
    private func settle() {
        handSetAt = .now
        isKeepDeclined = false
        settling?.cancel()
        settling = Task { [weak self, keepDelay] in
            try? await Task.sleep(for: keepDelay)
            if !Task.isCancelled { self?.updateKeepOffer() }
        }
    }

    private func updateKeepOffer() {
        let offer = isKeepDeclined ? nil
            : light.keepOffer(auto: auto, steadyFor: handSetAt.duration(to: .now), after: keepDelay)
        if let offer {
            keepPrompt = .offer(offer, at: now())
        } else if case .offer = keepPrompt {
            keepPrompt = nil
        }
    }

    // MARK: What happens around it

    /// The Brio started or stopped streaming, to any app.
    func cameraChanged(isStreaming: Bool) { handle(isStreaming ? .cameraStarted : .cameraStopped) }

    /// MXBar is quitting or the Mac is going to sleep: a light the camera
    /// switched on goes dark before this returns.
    func suspend() { handle(.suspending, delivery: .atOnce) }

    private func handle(_ event: KeyLightAutomation.Event, delivery: Delivery = .ordered, saves: Bool = true) {
        let wasOn = light.isOn
        let response = light.handle(event, auto: auto)
        // The light says nothing back, so this is the record of why it is as
        // it is. Not the clock's ticks or a drag's every step.
        if event != .tick, delivery != .throttled {
            let sent = response.commands.map { String(describing: $0) }.joined(separator: ", ")
            Self.log.notice("\(String(describing: event), privacy: .public): on \(self.light.isOn), sent [\(sent, privacy: .public)]")
        }
        switch response.grace {
        case .start: startGrace(gracePeriod)
        case .startAtLaunch: startGrace(launchGracePeriod)
        case .cancel: grace?.cancel()
        case nil: break
        }
        // A slider that switches the light on sends two, and in order.
        send(response.commands, delivery == .throttled && !wasOn ? .ordered : delivery)
        if saves { save(light, Self.lightKey) }
        followAuto()
        switch event {
        case .setBrightness, .setTemperature: settle()
        default: break
        }
        updateKeepOffer()
    }

    private func send(_ commands: [KeyLightCommand], _ delivery: Delivery) {
        guard !commands.isEmpty else { return }
        switch delivery {
        case .ordered: driver.send(commands)
        case .throttled: commands.forEach(driver.drag)
        case .atOnce: driver.sendNow(commands)
        }
    }

    private func startGrace(_ period: Duration) {
        grace?.cancel()
        grace = Task { [weak self] in
            try? await Task.sleep(for: period)
            guard !Task.isCancelled else { return }
            self?.handle(.graceElapsed)
        }
    }

    /// Check what Auto gives each minute while the light is on: to follow it,
    /// or to see how far what's set by hand is from it.
    private func followAuto() {
        guard light.isOn else {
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

    private func save(_ value: some Encodable, _ key: String) {
        store.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private static func load<Value: Decodable>(_ key: String, from store: UserDefaults) -> Value? {
        store.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }
}
