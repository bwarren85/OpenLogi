import SwiftUI

/// The key light's set-once options. They're saved settings, so they work
/// without the dongle.
struct KeyLightSettings: View {
    @Environment(KeyLightModel.self) private var light

    var body: some View {
        Section {
            Toggle("Adjust brightness automatically",
                   isOn: Binding { light.adjustsBrightness } set: { light.setAdjustsBrightness($0) })
            Group {
                BrightnessRow(title: "Day brightness", percent: light.schedule.dayBrightness,
                              set: light.setDayBrightness)
                BrightnessRow(title: "Night brightness", percent: light.schedule.nightBrightness,
                              set: light.setNightBrightness)
            }
            .disabled(!light.adjustsBrightness)
            TemperatureRow(title: "Day temperature", kelvin: light.schedule.day, set: light.setDayKelvin)
            TemperatureRow(title: "Evening temperature", kelvin: light.schedule.evening,
                           set: light.setEveningKelvin)
            LocationRows(light: light)
            Picker("Channel", selection: Binding { light.channel } set: { light.setChannel($0) }) {
                ForEach(KeyLightChannel.allCases, id: \.self) { channel in
                    Text(channel.title)
                }
            }
        } header: {
            Text("Key Light")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(sunTimes)
                Text("“All” reaches every light paired with the dongle.")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }

    /// The times the schedule is using today, so an entered location can be
    /// seen to work.
    private var sunTimes: String {
        let schedule = light.schedule
        let times = switch schedule.sun(onDayOf: .now) {
        case .staysUp: "The sun doesn't set today."
        case .staysDown: "The sun doesn't rise today."
        case .rises(let sunrise, let sunset):
            schedule.location == nil
                ? "Without a location, the light follows fixed times: sunrise at \(time(sunrise)) and sunset at \(time(sunset))."
                : "Today the sun rises at \(time(sunrise)) and sets at \(time(sunset))."
        }
        return times + " For south or west, enter a negative number."
    }

    private func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
}

/// Set when the slider is let go, so a light that's on changes once.
private struct TemperatureRow: View {
    let title: String
    let kelvin: Int
    let set: (Int) -> Void

    var body: some View {
        SliderRow(
            title: title,
            value: Double(kelvin),
            range: KeyLightCommand.temperatureRange.asDoubles,
            step: Double(KeyLightCommand.temperatureStep),
            isWorking: false,
            format: { "\(Int($0)) K" },
            adjust: { set(Int($0)) },
            commit: { set(Int($0)) })
    }
}

/// As `TemperatureRow`.
private struct BrightnessRow: View {
    let title: String
    let percent: Int
    let set: (Int) -> Void

    var body: some View {
        SliderRow(
            title: title,
            value: Double(percent),
            range: KeyLightAutomation.brightnessRange.asDoubles,
            isWorking: false,
            format: { "\(Int($0))%" },
            adjust: { set(Int($0)) },
            commit: { set(Int($0)) })
    }
}

/// The location for sun times, held here until it's a whole one.
private struct LocationRows: View {
    let light: KeyLightModel
    @State private var entry: LocationEntry
    /// The entry once typing paused, for the note about it.
    @State private var settled: LocationEntry

    init(light: KeyLightModel) {
        self.light = light
        let saved = LocationEntry(light.schedule.location)
        _entry = State(initialValue: saved)
        _settled = State(initialValue: saved)
    }

    var body: some View {
        TextField("Latitude", text: $entry.latitude, prompt: Text("Degrees"))
            .monospacedDigit()
            .onSubmit(apply)
            // A pause, so half a number doesn't change the light.
            .task(id: entry) {
                try? await Task.sleep(for: .milliseconds(600))
                if !Task.isCancelled { apply() }
            }
            // Closing the window ends that pause early.
            .onDisappear(perform: apply)
        TextField("Longitude", text: $entry.longitude, prompt: Text("Degrees"))
            .monospacedDigit()
            .onSubmit(apply)
        if let note {
            Text(note)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var note: String? {
        switch settled.reading {
        case .empty, .location: nil
        case .incomplete: "Enter both a latitude and a longitude."
        case .unusable: "That isn't a location. Latitude goes from -90 to 90 and longitude from -180 to 180, in degrees."
        }
    }

    /// An entry that isn't usable leaves the saved location as it was.
    private func apply() {
        settled = entry
        switch entry.reading {
        case .empty: save(nil)
        case .location(let location): save(location)
        case .incomplete, .unusable: break
        }
    }

    private func save(_ location: SunSchedule.Location?) {
        guard location != light.schedule.location else { return }
        light.setLocation(location)
    }
}

private extension KeyLightChannel {
    var title: String {
        switch self {
        case .all: "All"
        case .one(let number): "\(number)"
        }
    }
}
