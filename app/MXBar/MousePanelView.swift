import SwiftUI

/// A mouse's page: its connection, then pointer, haptic and scroll-wheel
/// settings, in two columns when the window is wide enough.
struct MousePanelView: View {
    @Environment(AgentModel.self) private var model
    @Environment(PointerModel.self) private var pointer
    let id: DeviceID

    /// Below this width the two columns stack into one.
    private static let twoColumnWidth: CGFloat = 860

    var body: some View {
        GeometryReader { geometry in
            if geometry.size.width >= Self.twoColumnWidth {
                HStack(alignment: .top, spacing: 0) {
                    Form { mouseColumn }
                    Form { wheelColumn }
                }
            } else {
                Form {
                    mouseColumn
                    wheelColumn
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(id.displayName)
    }

    /// The mouse's state, how the pointer moves, and the haptic panel.
    @ViewBuilder private var mouseColumn: some View {
        StatusSection(mouse: model.mouse(id))
        if let problem = pointer.problem {
            ProblemRow(message: problem, dismiss: pointer.dismissProblem)
        }
        if let panel = pointer.panel {
            PointerSection(panel: panel)
            if let force = panel.force {
                HapticSection(force: force, online: panel.online)
            }
        } else if pointer.isWorking {
            Section {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Reading the mouse…").foregroundStyle(.secondary)
                }
            }
        }
    }

    /// The scroll wheel.
    @ViewBuilder private var wheelColumn: some View {
        if let panel = pointer.panel {
            WheelSection(panel: panel)
            if let hold = panel.wheelHold {
                HorizontalScrollSection(hold: hold)
            }
        }
    }
}

// MARK: Status

private struct StatusSection: View {
    @Environment(AgentModel.self) private var model
    let mouse: Mouse?

    var body: some View {
        Section {
            if let mouse {
                LabeledContent("Status", value: mouse.online ? "Connected" : "Asleep or out of range")
                LabeledContent("Connection", value: mouse.transport.label)
                LabeledContent("Battery") {
                    if let battery = mouse.battery, mouse.online {
                        Label(battery.label, systemImage: battery.systemImage)
                            .monospacedDigit()
                    } else {
                        Text("—")
                    }
                }
            } else if model.connection.isConnected {
                LabeledContent("Status", value: "The agent hasn't seen this mouse")
            } else {
                LabeledContent("Status", value: "Waiting for the OpenLogi agent")
            }
        } footer: {
            if let mouse, !mouse.online {
                Text("Move the mouse to wake it. Until then, settings stored on the mouse can't change.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: Pointer

private struct PointerSection: View {
    @Environment(PointerModel.self) private var pointer
    let panel: PointerPanel

    var body: some View {
        if panel.dpi != nil || panel.pointerSpeed != nil || panel.reportRate != nil {
            Section("Pointer") {
                if let dpi = panel.dpi {
                    SettingSlider(
                        title: "Sensitivity",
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
                    Picker("Report rate", selection: Binding {
                        rate.current
                    } set: { pointer.setReportRate($0) }) {
                        ForEach(rate.supported, id: \.self) { hertz in
                            Text(hertz.reportRateLabel).tag(hertz)
                        }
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
        LabeledContent("Presets") {
            HStack(spacing: 6) {
                ForEach(dpi.presets, id: \.self) { preset in
                    Button("\(preset)") { pointer.setDpi(preset) }
                        .buttonStyle(.bordered)
                        .tint(preset == dpi.current ? .accentColor : nil)
                        .monospacedDigit()
                        .contextMenu {
                            Button("Remove \(preset) DPI") {
                                pointer.setDpiPresets(dpi.presets.filter { $0 != preset })
                            }
                        }
                        .help("Set \(preset) DPI. Right-click to remove.")
                }
                if !dpi.presets.contains(dpi.current), dpi.presets.count < Self.limit {
                    Button {
                        pointer.setDpiPresets(dpi.presets + [dpi.current])
                    } label: {
                        Label("Add \(dpi.current)", systemImage: "plus")
                    }
                    .buttonStyle(.borderless)
                    .help("Save the current DPI as a preset")
                }
            }
        }
    }
}

// MARK: Haptic panel

private struct HapticSection: View {
    @Environment(PointerModel.self) private var pointer
    let force: ForceSetting
    let online: Bool

    var body: some View {
        Section {
            SettingSlider(
                title: "Press force",
                value: Double(force.current),
                range: Double(force.min)...Double(force.max),
                step: 1,
                format: { describe($0) },
                commit: { pointer.setPressForce(UInt16($0.rounded())) })
            if force.current != force.default {
                LabeledContent("") {
                    Button("Reset to Default") { pointer.setPressForce(force.default) }
                }
            }
        } header: {
            Text("Haptic panel")
        } footer: {
            Text("How hard you press the panel on the side of the mouse before it clicks.")
                .font(.callout)
                .foregroundStyle(.secondary)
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

private struct WheelSection: View {
    @Environment(PointerModel.self) private var pointer
    let panel: PointerPanel

    var body: some View {
        Section("Scroll wheel") {
            if let smartshift = panel.smartshift {
                SmartShiftRows(setting: smartshift)
                    .disabled(!panel.online)
            }
            Toggle("Reverse scroll direction", isOn: Binding {
                panel.scroll.inverted
            } set: { pointer.setScrollInverted($0) })
            if let high = panel.scroll.highResolution {
                Toggle("High-resolution scrolling", isOn: Binding {
                    high
                } set: { pointer.setHighResolutionScroll($0) })
                .disabled(!panel.online)
            }
            Toggle("Smooth scrolling", isOn: Binding {
                panel.scroll.smooth
            } set: { pointer.setSmoothScroll($0) })
        }
    }
}

private struct SmartShiftRows: View {
    @Environment(PointerModel.self) private var pointer
    let setting: SmartShiftSetting

    var body: some View {
        Picker("Wheel mode", selection: Binding {
            setting.ratchet
        } set: { ratchet in
            var next = setting
            next.ratchet = ratchet
            pointer.setSmartShift(next)
        }) {
            Text("Ratchet").tag(true)
            Text("Free spin").tag(false)
        }
        .pickerStyle(.segmented)
        Toggle("SmartShift", isOn: Binding {
            setting.smart
        } set: { smart in
            var next = setting
            next.smart = smart
            pointer.setSmartShift(next)
        })
        .disabled(!setting.ratchet)
        .help("Switch from ratchet to free spin when you flick the wheel")
        SettingSlider(
            title: "Free spin above",
            value: Double(setting.threshold),
            range: Double(setting.thresholdMin)...Double(setting.thresholdMax),
            step: 1,
            format: { String(format: "%.1f turns/s", $0 / 4) },
            commit: { threshold in
                var next = setting
                next.threshold = UInt8(threshold.rounded())
                pointer.setSmartShift(next)
            })
        .disabled(!setting.ratchet || !setting.smart)
        if let torque = setting.torque {
            SettingSlider(
                title: "Ratchet force",
                value: Double(torque),
                range: 1...100,
                step: 1,
                format: { "\(Int($0.rounded()))%" },
                commit: { force in
                    var next = setting
                    next.torque = UInt8(force.rounded())
                    pointer.setSmartShift(next)
                })
            .disabled(!setting.ratchet)
        }
    }
}

private struct HorizontalScrollSection: View {
    @Environment(PointerModel.self) private var pointer
    let hold: WheelHoldSetting

    var body: some View {
        Section {
            Toggle("Hold Back to scroll sideways", isOn: Binding {
                hold.back
            } set: { pointer.setWheelHold(.back, on: $0) })
            Toggle("Hold Forward to scroll sideways", isOn: Binding {
                hold.forward
            } set: { pointer.setWheelHold(.forward, on: $0) })
        } header: {
            Text("Horizontal scrolling")
        } footer: {
            Text("Hold the button and turn the wheel to scroll left and right. A press without scrolling still goes back or forward.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: Rows

/// A slider that writes when let go. Shows the value under the thumb while
/// dragging, and until the mouse's answer arrives.
private struct SettingSlider: View {
    @Environment(PointerModel.self) private var pointer
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String
    let commit: (Double) -> Void

    @State private var held: Double?
    @State private var editing = false

    var body: some View {
        let shown = held ?? value
        LabeledContent {
            HStack(spacing: 10) {
                Slider(value: Binding {
                    shown
                } set: { held = $0 }, in: range, step: step) { isEditing in
                    editing = isEditing
                    guard !isEditing else { return }
                    if let held, held != value { commit(held) } else { held = nil }
                }
                .labelsHidden()
                Text(format(shown))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 84, alignment: .trailing)
            }
        } label: {
            Text(title)
        }
        .onChange(of: pointer.isWorking) { _, working in
            if !working, !editing { held = nil }
        }
        .accessibilityValue(format(shown))
    }
}

extension UInt16 {
    /// A report rate in hertz, as Logi Options+ writes it.
    var reportRateLabel: String {
        self >= 1000 && self % 1000 == 0 ? "\(self / 1000) kHz" : "\(self) Hz"
    }
}
