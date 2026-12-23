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
                KeyLightLevels(light: light)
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

/// The light's levels now, to set by hand: the sliders, why a change didn't
/// reach the light, and the offer to keep one for this time of day.
struct KeyLightLevels: View {
    let light: KeyLightModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            KeyLightSliders(light: light)
            // Below the sliders, so it doesn't move the one being dragged.
            if let failure = light.failure {
                KeyLightProblem(message: failure.message)
            }
            if let prompt = light.keepPrompt {
                KeepLine(prompt: prompt, keep: light.keep, undo: light.undoKeep)
            }
        }
    }
}

/// Brightness and temperature. Both stay usable while the light is off, when
/// their tracks go grey: the levels are what switching it on would send.
private struct KeyLightSliders: View {
    let light: KeyLightModel

    var body: some View {
        let autoTemperature = light.temperatureMode == .schedule
        let autoBrightness = light.brightnessMode == .auto
        VStack(spacing: 12) {
            CapsuleSliderRow(
                value: "\(autoBrightness ? "Auto · " : "")\(light.brightness)%",
                slider: .brightness(light.brightness, isLit: light.isOn, spokenPrefix: autoBrightness ? "Auto, " : "",
                                    drag: light.dragBrightness, adjust: light.adjustBrightness,
                                    commit: light.commitBrightness)) {
                if !autoBrightness {
                    AutoButton(subject: "brightness", action: light.useAutoBrightness)
                }
            }
            CapsuleSliderRow(
                value: "\(autoTemperature ? "Auto · " : "")\(light.kelvin) K",
                slider: .temperature(light.kelvin, isLit: light.isOn, spokenPrefix: autoTemperature ? "Auto, " : "",
                                     drag: light.dragTemperature, adjust: light.adjustTemperature,
                                     commit: light.commitTemperature)) {
                if !autoTemperature {
                    AutoButton(subject: "temperature", action: light.useSchedule)
                }
            }
        }
    }
}

/// Offers to make what's set by hand the usual for this time of day, then says
/// it did and how to take it back.
private struct KeepLine: View {
    let prompt: KeyLightModel.KeepPrompt
    let keep: @MainActor () -> Void
    let undo: @MainActor () -> Void

    var body: some View {
        HStack(spacing: 7) {
            switch prompt {
            case .offer(let offer, let date):
                line("clock.arrow.circlepath", offer.question(at: date.roughTime()))
                Button("Keep", action: keep)
                    .accessibilityHint("Makes this the usual light for this time of day")
            case .kept(let offer, let date, let isWholeNight):
                line("checkmark.circle.fill", offer.answer(at: date.roughTime(), isWholeNight: isWholeNight))
                Button("Undo", action: undo)
                    .accessibilityHint("Puts the usual light for this time of day back")
            }
        }
        .font(.callout)
        .controlSize(.small)
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .accessibilityHidden(true)
            Text(text)
                .monospacedDigit()
            Spacer(minLength: 8)
        }
        .foregroundStyle(.secondary)
    }
}

/// Hands a slider moved by hand back to Auto.
private struct AutoButton: View {
    let subject: String
    private let hint = "Follows the time of day again"
    let action: @MainActor () -> Void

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
