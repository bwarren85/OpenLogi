import SwiftUI

/// How the camera's picture is lit, as the Light section of the camera's
/// inspector: the key light's curve through the day, and its levels now. The
/// curve is a saved setting, so it works without the dongle.
struct LightSection: View {
    @Environment(KeyLightModel.self) private var light
    @Environment(\.showsLivePreview) private var isShowing
    /// The point being edited.
    @Binding var selection: Int?
    /// The light was changed by hand, or a point picked, while this was on
    /// show.
    let edited: () -> Void

    var body: some View {
        SettingsGroup(title: "Key light") {
            if light.isDonglePresent {
                // First, where someone coming from the menu bar panel looks
                // for them. Set by hand here, then kept, is another way to
                // shape the curve.
                KeyLightLevels(light: light, isOnGlass: true)
            } else {
                Text("The key light's dongle isn't plugged in. Changes here are kept for when it is.")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            SwitchRow(title: "Turn on with the camera",
                      isOn: Binding { light.isAutomationOn } set: { light.setAutomation($0) })
        }
        // The chart's "now" moves with the clock.
        TimelineView(.everyMinute) { _ in
            ThroughTheDay(light: light, date: light.currentDate, selection: $selection, edited: edited)
        }
        // Read from the light itself, so one made in the menu bar panel
        // counts too while this is on show. Not while another device's page
        // is: nobody was working here then.
        .onChange(of: light.touch(selectedPoint: selection)) { before, now in
            if isShowing, now.isEdit(since: before) { edited() }
        }
        // Another device's tab was chosen with a point or one of its sliders
        // still held. The camera's page is hidden, not taken away, so nothing
        // disappears, and a drag under a hidden page never says it ended.
        .onChange(of: isShowing) { if !isShowing { light.finishCurveDrag() } }
    }
}

// MARK: The curve

private struct ThroughTheDay: View {
    let light: KeyLightModel
    let date: Date
    @Binding var selection: Int?
    let edited: () -> Void
    @State private var isConfirmingReset = false

    var body: some View {
        let curve = light.schedule.curve
        let sun = light.schedule.sunTimes(onDayOf: date)
        let now = SunSchedule.minute(of: date)
        let selected = selection.flatMap(curve.point)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text("Through the day")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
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
                    .help(curve.canAdd ? "Add a point" : "The curve can have up to \(LightCurve.pointLimits.upperBound) points")
            }
            LightCurveChart(curve: curve, sun: sun, now: now, selected: selected?.id,
                            select: { selection = $0 },
                            begin: light.beginCurveDrag, drag: light.dragCurve, commit: light.endCurveDrag,
                            adjust: light.adjustCurve)
            if let selected {
                PointEditor(light: light, point: selected, sun: sun)
                    .padding(.top, 4)
            }
            HStack(spacing: 12) {
                if selected == nil {
                    Text("Click a point to change it, or drag it.")
                }
                Spacer(minLength: 0)
                Button("Reset Curve…") {
                    isConfirmingReset = true
                    // So the camera coming back doesn't change the section
                    // and take the question away with it.
                    edited()
                }
                    .panelTextButton()
                    .disabled(curve == LightCurve())
                    .help("Go back to Emmex's starting curve")
                    .confirmationDialog("Reset the curve?", isPresented: $isConfirmingReset) {
                        Button("Reset", role: .destructive) {
                            light.resetCurve()
                            selection = nil
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Brightness and temperature through the day go back to Emmex's starting curve.")
                    }
            }
            .font(.callout)
        }
        .onExitCommand { selection = nil }
        // Hidden with the inspector, or closed with the window, while a
        // point was being dragged: nothing will say it was let go.
        .onDisappear { light.finishCurveDrag() }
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

extension View {
    /// What editing `light`'s curve needs from the page its views are on, so
    /// it holds while they're away: the window's undo manager, and a
    /// selection that never outlives its point.
    func curveEditing(_ light: KeyLightModel, selection: Binding<Int?>) -> some View {
        modifier(CurveEditing(light: light, selection: selection))
    }
}

private struct CurveEditing: ViewModifier {
    let light: KeyLightModel
    @Binding var selection: Int?
    @Environment(\.undoManager) private var undoManager

    func body(content: Content) -> some View {
        content
            .onChange(of: undoManager, initial: true) { _, manager in
                if let manager { light.curveHistory.use(manager) }
            }
            .onChange(of: light.schedule.curve) { _, curve in
                if curve.selection(keeping: selection) != selection { selection = nil }
            }
    }
}

/// The selected point: when it is, and its light. Titled with its time, so
/// its sliders aren't taken for the light's levels now.
private struct PointEditor: View {
    let light: KeyLightModel
    let point: LightCurve.Point
    let sun: SunTimes

    var body: some View {
        let minute = light.schedule.curve.minute(of: point.id, sun: sun) ?? 0
        // Said with each slider's value, so VoiceOver can tell them from
        // the levels now, which have the same names.
        let spokenTime = "At \(LightCurveChart.clock(minute)), "
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Light at \(LightCurveChart.clock(minute))")
                        .fontWeight(.medium)
                    Text(point.place)
                        .font(.callout)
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
            CapsuleSliderRow(slider: .brightness(
                point.brightness, spokenPrefix: spokenTime, begin: light.beginCurveDrag,
                drag: { setBrightness($0) { light.dragCurve($0, as: .changeBrightness(point.id)) } },
                adjust: { setBrightness($0) { light.adjustCurve($0, as: .changeBrightness(point.id)) } },
                commit: { setBrightness($0) { light.endCurveDrag($0, as: .changeBrightness(point.id)) } })) {
                SliderValue(text: "\(point.brightness)%")
            }
            CapsuleSliderRow(slider: .temperature(
                point.kelvin, spokenPrefix: spokenTime, begin: light.beginCurveDrag,
                drag: { setKelvin($0) { light.dragCurve($0, as: .changeTemperature(point.id)) } },
                adjust: { setKelvin($0) { light.adjustCurve($0, as: .changeTemperature(point.id)) } },
                commit: { setKelvin($0) { light.endCurveDrag($0, as: .changeTemperature(point.id)) } })) {
                SliderValue(text: "\(point.kelvin) K")
            }
        }
        .padding(12)
        .background(.fill.quaternary, in: .rect(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Selected point")
        // Escape deselects the point with one of these sliders still held,
        // and takes them away before they can say they were let go. A point
        // held on the chart is the chart's to finish.
        .onDisappear { light.finishPointSliderDrag() }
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
