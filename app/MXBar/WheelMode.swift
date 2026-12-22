/// The scroll wheel's three ways of turning, over the mouse's two flags:
/// ratchet, and SmartShift, which only means something with the ratchet on.
extension WheelMode {
    /// In the order they're offered.
    static let choices: [WheelMode] = [.ratchet, .smartShift, .freeSpin]

    init(_ setting: SmartShiftSetting) {
        self = !setting.ratchet ? .freeSpin : setting.smart ? .smartShift : .ratchet
    }

    /// `setting` with this mode, and the rest as it was.
    func applied(to setting: SmartShiftSetting) -> SmartShiftSetting {
        var setting = setting
        setting.ratchet = self != .freeSpin
        // Without the ratchet it has no effect, so it's left alone.
        if self != .freeSpin { setting.smart = self == .smartShift }
        return setting
    }

    var title: String {
        switch self {
        case .ratchet: "Clicks"
        case .smartShift: "Smart"
        case .freeSpin: "Spins"
        }
    }

    var detail: String {
        switch self {
        case .ratchet: "Clicks as you turn it, and never spins freely."
        case .smartShift: "Clicks as you turn it, spins freely when you flick it."
        case .freeSpin: "Always spins freely, without clicks."
        }
    }
}
