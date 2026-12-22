import Foundation

extension ConnectionState {
    var summary: String {
        switch self {
        case .connecting: "Connecting to MXBar Agent…"
        case .connected: "Connected to MXBar Agent"
        case .agentNotRunning: "MXBar Agent isn't running."
        case .agentOutdated: "MXBar Agent is older than MXBar."
        case .appOutdated: "MXBar is older than MXBar Agent."
        case .failed(let message): message
        }
    }

    /// What to do about it, for the window's banner. `nil` while things are
    /// fine, and for an agent that isn't registered: MXBar can't start that
    /// one, and the Login Items notices say why.
    func recovery(agentIsRegistered: Bool) -> String? {
        switch self {
        case .connecting, .connected: nil
        case .agentNotRunning: agentIsRegistered
            ? "MXBar starts it again within a few seconds. If this stays, open Settings to check Login Items."
            : nil
        case .agentOutdated, .appOutdated: "Run scripts/install.sh to update both."
        case .failed: "MXBar keeps retrying."
        }
    }

    var isConnected: Bool { self == .connected }
}

extension Transport {
    var label: String {
        switch self {
        case .bolt: "Logi Bolt"
        case .bluetooth: "Bluetooth"
        }
    }
}

extension Battery {
    /// The percentage, or the coarse level when the mouse doesn't report one.
    var charge: String {
        percent.map { "\($0)%" } ?? level.label
    }

    var label: String {
        switch power {
        case .charging: return "\(charge), charging"
        case .full: return "\(charge), full"
        case .discharging, .unknown: return charge
        }
    }
}

extension ChargeLevel {
    var label: String {
        switch self {
        case .critical: "Critical"
        case .low: "Low"
        case .good: "Good"
        case .full: "Full"
        case .unknown: "Unknown"
        }
    }
}

extension Profile {
    var displayName: String {
        guard builtin else { return id }
        switch id {
        case "default": return "Default"
        case "streaming": return "Streaming"
        case "video_call": return "Video call"
        default: return id
        }
    }
}

extension CameraPanel {
    /// The selected profile's name, or "Custom settings" when none is.
    var activeProfileName: String {
        guard let activeProfile,
              let profile = profiles.first(where: { $0.id == activeProfile }) else { return "Custom settings" }
        return profile.displayName
    }
}

extension Date {
    /// The time to the nearest half hour, in words: "2 pm" or "2:30 pm".
    func roughTime(calendar: Calendar = .current, locale: Locale = .current) -> String {
        let minute = calendar.component(.minute, from: self)
        let rounded = Int((Double(minute) / 30).rounded()) * 30
        let date = calendar.date(byAdding: .minute, value: rounded - minute, to: self) ?? self
        // A bare hour only reads as a time with am or pm after it.
        let usesHalfDays = [.oneToTwelve, .zeroToEleven].contains(locale.hourCycle)
        var style = rounded % 60 == 0 && usesHalfDays ? FormatStyle.dateTime.hour() : .dateTime.hour().minute()
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return date.formatted(style.locale(locale))
    }
}
