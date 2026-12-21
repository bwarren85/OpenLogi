import Foundation

extension ConnectionState {
    var summary: String {
        switch self {
        case .connecting: "Connecting to the OpenLogi agent…"
        case .connected: "Connected to the OpenLogi agent"
        case .agentNotRunning: "The OpenLogi agent isn't running."
        case .agentOutdated: "The OpenLogi agent is older than MXBar."
        case .appOutdated: "MXBar is older than the OpenLogi agent."
        case .failed(let message): message
        }
    }

    /// What to do about it, for the window's banner. `nil` while things are fine.
    var recovery: String? {
        switch self {
        case .connecting, .connected: nil
        case .agentNotRunning: "Open OpenLogi to start it. MXBar connects on its own."
        case .agentOutdated: "Update OpenLogi so both speak the same protocol."
        case .appOutdated: "Rebuild MXBar against the current upstream."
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
    var label: String {
        let charge = percent.map { "\($0)%" } ?? level.label
        switch power {
        case .charging: return "\(charge), charging"
        case .full: return "\(charge), full"
        case .discharging, .unknown: return charge
        }
    }

    /// An SF Symbol for the charge, for the menu and sidebar.
    var systemImage: String {
        if power == .charging { return "battery.100percent.bolt" }
        let value = percent.map(Int.init) ?? level.approximatePercent
        switch value {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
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

    fileprivate var approximatePercent: Int {
        switch self {
        case .critical: 5
        case .low: 20
        case .good: 60
        case .full: 100
        case .unknown: 50
        }
    }
}

extension Mouse {
    /// One line: battery when online, otherwise why it can't be read.
    var statusLine: String {
        guard online else { return "Not connected" }
        return battery?.label ?? "Battery not reported"
    }
}
