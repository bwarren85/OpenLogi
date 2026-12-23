import SwiftUI

/// The key light's set-once options, in Settings: where sunrise and sunset
/// come from, and the dongle's channel. Saved settings, so they work without
/// the dongle.
struct KeyLightSettings: View {
    @Environment(KeyLightModel.self) private var light

    var body: some View {
        Section {
            KeyLightLocationRow(light: light)
            Picker("Channel", selection: Binding { light.channel } set: { light.setChannel($0) }) {
                ForEach(KeyLightChannel.allCases, id: \.self) { channel in
                    Text(channel.title)
                }
            }
            .help("“All” reaches every light paired with the dongle.")
        } header: {
            Text("Key light")
        } footer: {
            Text("The city sets sunrise and sunset for the light's curve through the day. The channel is the one the light itself is set to.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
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

/// The city sunrise and sunset come from, and the search to change it.
struct KeyLightLocationRow: View {
    let light: KeyLightModel
    @State private var search: PlaceSearch?

    var body: some View {
        if let search {
            CitySearch(search: search, hasLocation: light.schedule.location != nil, choose: { location in
                light.setLocation(location)
                self.search = nil
            }, cancel: { self.search = nil })
        } else {
            let location = light.schedule.location
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(location.map { $0.name ?? "Custom location" } ?? "No city chosen")
                    Text(times)
                        .font(.callout)
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 12)
                Button(location == nil ? "Choose…" : "Change…") { search = PlaceSearch() }
                    .controlSize(.small)
                    .accessibilityLabel(location == nil ? "Choose City" : "Change City")
            }
        }
    }

    /// The times the curve uses today.
    private var times: String {
        let sun = light.schedule.sunTimes(onDayOf: light.currentDate)
        let times = "Sunrise \(LightCurveChart.clock(sun.sunrise)) · Sunset \(LightCurveChart.clock(sun.sunset))"
        return switch light.schedule.sun(onDayOf: light.currentDate) {
        case nil, .rises: times
        case .staysUp: "The sun doesn't set today, so it uses: \(times)"
        case .staysDown: "The sun doesn't rise today, so it uses: \(times)"
        }
    }
}

private struct CitySearch: View {
    @Bindable var search: PlaceSearch
    let hasLocation: Bool
    let choose: (SunSchedule.Location?) -> Void
    let cancel: () -> Void

    @Environment(\.self) private var environment
    @FocusState private var isFieldFocused: Bool
    /// The city Return picks.
    @State private var highlighted = 0
    @State private var locating: Task<Void, Never>?
    private var isLocating: Bool { locating != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField("City", text: $search.text, prompt: Text("Search for a city"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .focused($isFieldFocused)
                    .onSubmit { if let city = search.city(at: highlighted) { pick(city) } }
                    .onKeyPress(.downArrow) { highlight(highlighted + 1) }
                    .onKeyPress(.upArrow) { highlight(highlighted - 1) }
                if isLocating || isSearching {
                    ProgressView().controlSize(.mini)
                }
                Button("Cancel", action: cancel)
                    .controlSize(.small)
            }
            if !search.cities.isEmpty {
                VStack(spacing: 2) {
                    ForEach(Array(search.cities.enumerated()), id: \.element) { index, city in
                        row(city, isHighlighted: !isSearching && index == highlighted)
                            .onHover { if $0 { highlighted = index } }
                    }
                }
                .disabled(isLocating || isSearching)
                // Found for what was typed before.
                .opacity(isSearching ? 0.5 : 1)
            }
            Text(note)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            if hasLocation {
                Button("Use Fixed Times Instead") { choose(nil) }
                    .controlSize(.small)
                    .help("Sunrise at 7:00 and sunset at 19:00, whatever the season")
            }
        }
        .onAppear { isFieldFocused = true }
        .onExitCommand(perform: cancel)
        // Cancelled, or left: a city still being looked up isn't wanted.
        .onDisappear { locating?.cancel() }
        .onChange(of: search.state) { highlighted = 0 }
    }

    private var isSearching: Bool {
        if case .searching = search.state { true } else { false }
    }

    private var note: String {
        switch search.state {
        case .noMatches: "No city by that name."
        case .failed: "Apple Maps can't be reached. Check your connection and try again."
        case .idle, .searching, .found: "What you type here is sent to Apple Maps."
        }
    }

    private func row(_ city: PlaceSuggestion, isHighlighted: Bool) -> some View {
        Button { pick(city) } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(city.title)
                if !city.subtitle.isEmpty {
                    Text(city.subtitle)
                        .font(.callout)
                }
            }
            .foregroundStyle(isHighlighted ? AnyShapeStyle(textOnAccent) : AnyShapeStyle(.primary))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(isHighlighted ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.clear),
                        in: .rect(cornerRadius: 8, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }

    /// Black or white, whichever reads on the user's accent colour.
    private var textOnAccent: Color { Color.accentColor.resolve(in: environment).readableText }

    private func highlight(_ index: Int) -> KeyPress.Result {
        guard search.city(at: index) != nil else { return .ignored }
        highlighted = index
        return .handled
    }

    private func pick(_ city: PlaceSuggestion) {
        guard !isLocating else { return }
        locating = Task {
            let location = await search.locate(city)
            guard !Task.isCancelled else { return }
            locating = nil
            if let location { choose(location) }
        }
    }
}
