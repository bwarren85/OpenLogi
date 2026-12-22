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

    enum Event: Equatable, Sendable {
        /// MXBar opened, with the state it last saved.
        case launched
        case cameraStarted
        case cameraStopped
        /// The grace period ran out.
        case graceElapsed
        /// A minute passed, or the schedule's settings changed.
        case tick
        case setOn(Bool)
        case setBrightness(Int)
        case setTemperature(Int)
        /// Back to the schedule from a manual temperature.
        case useSchedule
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

    /// The level used while the light is on, in percent.
    private(set) var brightness = 50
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

    /// `scheduled` is the Kelvin the schedule gives right now.
    @discardableResult
    mutating func handle(_ event: Event, scheduled: Int) -> Response {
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
            return Response(commands: lightForCamera(scheduled))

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

        case .tick:
            guard isOn, temperatureMode == .schedule,
                  KeyLightCommand.steppedKelvin(scheduled) != lastSentKelvin
            else { return Response() }
            return Response(commands: [temperature(scheduled)])

        case .setOn(true):
            return Response(commands: light(scheduled))

        case .setOn(false):
            return Response(commands: goDark(), grace: endGrace())

        case .setBrightness(let percent):
            brightness = percent.clamped(to: Self.brightnessRange)
            return Response(commands: isOn ? [.brightness(brightness)] : light(scheduled))

        case .setTemperature(let kelvin):
            temperatureMode = .manual(KeyLightCommand.steppedKelvin(kelvin))
            return Response(commands: isOn ? [temperature(scheduled)] : [])

        case .useSchedule:
            temperatureMode = .schedule
            return Response(commands: isOn ? [temperature(scheduled)] : [])

        case .setAutomation(let on):
            guard on != automationOn else { return Response() }
            automationOn = on
            guard on else { return Response(grace: endGrace()) }
            return Response(commands: isStreaming ? lightForCamera(scheduled) : [])

        case .dongleAppeared:
            return Response(commands: isOn ? light(scheduled) : [])

        case .suspending:
            guard automationOn, isOn, isLitByCamera else { return Response() }
            // So a call that's still going after sleep lights it again.
            isStreaming = false
            return Response(commands: goDark(), grace: endGrace())
        }
    }

    /// Temperature first, so the light doesn't come on in the old colour.
    private mutating func light(_ scheduled: Int) -> [KeyLightCommand] {
        isOn = true
        return [temperature(scheduled), .brightness(brightness)]
    }

    private mutating func lightForCamera(_ scheduled: Int) -> [KeyLightCommand] {
        if !isOn { isLitByCamera = true }
        return light(scheduled)
    }

    private mutating func goDark() -> [KeyLightCommand] {
        isOn = false
        isLitByCamera = false
        temperatureMode = .schedule
        return [.brightness(0)]
    }

    private mutating func temperature(_ scheduled: Int) -> KeyLightCommand {
        let kelvin = switch temperatureMode {
        case .schedule: KeyLightCommand.steppedKelvin(scheduled)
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

extension KeyLightAutomation: Codable {
    private enum CodingKeys: CodingKey {
        case brightness, isOn, temperatureMode, automationOn, isLitByCamera
    }
}
