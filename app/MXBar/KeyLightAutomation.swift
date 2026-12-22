/// The key light's rules: what to send when the camera, the user, the clock
/// or the dongle does something. It has no timers, clock or I/O of its own;
/// `KeyLightModel` supplies those. Encoding it keeps only what should survive
/// a relaunch.
struct KeyLightAutomation: Equatable, Sendable {
    enum TemperatureMode: Equatable, Codable, Sendable {
        case schedule
        /// Kelvin, until the light next goes dark.
        case manual(Int)
    }

    enum BrightnessMode: Equatable, Codable, Sendable {
        case auto
        /// Set by hand, until the light next goes dark. With Auto switched
        /// off in Settings, always.
        case manual
    }

    /// What Auto would use right now.
    struct Auto: Equatable, Sendable {
        var kelvin: Int
        /// Percent.
        var brightness: Int
    }

    enum Event: Equatable, Sendable {
        /// MXBar opened, with the state it last saved.
        case launched
        case cameraStarted
        case cameraStopped
        /// The grace period ran out.
        case graceElapsed
        /// A minute passed.
        case tick
        /// The settings Auto works from changed.
        case autoChanged
        case setOn(Bool)
        case setBrightness(Int)
        case setTemperature(Int)
        /// Back to the schedule from a manual temperature.
        case useSchedule
        /// Back to Auto from a brightness set by hand.
        case useAutoBrightness
        /// Both back to Auto, after what was set by hand became the usual.
        case resumeAuto
        /// Whether brightness has an Auto at all.
        case setAdjustsBrightness(Bool)
        case setAutomation(Bool)
        case dongleAppeared
        /// MXBar is quitting or the Mac is going to sleep.
        case suspending
    }

    struct Response: Equatable, Sendable {
        enum Grace: Equatable, Sendable {
            case start
            /// The longer one, while the camera is still being found.
            case startAtLaunch
            case cancel
        }
        /// To send in this order.
        var commands: [KeyLightCommand] = []
        /// What to do with the grace timer, if anything.
        var grace: Grace?
    }

    /// Off is the switch's job, so the slider stops at 1.
    static let brightnessRange = 1...100

    /// The level last used while the light was on, in percent. Without Auto,
    /// the light comes on at it again.
    private(set) var brightness = 50
    private(set) var brightnessMode = BrightnessMode.auto
    /// Whether brightness has an Auto at all.
    private(set) var adjustsBrightness = true
    /// Whether MXBar last sent a brightness above 0.
    private(set) var isOn = false
    private(set) var temperatureMode = TemperatureMode.schedule
    /// Whether the camera switches the light on and off.
    private(set) var automationOn = true
    /// A camera start switched the light on, not the user.
    private(set) var isLitByCamera = false
    private(set) var isStreaming = false
    private(set) var lastSentKelvin: Int?
    /// The camera stopped, or hasn't been seen since launch, and the light
    /// goes dark unless it starts.
    private(set) var isGracePending = false

    @discardableResult
    mutating func handle(_ event: Event, auto: Auto) -> Response {
        switch event {
        case .launched:
            // The call may have ended while MXBar wasn't there to see it.
            guard automationOn, isOn, isLitByCamera else { return Response() }
            isGracePending = true
            return Response(grace: .startAtLaunch)

        case .cameraStarted:
            guard !isStreaming else { return Response() }
            isStreaming = true
            guard automationOn else { return Response() }
            // A handover between apps: the light is still on, so no blink.
            if isGracePending { return Response(grace: endGrace()) }
            return Response(commands: lightForCamera(auto))

        case .cameraStopped:
            guard isStreaming else { return Response() }
            isStreaming = false
            guard automationOn, isOn else { return Response() }
            isGracePending = true
            return Response(grace: .start)

        case .graceElapsed:
            guard isGracePending else { return Response() }
            isGracePending = false
            return Response(commands: goDark())

        case .tick, .autoChanged:
            return Response(commands: followTemperature(auto) + followBrightness(auto))

        case .setOn(true):
            return Response(commands: light(auto))

        case .setOn(false):
            return Response(commands: goDark(), grace: endGrace())

        case .setBrightness(let percent):
            brightnessMode = .manual
            brightness = percent.clamped(to: Self.brightnessRange)
            return Response(commands: isOn ? [.brightness(brightness)] : light(auto))

        case .setTemperature(let kelvin):
            temperatureMode = .manual(KeyLightCommand.steppedKelvin(kelvin))
            return Response(commands: isOn ? [temperature(auto)] : [])

        case .useSchedule:
            temperatureMode = .schedule
            return Response(commands: isOn ? [temperature(auto)] : [])

        case .useAutoBrightness:
            guard adjustsBrightness else { return Response() }
            brightnessMode = .auto
            return Response(commands: followBrightness(auto))

        case .resumeAuto:
            temperatureMode = .schedule
            brightnessMode = .auto
            return Response(commands: followTemperature(auto) + followBrightness(auto))

        case .setAdjustsBrightness(let on):
            guard on != adjustsBrightness else { return Response() }
            adjustsBrightness = on
            // Switched off, it keeps the level it has.
            brightnessMode = on ? .auto : .manual
            return Response(commands: followBrightness(auto))

        case .setAutomation(let on):
            guard on != automationOn else { return Response() }
            automationOn = on
            guard on else { return Response(grace: endGrace()) }
            return Response(commands: isStreaming ? lightForCamera(auto) : [])

        case .dongleAppeared:
            return Response(commands: isOn ? light(auto) : [])

        case .suspending:
            guard automationOn, isOn, isLitByCamera else { return Response() }
            // So a call that's still going after sleep lights it again.
            isStreaming = false
            return Response(commands: goDark(), grace: endGrace())
        }
    }

    /// Temperature first, so the light doesn't come on in the old colour.
    /// A light that's already on is sent the brightness it has.
    private mutating func light(_ auto: Auto) -> [KeyLightCommand] {
        if !isOn {
            isOn = true
            _ = followBrightness(auto)
        }
        return [temperature(auto), .brightness(brightness)]
    }

    private mutating func lightForCamera(_ auto: Auto) -> [KeyLightCommand] {
        if !isOn { isLitByCamera = true }
        return light(auto)
    }

    /// The scheduled temperature, if the light follows it and hasn't got it.
    private mutating func followTemperature(_ auto: Auto) -> [KeyLightCommand] {
        guard isOn, temperatureMode == .schedule,
              KeyLightCommand.steppedKelvin(auto.kelvin) != lastSentKelvin
        else { return [] }
        return [temperature(auto)]
    }

    /// Auto's brightness, if the light follows it and hasn't got it.
    private mutating func followBrightness(_ auto: Auto) -> [KeyLightCommand] {
        let percent = auto.brightness.clamped(to: Self.brightnessRange)
        guard isOn, brightnessMode == .auto, percent != brightness else { return [] }
        brightness = percent
        return [.brightness(percent)]
    }

    private mutating func goDark() -> [KeyLightCommand] {
        isOn = false
        isLitByCamera = false
        temperatureMode = .schedule
        brightnessMode = adjustsBrightness ? .auto : .manual
        return [.brightness(0)]
    }

    private mutating func temperature(_ auto: Auto) -> KeyLightCommand {
        let kelvin = switch temperatureMode {
        case .schedule: KeyLightCommand.steppedKelvin(auto.kelvin)
        case .manual(let kelvin): kelvin
        }
        lastSentKelvin = kelvin
        return .temperature(kelvin)
    }

    private mutating func endGrace() -> Response.Grace? {
        defer { isGracePending = false }
        return isGracePending ? .cancel : nil
    }
}

// MARK: Learning

/// Values set by hand that MXBar offers to make the usual ones for this time
/// of day.
struct KeepOffer: Equatable, Sendable {
    enum Difference: String, Sendable {
        case brighter, dimmer, warmer, cooler
    }

    /// Percent; `nil` while Auto sets it.
    let brightness: Int?
    let kelvin: Int?
    /// How they differ from the usual. Never empty.
    let differences: [Difference]

    /// `time` is the time of day in words, such as "2 pm".
    func question(at time: String) -> String {
        let words = differences.map(\.rawValue).joined(separator: " and ")
        let start = words.prefix(1).uppercased() + words.dropFirst() + " than usual"
        // With both there's no room for the time on the panel's one line.
        return differences.count > 1 ? start : "\(start) for \(time)"
    }

    func answer(at time: String) -> String {
        let values = [brightness.map { "\($0)%" }, kelvin.map { "\($0) K" }].compactMap(\.self)
        return "Your \(time) is now \(values.joined(separator: " · "))"
    }
}

extension KeyLightAutomation {
    /// How long a value set by hand has to stay put before MXBar offers to
    /// keep it.
    static let keepDelay: Duration = .seconds(10)
    /// The smallest differences worth keeping.
    static let keepBrightnessDifference = 5
    static let keepKelvinDifference = 200

    /// Whether to offer to keep what's set by hand, given what the curve says
    /// and how long since the last change by hand. Everything set by hand is
    /// kept together, so what's kept is what's on the light.
    func keepOffer(auto: Auto, steadyFor steady: Duration, after delay: Duration = keepDelay) -> KeepOffer? {
        guard isOn, steady >= delay else { return nil }
        let brightness = brightnessMode == .manual ? brightness : nil
        let kelvin: Int? = if case .manual(let kelvin) = temperatureMode { kelvin } else { nil }
        var differences: [KeepOffer.Difference] = []
        if let brightness, abs(brightness - auto.brightness) >= Self.keepBrightnessDifference {
            differences.append(brightness > auto.brightness ? .brighter : .dimmer)
        }
        if let kelvin, abs(kelvin - auto.kelvin) >= Self.keepKelvinDifference {
            differences.append(kelvin > auto.kelvin ? .cooler : .warmer)
        }
        return differences.isEmpty ? nil : KeepOffer(brightness: brightness, kelvin: kelvin, differences: differences)
    }
}

extension KeyLightAutomation: Codable {
    private enum CodingKeys: CodingKey {
        case brightness, brightnessMode, adjustsBrightness, isOn, temperatureMode, automationOn, isLitByCamera
    }

    /// One saved before brightness had an Auto takes the defaults for it.
    init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        brightness = try saved.decode(Int.self, forKey: .brightness)
        brightnessMode = try saved.decodeIfPresent(BrightnessMode.self, forKey: .brightnessMode) ?? brightnessMode
        adjustsBrightness = try saved.decodeIfPresent(Bool.self, forKey: .adjustsBrightness) ?? adjustsBrightness
        isOn = try saved.decode(Bool.self, forKey: .isOn)
        temperatureMode = try saved.decode(TemperatureMode.self, forKey: .temperatureMode)
        automationOn = try saved.decode(Bool.self, forKey: .automationOn)
        isLitByCamera = try saved.decode(Bool.self, forKey: .isLitByCamera)
    }
}
