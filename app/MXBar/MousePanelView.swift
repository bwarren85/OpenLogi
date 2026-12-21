import SwiftUI

/// A mouse's page: a header with its state, then pointer, haptic and
/// scroll-wheel cards, in two columns when the window is wide enough.
struct MousePanelView: View {
    @Environment(AgentModel.self) private var model
    @Environment(PointerModel.self) private var pointer
    let id: DeviceID

    /// Below this page width the two columns stack into one.
    private static let twoColumnWidth: CGFloat = 820

    @State private var width: CGFloat = 0

    var body: some View {
        let mouse = model.mouse(id)
        DevicePage {
            MouseHeader(id: id, mouse: mouse)
            if let problem = pointer.problem {
                ProblemBanner(message: problem, dismiss: pointer.dismissProblem)
            }
            if let mouse, !mouse.online {
                NoticeCard(title: "Asleep or out of range",
                           message: "Move the mouse to wake it. Until then, settings stored on the mouse can't change.",
                           systemImage: "moon.zzz.fill")
            }
            if let panel = pointer.panel {
                if width >= Self.twoColumnWidth {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(spacing: 16) { mouseColumn(panel) }
                        VStack(spacing: 16) { wheelColumn(panel) }
                    }
                } else {
                    mouseColumn(panel)
                    wheelColumn(panel)
                }
            } else if pointer.isWorking {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Reading the mouse…").foregroundStyle(.secondary)
                }
                .padding(.leading, 4)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .navigationTitle(id.displayName)
    }

    /// How the pointer moves, and the haptic panel.
    @ViewBuilder private func mouseColumn(_ panel: PointerPanel) -> some View {
        PointerCard(panel: panel)
        if let force = panel.force {
            HapticCard(force: force, online: panel.online)
        }
        ScrollingCard(panel: panel)
    }

    /// The scroll wheel.
    @ViewBuilder private func wheelColumn(_ panel: PointerPanel) -> some View {
        if let smartshift = panel.smartshift {
            WheelCard(setting: smartshift, online: panel.online)
        }
        if let hold = panel.wheelHold {
            HorizontalScrollCard(hold: hold)
        }
    }
}

/// The mouse's tile, name, connection and battery.
struct MouseHeader: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID
    let mouse: Mouse?

    var body: some View {
        DeviceHeader(id: id,
                     isPresent: mouse?.online == true,
                     status: status,
                     battery: mouse?.online == true ? mouse?.battery : nil)
    }

    private var status: String {
        guard let mouse else {
            return model.connection.isConnected ? "Not found" : "Waiting for the OpenLogi agent"
        }
        return mouse.online ? "Connected over \(mouse.transport.label)" : "Asleep or out of range"
    }
}

// MARK: Pointer

private struct PointerCard: View {
    @Environment(PointerModel.self) private var pointer
    let panel: PointerPanel

    var body: some View {
        if panel.dpi != nil || panel.pointerSpeed != nil || panel.reportRate != nil {
            SettingsCard(title: "Pointer", systemImage: "cursorarrow.motionlines") {
                if let dpi = panel.dpi {
                    SettingSlider(
                        title: "Tracking speed",
                        value: Double(dpi.current),
                        range: Double(dpi.min)...Double(dpi.max),
                        step: Double(max(dpi.step, 1)),
                        format: { "\(Int($0)) DPI" },
                        commit: { pointer.setDpi(UInt16($0)) })
                    DpiPresetsRow(dpi: dpi)
                }
                if let speed = panel.pointerSpeed {
                    SettingSlider(
                        title: "Pointer speed",
                        value: Double(speed),
                        range: 0...100,
                        step: 1,
                        format: { "\(Int($0.rounded()))%" },
                        commit: { pointer.setPointerSpeed(Float($0)) })
                }
                if let rate = panel.reportRate, rate.supported.count > 1 {
                    SettingRow(title: "Report rate") {
                        Picker("Report rate", selection: Binding {
                            rate.current
                        } set: { pointer.setReportRate($0) }) {
                            ForEach(rate.supported, id: \.self) { hertz in
                                Text(hertz.reportRateLabel).tag(hertz)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                }
            }
            .disabled(!panel.online)
        }
    }
}

/// Quick picks for the DPI: click one to use it, add the current DPI, or
/// remove one from its context menu.
private struct DpiPresetsRow: View {
    @Environment(PointerModel.self) private var pointer
    let dpi: DpiSetting

    /// More quick picks than this stop fitting on one row.
    private static let limit = 5

    var body: some View {
        SettingRow(title: "Presets") {
            HStack(spacing: 6) {
                ForEach(dpi.presets, id: \.self) { preset in
                    Chip(title: String(preset), isSelected: preset == dpi.current) {
                        pointer.setDpi(preset)
                    }
                    .monospacedDigit()
                    .contextMenu {
                        Button("Remove \(String(preset)) DPI") {
                            pointer.setDpiPresets(dpi.presets.filter { $0 != preset })
                        }
                    }
                    .help("Set \(String(preset)) DPI. Right-click to remove.")
                }
                if !dpi.presets.contains(dpi.current), dpi.presets.count < Self.limit {
                    Button {
                        pointer.setDpiPresets(dpi.presets + [dpi.current])
                    } label: {
                        Label("Add \(String(dpi.current))", systemImage: "plus")
                    }
                    .buttonStyle(.borderless)
                    .help("Save the current DPI as a preset")
                }
            }
        }
    }
}

// MARK: Haptic panel

private struct HapticCard: View {
    @Environment(PointerModel.self) private var pointer
    let force: ForceSetting
    let online: Bool

    var body: some View {
        SettingsCard(title: "Haptic panel", systemImage: "hand.tap",
                     note: "How hard you press the panel on the side of the mouse before it clicks.") {
            SettingSlider(
                title: "Press force",
                value: Double(force.current),
                range: Double(force.min)...Double(force.max),
                step: 1,
                format: { describe($0) },
                commit: { pointer.setPressForce(UInt16($0.rounded())) },
                reset: force.current == force.default ? nil : { pointer.setPressForce(force.default) })
        }
        .disabled(!online)
    }

    /// The force as a share of the range between lightest and firmest.
    private func describe(_ value: Double) -> String {
        let span = Double(force.max) - Double(force.min)
        guard span > 0 else { return "—" }
        if Int(value.rounded()) == Int(force.default) { return "Default" }
        let percent = Int(((value - Double(force.min)) / span * 100).rounded())
        return "\(percent)%"
    }
}

// MARK: Scroll wheel

/// The wheel's own behaviour, stored on the mouse.
private struct WheelCard: View {
    let setting: SmartShiftSetting
    let online: Bool

    var body: some View {
        SettingsCard(title: "Scroll wheel", systemImage: "computermouse",
                     note: setting.ratchet
                        ? "SmartShift lets the wheel spin freely when you flick it faster than the speed above, then clicks back to ratchet."
                        : nil) {
            SmartShiftRows(setting: setting)
        }
        .disabled(!online)
    }
}

/// How scrolling feels on this Mac.
private struct ScrollingCard: View {
    @Environment(PointerModel.self) private var pointer
    let panel: PointerPanel

    var body: some View {
        SettingsCard(title: "Scrolling", systemImage: "scroll") {
            SwitchRow(title: "Reverse scroll direction", isOn: Binding {
                panel.scroll.inverted
            } set: { pointer.setScrollInverted($0) })
            if let high = panel.scroll.highResolution {
                SwitchRow(title: "High-resolution scrolling", isOn: Binding {
                    high
                } set: { pointer.setHighResolutionScroll($0) })
                .disabled(!panel.online)
            }
            SwitchRow(title: "Smooth scrolling", isOn: Binding {
                panel.scroll.smooth
            } set: { pointer.setSmoothScroll($0) })
        }
    }
}

private struct SmartShiftRows: View {
    @Environment(PointerModel.self) private var pointer
    let setting: SmartShiftSetting

    var body: some View {
        SettingRow(title: "Wheel mode") {
            Picker("Wheel mode", selection: Binding {
                setting.ratchet
            } set: { ratchet in
                write { $0.ratchet = ratchet }
            }) {
                Text("Ratchet").tag(true)
                Text("Free spin").tag(false)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
        if setting.ratchet {
            SwitchRow(title: "SmartShift", isOn: Binding {
                setting.smart
            } set: { smart in
                write { $0.smart = smart }
            })
            SettingSlider(
                title: "Free spin above",
                value: Double(setting.threshold),
                range: Double(setting.thresholdMin)...Double(setting.thresholdMax),
                step: 1,
                format: { String(format: "%.1f turns/s", $0 / 4) },
                commit: { threshold in
                    write { $0.threshold = UInt8(threshold.rounded()) }
                })
            .disabled(!setting.smart)
            if let torque = setting.torque {
                SettingSlider(
                    title: "Ratchet force",
                    value: Double(torque),
                    range: 1...100,
                    step: 1,
                    format: { "\(Int($0.rounded()))%" },
                    commit: { force in
                        write { $0.torque = UInt8(force.rounded()) }
                    })
            }
        }
    }

    /// Write the current setting with one part changed.
    private func write(_ change: (inout SmartShiftSetting) -> Void) {
        var next = setting
        change(&next)
        pointer.setSmartShift(next)
    }
}

private struct HorizontalScrollCard: View {
    @Environment(PointerModel.self) private var pointer
    let hold: WheelHoldSetting

    var body: some View {
        SettingsCard(title: "Horizontal scrolling", systemImage: "arrow.left.and.right",
                     note: "Hold the button and turn the wheel to scroll left and right. A press without scrolling still goes back or forward.") {
            SwitchRow(title: "Hold Back to scroll sideways", isOn: Binding {
                hold.back
            } set: { pointer.setWheelHold(.back, on: $0) })
            SwitchRow(title: "Hold Forward to scroll sideways", isOn: Binding {
                hold.forward
            } set: { pointer.setWheelHold(.forward, on: $0) })
        }
    }
}

// MARK: Rows

/// A slider that writes when let go: its name and value above, the track
/// below. Shows the value under the thumb while dragging, and a spinner until
/// the mouse's answer arrives.
private struct SettingSlider: View {
    @Environment(PointerModel.self) private var pointer
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String
    let commit: (Double) -> Void
    var reset: (() -> Void)?

    @State private var held: Double?
    @State private var editing = false

    var body: some View {
        let shown = held ?? value
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title)
                Spacer(minLength: 8)
                if held != nil, !editing, pointer.isWorking {
                    ProgressView().controlSize(.mini)
                }
                if let reset {
                    Button("Reset", action: reset)
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                        .help("Go back to the default")
                }
                Text(format(shown))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            // No `step:` here: it draws a tick for every step. Snap instead.
            Slider(value: Binding {
                shown
            } set: { held = snapped($0) }, in: range) { isEditing in
                editing = isEditing
                guard !isEditing else { return }
                if let held, held != value { commit(held) } else { held = nil }
            }
            .labelsHidden()
            .accessibilityLabel(title)
            .accessibilityValue(format(shown))
        }
        .onChange(of: pointer.isWorking) { _, working in
            if !working, !editing { held = nil }
        }
    }

    private func snapped(_ raw: Double) -> Double {
        let steps = ((raw - range.lowerBound) / step).rounded()
        return min(range.upperBound, range.lowerBound + steps * step)
    }
}

extension UInt16 {
    /// A report rate in hertz, as Logi Options+ writes it.
    var reportRateLabel: String {
        self >= 1000 && self % 1000 == 0 ? "\(self / 1000) kHz" : "\(self) Hz"
    }
}
