/// The one line under the key light's sliders: how long the levels they show
/// will last. A change the dongle refused has a line of its own, and never
/// takes this one's place.
enum KeyLightNote: Equatable {
    /// The model's offer to keep what's set by hand, or its receipt. It says
    /// more than the two below, so it comes first.
    case keep(KeyLightModel.KeepPrompt)
    /// The light is off: the levels are what switching it on would send.
    case nextTime
    /// A level set by hand holds until the light next goes dark.
    case manual

    /// `nil` when there's nothing to say: the light is on, and following the
    /// curve through the day.
    init?(isOn: Bool, isBrightnessManual: Bool, isTemperatureManual: Bool,
          keepPrompt: KeyLightModel.KeepPrompt?) {
        if let keepPrompt {
            self = .keep(keepPrompt)
        } else if !isOn {
            self = .nextTime
        } else if isBrightnessManual || isTemperatureManual {
            self = .manual
        } else {
            return nil
        }
    }

    /// The words for it. A Keep line has its own, from its offer.
    var hint: String? {
        switch self {
        case .keep: nil
        case .nextTime: "Levels for next time"
        case .manual: "Manual until the light turns off"
        }
    }
}

extension KeyLightModel {
    /// What the line under the sliders says now.
    var note: KeyLightNote? {
        KeyLightNote(isOn: isOn, isBrightnessManual: brightnessMode == .manual,
                     isTemperatureManual: temperatureMode != .schedule, keepPrompt: keepPrompt)
    }
}
