/// A connected mouse, for its battery in the menu bar panel.
struct PanelMouse: Identifiable, Equatable {
    let id: DeviceID
    let battery: Battery

    /// Enough to tell the two mice apart.
    var shortName: String {
        switch id {
        case .master: "Master 4"
        case .anywhere: "Anywhere 3S"
        case .brio: id.displayName
        }
    }

    /// The mice that are online and report a battery, whether or not the rest
    /// of the app shows them (`DeviceID.shown`): any of them can run out.
    static func connected(_ mouse: (DeviceID) -> Mouse?) -> [PanelMouse] {
        DeviceID.allCases.compactMap { id in
            guard let mouse = mouse(id), mouse.online, let battery = mouse.battery else { return nil }
            return PanelMouse(id: id, battery: battery)
        }
    }
}

extension [PanelMouse] {
    /// One battery can only be the mouse's; two need names.
    var needNames: Bool { count > 1 }
}

extension Battery {
    /// The charge from 0 to 1, from the percentage or the coarse level.
    var fraction: Double {
        if let percent { return Double(percent) / 100 }
        return switch level {
        case .critical: 0.05
        case .low: 0.2
        case .good: 0.6
        case .full: 1
        case .unknown: 0.5
        }
    }

    /// Where the meter turns red. A charging mouse isn't about to die.
    var isNearlyEmpty: Bool { fraction < 0.15 && power != .charging }
}
