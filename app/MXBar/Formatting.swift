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

extension CameraPanel {
    /// The selected profile's name, or "Custom settings" when none is.
    var activeProfileName: String {
        guard let activeProfile,
              let profile = profiles.first(where: { $0.id == activeProfile }) else { return "Custom settings" }
        return profile.displayName
    }
}

extension AgentModel {
    /// The Brio's selected profile for status lines, or "Connected" before its
    /// panel has been read.
    var brioProfileName: String {
        camera?.panel?.activeProfileName ?? "Connected"
    }

    /// What the Brio is streaming to, or `nil` while it's idle. CoreMediaIO
    /// counts MXBar's own preview too.
    var brioLiveLabel: String? {
        guard cameraLive.isStreaming else { return nil }
        return preview.status == .running ? "Live" : "In use by another app"
    }

    /// The Brio's one-line status for the sidebar and menu bar panel.
    var brioStatus: String {
        [brioLiveLabel, brioProfileName].compactMap(\.self).joined(separator: " · ")
    }
}
