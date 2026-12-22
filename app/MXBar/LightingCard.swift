import SwiftUI

/// How the camera's picture is lit: the key light's set-once options, on the
/// camera's page. They're saved settings, so they work without the dongle.
struct LightingCard: View {
    @Environment(KeyLightModel.self) private var light
    @State private var selection: Int?

    var body: some View {
        SettingsCard(title: "Lighting") {
            if !light.isDonglePresent {
                Text("The key light's dongle isn't plugged in. Changes here are kept for when it is.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            SwitchRow(title: "Turn on with the camera",
                      isOn: Binding { light.isAutomationOn } set: { light.setAutomation($0) })
            // The chart's "now" moves with the clock.
            TimelineView(.everyMinute) { _ in
                ThroughTheDay(light: light, date: light.currentDate, selection: $selection)
            }
            LocationRow(light: light)
            SettingRow(title: "Channel") {
                Picker("Channel", selection: Binding { light.channel } set: { light.setChannel($0) }) {
                    ForEach(KeyLightChannel.allCases, id: \.self) { channel in
                        Text(channel.title)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            .help("“All” reaches every light paired with the dongle.")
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

// MARK: The curve

private struct ThroughTheDay: View {
    let light: KeyLightModel
    let date: Date
    @Binding var selection: Int?
    @Environment(\.undoManager) private var undoManager
    @State private var isConfirmingReset = false

    var body: some View {
        let curve = light.schedule.curve
        let sun = light.schedule.sunTimes(onDayOf: date)
        let now = SunSchedule.minute(of: date)
        let selected = selection.flatMap(curve.point)
        VStack(alignment: .leading, spacing: 10) {
            SettingRow(title: "Through the day") {
                Button("Undo", systemImage: "arrow.uturn.backward", action: light.curveHistory.undo)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .disabled(!light.curveHistory.canUndo)
                    .help("Undo the last change to the curve")
                    .accessibilityLabel("Undo Curve Change")
                Button("Add Point", systemImage: "plus") { add(at: now, sun: sun) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .disabled(!curve.canAdd)
                    .help(curve.canAdd ? "Add a point" : "The curve can have up to 8 points")
            }
            LightCurveChart(curve: curve, sun: sun, now: now, selected: selected?.id,
                            select: { selection = $0 },
                            drag: light.dragCurve, commit: light.commitCurve, adjust: light.adjustCurve)
            if let selected {
                PointEditor(light: light, point: selected, sun: sun)
                    .padding(.top, 4)
            }
            HStack(spacing: 12) {
                if selected == nil {
                    Text("Click a point to change it, or drag it.")
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button("Reset Curve…") { isConfirmingReset = true }
                    .buttonStyle(.borderless)
                    .disabled(curve == LightCurve())
                    .help("Go back to MXBar's starting curve")
                    .confirmationDialog("Reset the curve?", isPresented: $isConfirmingReset) {
                        Button("Reset", role: .destructive) {
                            light.resetCurve()
                            selection = nil
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Brightness and temperature through the day go back to MXBar's starting curve.")
                    }
            }
            .font(.callout)
        }
        .onExitCommand { selection = nil }
        .onChange(of: undoManager, initial: true) { _, manager in
            if let manager { light.curveHistory.use(manager) }
        }
        // A deleted point's number can be given to another later.
        .onChange(of: selected == nil) { _, isGone in
            if isGone { selection = nil }
        }
    }

    /// At the current time, or where there's most room if a point is already
    /// about there.
    private func add(at now: Double, sun: SunTimes) {
        var curve = light.schedule.curve
        guard let id = curve.add(at: now, sun: sun) ?? curve.add(at: curve.middleOfWidestGap(sun), sun: sun)
        else { return }
        light.commitCurve(curve, as: .addPoint)
        selection = id
    }
}

/// The selected point: when it is, and its light.
private struct PointEditor: View {
    let light: KeyLightModel
    let point: LightCurve.Point
    let sun: SunTimes

    var body: some View {
        let minute = light.schedule.curve.minute(of: point.id, sun: sun) ?? 0
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(point.place)
                        .fontWeight(.medium)
                    Text("\(LightCurveChart.clock(minute)) today")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .monospacedDigit()
                .accessibilityElement(children: .combine)
                Spacer(minLength: 8)
                Stepper("Time", onIncrement: { move(to: minute + LightCurve.placeStep) },
                        onDecrement: { move(to: minute - LightCurve.placeStep) })
                    .labelsHidden()
                    .accessibilityValue(point.place)
                    .help("Move this point later or earlier")
                Button("Delete Point", systemImage: "trash") {
                    change({ light.commitCurve($0, as: .deletePoint) }) { $0.remove(point.id) }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .disabled(!light.schedule.curve.canRemove)
                .help(light.schedule.curve.canRemove ? "Delete this point" : "The curve needs at least 2 points")
            }
            CapsuleSliderRow(value: "\(point.brightness)%", slider: .brightness(
                point.brightness,
                drag: { setBrightness($0, light.dragCurve) },
                adjust: { setBrightness($0) { light.adjustCurve($0, as: .changeBrightness(point.id)) } },
                commit: { setBrightness($0) { light.commitCurve($0, as: .changeBrightness(point.id)) } })) {}
            CapsuleSliderRow(value: "\(point.kelvin) K", slider: .temperature(
                point.kelvin,
                drag: { setKelvin($0, light.dragCurve) },
                adjust: { setKelvin($0) { light.adjustCurve($0, as: .changeTemperature(point.id)) } },
                commit: { setKelvin($0) { light.commitCurve($0, as: .changeTemperature(point.id)) } })) {}
        }
        .padding(12)
        .background(.fill.quaternary, in: .rect(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Selected point")
    }

    private func move(to minute: Double) {
        change({ light.adjustCurve($0, as: .movePoint(point.id)) }) { $0.move(point.id, to: minute, sun: sun) }
    }

    private func setBrightness(_ percent: Int, _ send: (LightCurve) -> Void) {
        change(send) { $0.setBrightness(percent, of: point.id) }
    }

    private func setKelvin(_ kelvin: Int, _ send: (LightCurve) -> Void) {
        change(send) { $0.setKelvin(kelvin, of: point.id) }
    }

    private func change(_ send: (LightCurve) -> Void, _ change: (inout LightCurve) -> Void) {
        var curve = light.schedule.curve
        change(&curve)
        send(curve)
    }
}

// MARK: Location

/// The city sunrise and sunset come from, and the search to change it.
private struct LocationRow: View {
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
                        .foregroundStyle(.secondary)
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
                .foregroundStyle(.secondary)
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
                        .foregroundStyle(isHighlighted ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                }
            }
            .foregroundStyle(isHighlighted ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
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
