import SwiftUI

/// The panel's light controls. The light never reports anything, so every
/// value is what MXBar last sent, or would send. Without the dongle it's one
/// line saying so.
struct KeyLightSection: View {
    let light: KeyLightModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if light.isDonglePresent {
                SwitchRow(title: "Key Light", isOn: Binding { light.isOn } set: { light.setOn($0) })
                    .font(.headline)
                KeyLightSliders(light: light)
                // Below the sliders, so it doesn't move the one being dragged.
                if let failure = light.failure {
                    KeyLightProblem(message: failure.message)
                }
                Divider()
                SwitchRow(title: "Turn on with the camera",
                          isOn: Binding { light.isAutomationOn } set: { light.setAutomation($0) })
            } else {
                HStack {
                    Text("Key Light")
                        .font(.headline)
                    Spacer(minLength: 12)
                    Text("Dongle not plugged in")
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// Brightness and temperature. Both stay usable while the light is off, when
/// their tracks go grey: the levels are what switching it on would send.
private struct KeyLightSliders: View {
    let light: KeyLightModel

    var body: some View {
        let followsTheDay = light.temperatureMode == .schedule
        let followsTheRoom = light.brightnessMode == .auto
        VStack(spacing: 10) {
            SliderRow(
                title: "Brightness",
                value: Double(light.brightness),
                range: KeyLightAutomation.brightnessRange.asDoubles,
                isWorking: false,
                format: { followsTheRoom ? "Auto · \(Int($0))%" : "\(Int($0))%" },
                note: followsTheRoom ? light.brightnessSource.note : nil,
                drag: { light.dragBrightness(Int($0)) },
                adjust: { light.adjustBrightness(Int($0)) },
                commit: { light.commitBrightness(Int($0)) },
                beforeValue: {
                    if !followsTheRoom, light.adjustsBrightness {
                        AutoButton(subject: "brightness", hint: "Adjusts the brightness by itself again",
                                   action: light.useAutoBrightness)
                    }
                })
            SliderRow(
                title: "Temperature",
                value: Double(light.kelvin),
                range: KeyLightCommand.temperatureRange.asDoubles,
                step: Double(KeyLightCommand.temperatureStep),
                isWorking: false,
                format: { followsTheDay ? "Auto · \(Int($0)) K" : "\(Int($0)) K" },
                drag: { light.dragTemperature(Int($0)) },
                adjust: { light.adjustTemperature(Int($0)) },
                commit: { light.commitTemperature(Int($0)) },
                beforeValue: {
                    if !followsTheDay {
                        AutoButton(subject: "temperature", hint: "Follows the time of day again",
                                   action: light.useSchedule)
                    }
                })
        }
        .tint(light.isOn ? nil : Color.gray)
    }
}

/// Hands a slider moved by hand back to Auto.
private struct AutoButton: View {
    let subject: String
    let hint: String
    let action: () -> Void

    var body: some View {
        Button("Auto", action: action)
            .controlSize(.small)
            // Keeps the row the height of its text, so nothing moves when the
            // button comes and goes.
            .padding(.vertical, -4)
            .help(hint)
            .accessibilityLabel("Auto \(subject)")
            .accessibilityHint(hint)
    }
}

/// Why the last change didn't reach the dongle.
private struct KeyLightProblem: View {
    let message: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
                .accessibilityLabel("Problem")
            Text(message)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }
}

private extension KeyLightAutomation.Auto.Source {
    /// Follows "Auto · 42%" in VoiceOver, so it's not a sentence.
    var note: String {
        switch self {
        case .roomSensor: "Set by the room sensor"
        case .timeOfDay: "Set by the time of day"
        }
    }
}

extension ClosedRange<Int> {
    /// For a slider, which works in `Double`.
    var asDoubles: ClosedRange<Double> { Double(lowerBound)...Double(upperBound) }
}
