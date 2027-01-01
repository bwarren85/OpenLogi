import Foundation

/// What a mouse's closed groups of settings say about themselves, and whether
/// there's a group to show at all. Nothing is said that isn't known.
extension PointerPanel {
    /// The wheel's scroll speed, as the slider under it reads: "1.0×".
    func scrollingSummary(multiplier: (Float) -> Float = { speedMultiplier(position: $0) }) -> String {
        multiplier(scroll.speed).multipleLabel
    }

    /// What the group for the wheel and the thumb panel is called, by which
    /// of them this mouse has. Only the MX Master 4 has the panel.
    var wheelTitle: String? {
        switch (smartshift != nil, force != nil) {
        case (true, true): "Wheel & Panel"
        case (true, false): "Wheel"
        case (false, true): "Panel"
        case (false, false): nil
        }
    }

    /// How the wheel turns, on a mouse that says.
    var wheelSummary: String? {
        smartshift.map { WheelMode($0).title }
    }

    /// A report rate is only a setting when there's more than one to choose.
    var reportRateChoice: ReportRateSetting? {
        reportRate.flatMap { $0.supported.count > 1 ? $0 : nil }
    }

    /// Whether there's anything set once, if ever, to show.
    var hasAdvanced: Bool {
        scroll.highResolution != nil || reportRateChoice != nil
    }
}

extension Float {
    /// A scroll speed as a multiple of normal, as the sliders and the closed
    /// group both write it: "1.0×".
    var multipleLabel: String { String(format: "%.1f×", self) }
}
