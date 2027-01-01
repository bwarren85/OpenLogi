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
/// reach the light, and one line on how long the levels last.
struct KeyLightLevels: View {
    let light: KeyLightModel
    /// On a glass panel, where secondary text is too faint to read.
    var isOnGlass = false

    var body: some View {
        let quiet = isOnGlass ? HierarchicalShapeStyle.primary : .secondary
        VStack(alignment: .leading, spacing: 12) {
            KeyLightSliders(light: light, quiet: quiet)
            // Below the sliders, so neither moves the one being dragged. A
            // refused change keeps its own line: the note never stands in
            // for it.
            if let failure = light.failure {
                KeyLightProblem(message: failure.message, quiet: quiet)
            }
            if let note = light.note {
                KeyLightNoteLine(note: note, quiet: quiet, keep: light.keep, undo: light.undoKeep)
            }
        }
    }
}

/// Brightness and temperature. Both stay usable while the light is off, when
/// their tracks go grey: the levels are what switching it on would send.
private struct KeyLightSliders: View {
    let light: KeyLightModel
    let quiet: HierarchicalShapeStyle

    /// Both values get the room the wider one needs, so "Auto" sits in one
    /// column and neither moves as the figures change.
    private static let widestValue = "7000 K"
    /// The light never says what it's showing. True while it's off too, when
    /// the levels are what switching it on would send.
    private static let valueHelp = "What Emmex sends. The light doesn't report its own levels."

    var body: some View {
        let autoTemperature = light.temperatureMode == .schedule
        let autoBrightness = light.brightnessMode == .auto
        VStack(spacing: 12) {
            CapsuleSliderRow(
                slider: .brightness(light.brightness, isLit: light.isOn, spokenPrefix: autoBrightness ? "Auto, " : "",
                                    drag: light.dragBrightness, adjust: light.adjustBrightness,
                                    commit: light.commitBrightness)) {
                AutoSlot(isAuto: autoBrightness, subject: "brightness", quiet: quiet, action: light.useAutoBrightness)
                SliderValue(text: "\(light.brightness)%", widest: Self.widestValue)
                    .help(Self.valueHelp)
            }
            CapsuleSliderRow(
                slider: .temperature(light.kelvin, isLit: light.isOn, spokenPrefix: autoTemperature ? "Auto, " : "",
                                     drag: light.dragTemperature, adjust: light.adjustTemperature,
                                     commit: light.commitTemperature)) {
                AutoSlot(isAuto: autoTemperature, subject: "temperature", quiet: quiet, action: light.useSchedule)
                SliderValue(text: "\(light.kelvin) K", widest: Self.widestValue)
                    .help(Self.valueHelp)
            }
        }
    }
}

/// Beside a level's value: the word "Auto" while the time of day sets it, or
/// the button that hands it back. Both are always there and only one shows,
/// so the row keeps its size and nothing moves when the level is first set by
/// hand.
private struct AutoSlot: View {
    let isAuto: Bool
    /// "brightness" or "temperature": each button returns only its own level.
    let subject: String
    let quiet: HierarchicalShapeStyle
    private let hint = "Follows the time of day again"
    let action: @MainActor () -> Void

    var body: some View {
        ZStack(alignment: .trailing) {
            Text("Auto")
                .foregroundStyle(quiet)
                .opacity(isAuto ? 1 : 0)
                // The slider says "Auto" with its value.
                .accessibilityHidden(true)
            Button("Use Auto", action: action)
                .controlSize(.small)
                // Keeps the row the height of its text.
                .padding(.vertical, -4)
                // Shown over the word "Auto" too, where nothing is handed back.
                .help(isAuto ? "Follows the time of day" : hint)
                .accessibilityLabel("Use Auto \(subject)")
                .accessibilityHint(hint)
                .opacity(isAuto ? 0 : 1)
                // Out of reach of the pointer, the keyboard and VoiceOver
                // while there's nothing to hand back.
                .disabled(isAuto)
                .accessibilityHidden(isAuto)
        }
    }
}

/// Under the sliders: how long the levels last, or the offer to keep them.
/// As tall either way, so one replacing the other moves nothing.
private struct KeyLightNoteLine: View {
    let note: KeyLightNote
    let quiet: HierarchicalShapeStyle
    let keep: @MainActor () -> Void
    let undo: @MainActor () -> Void

    /// A small button's height, which the Keep line has and a hint doesn't.
    private static let height: CGFloat = 20

    var body: some View {
        HStack(spacing: 7) {
            if case .keep(let prompt) = note {
                KeepLine(prompt: prompt, quiet: quiet, keep: keep, undo: undo)
            } else if let hint = note.hint {
                Text(hint)
                    .foregroundStyle(quiet)
                Spacer(minLength: 0)
            }
        }
        .font(.callout)
        .frame(minHeight: Self.height)
    }
}

/// Offers to make what's set by hand the usual for this time of day, then says
/// it did and how to take it back.
private struct KeepLine: View {
    let prompt: KeyLightModel.KeepPrompt
    let quiet: HierarchicalShapeStyle
    let keep: @MainActor () -> Void
    let undo: @MainActor () -> Void

    var body: some View {
        switch prompt {
        case .offer(let offer, let date):
            line("clock.arrow.circlepath", offer.question(at: date.roughTime()))
            Button("Keep", action: keep)
                .controlSize(.small)
                .accessibilityHint("Makes this the usual light for this time of day")
        case .kept(let offer, let date, let isWholeNight):
            line("checkmark.circle.fill", offer.answer(at: date.roughTime(), isWholeNight: isWholeNight))
            Button("Undo", action: undo)
                .controlSize(.small)
                .accessibilityHint("Puts the usual light for this time of day back")
        }
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .accessibilityHidden(true)
            Text(text)
                .monospacedDigit()
            Spacer(minLength: 8)
        }
        .foregroundStyle(quiet)
    }
}

/// Why the last change didn't reach the dongle.
private struct KeyLightProblem: View {
    let message: String
    let quiet: HierarchicalShapeStyle

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
                .accessibilityLabel("Problem")
            Text(message)
                .foregroundStyle(quiet)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }
}
