import SwiftUI

/// A mouse's page, laid out like the camera page: the mouse and what each
/// button does stay in view on the left while the pointer, haptic and
/// scrolling cards scroll on the right. Narrow, everything stacks.
struct MousePanelView: View {
    @Environment(AgentModel.self) private var model
    @Environment(PointerModel.self) private var pointer
    @Environment(ButtonsModel.self) private var buttons
    let id: DeviceID

    /// Below this page width the settings go under the buttons.
    private static let wideWidth: CGFloat = 900
    /// The settings column's width in the side-by-side layout.
    private static let settingsWidth: CGFloat = 380

    @State private var width: CGFloat = 0

    var body: some View {
        Group {
            // Nothing until the page is measured, so the first layout is the
            // right one.
            if width == 0 {
                Color.clear
            } else if width >= Self.wideWidth {
                HStack(spacing: 0) {
                    stage
                        .padding([.leading, .vertical], 24)
                        .padding(.trailing, 8)
                    ScrollView {
                        VStack(spacing: 16) { settings }
                            .padding(24)
                    }
                    .frame(width: Self.settingsWidth + 48)
                    .frame(minHeight: 0, maxHeight: .infinity)
                }
            } else {
                DevicePage {
                    stage
                    settings
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onAppear { buttons.refresh() }
        .navigationTitle(id.displayName)
        .toolbar(removing: .title)
    }

    /// The header, any notices, and the buttons on the mouse.
    private var stage: some View {
        let mouse = model.mouse(id)
        return VStack(alignment: .leading, spacing: 16) {
            MouseHeader(id: id, mouse: mouse)
            if let problem = pointer.problem {
                ProblemBanner(message: problem, dismiss: pointer.dismissProblem)
            }
            if let problem = buttons.problem {
                ProblemBanner(message: problem, dismiss: buttons.dismissProblem)
            }
            if let mouse, !mouse.online {
                NoticeCard(title: "Asleep or out of range",
                           message: "Move the mouse to wake it. Until then, settings stored on the mouse can't change.",
                           systemImage: "moon.zzz.fill")
            }
            AppProfileBar(appScroll: id == .master ? model.appScroll : nil)
            if let panel = buttons.panel {
                ButtonMap(panel: panel)
            } else if buttons.isWorking {
                ProgressView().frame(maxWidth: .infinity, minHeight: 200)
            } else {
                Button("Try Again") { buttons.refresh() }
                    .frame(maxWidth: .infinity, minHeight: 200)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The pointer, haptic and scrolling cards.
    @ViewBuilder private var settings: some View {
        if id == .master, let app = buttons.app, let appScroll = model.appScroll {
            AppScrollCard(app: app, model: appScroll)
                .id(app)
        }
        if let panel = pointer.panel {
            cards(panel)
        } else if pointer.isWorking {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Reading the mouse…").foregroundStyle(.secondary)
            }
            .padding(.leading, 4)
        }
    }

    /// The settings cards, in one column.
    @ViewBuilder private func cards(_ panel: PointerPanel) -> some View {
        PointerCard(panel: panel)
        if let force = panel.force {
            HapticCard(force: force, online: panel.online)
        }
        if let smartshift = panel.smartshift {
            WheelCard(setting: smartshift, online: panel.online)
        }
        ScrollingCard(panel: panel)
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
        let isOnline = mouse?.online == true
        DeviceHeader(id: id,
                     isPresent: isOnline,
                     status: status,
                     battery: isOnline ? mouse?.battery : nil,
                     transport: isOnline ? mouse?.transport : nil)
    }

    private var status: String {
        guard let mouse else {
            return model.connection.isConnected ? "Not found" : "Waiting for MXBar Agent"
        }
        return mouse.online ? "Connected" : "Asleep or out of range"
    }
}

// MARK: Pointer

private struct PointerCard: View {
    @Environment(PointerModel.self) private var pointer
    let panel: PointerPanel

    var body: some View {
        if panel.dpi != nil || panel.pointerSpeed != nil || panel.reportRate != nil {
            SettingsCard(title: "Pointer") {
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
        SettingsCard(title: "Haptic panel",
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
        SettingsCard(title: "Scroll wheel",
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
        SettingsCard(title: "Scrolling", note: "Scroll speed applies to both mice.") {
            speedSlider(title: "Scroll speed", position: panel.scroll.speed, commit: pointer.setScrollSpeed)
            if let thumb = panel.thumbWheelSpeed {
                // Its right end is the mouse's own speed: the agent can't go faster.
                speedSlider(title: "Thumb wheel speed", position: thumb, normal: 100,
                            multiplier: thumbWheelMultiplier, commit: pointer.setThumbWheelSpeed)
            }
            SwitchRow(title: "Reverse scroll direction", isOn: Binding {
                panel.scroll.inverted
            } set: { pointer.setScrollInverted($0) }, isWorking: pointer.isWorking)
            if let high = panel.scroll.highResolution {
                SwitchRow(title: "High-resolution scrolling", isOn: Binding {
                    high
                } set: { pointer.setHighResolutionScroll($0) }, isWorking: pointer.isWorking)
                .disabled(!panel.online)
            }
            SwitchRow(title: "Smooth scrolling", isOn: Binding {
                panel.scroll.smooth
            } set: { pointer.setSmoothScroll($0) }, isWorking: pointer.isWorking)
        }
    }

    /// A 0–100 slider labelled as a multiple of normal speed. Normal sits at
    /// `normal` (the middle unless given), where Reset puts it back.
    private func speedSlider(title: String, position: Float, normal: Float = 50,
                             multiplier: @escaping (Float) -> Float = speedMultiplier,
                             commit: @escaping (Float) -> Void) -> some View {
        SettingSlider(
            title: title,
            value: Double(position),
            range: 0...100,
            step: 1,
            format: { String(format: "%.1f×", multiplier(Float($0))) },
            commit: { commit(Float($0)) },
            reset: abs(position - normal) < 0.5 ? nil : { commit(normal) })
    }
}

/// The scroll settings one app has of its own, in effect while it's in front.
private struct AppScrollCard: View {
    let app: String
    let model: AppScrollModel

    /// Where a new speed of its own starts: normal, in the slider's middle.
    private static let normalSpeed: Float = 50

    var body: some View {
        let scroll = model.scroll(for: app)
        SettingsCard(title: "Scrolling in \(AppInfo.name(app))",
                     note: "In effect while the app is in front and MXBar is running. The cards below stay the same for all apps.") {
            row("Scroll speed", value: scroll.speed == nil ? nil : true,
                choices: [(true, "Custom")]) { custom in
                change { $0.speed = custom == nil ? nil : Self.normalSpeed }
            }
            if let speed = scroll.speed {
                SliderRow(title: "Speed", value: Double(speed), range: 0...100, isWorking: false,
                          format: { String(format: "%.1f×", speedMultiplier(position: Float($0))) },
                          commit: { speed in change { $0.speed = Float(speed) } })
            }
            row("Smooth scrolling", value: scroll.smooth,
                choices: [(true, "On"), (false, "Off")]) { smooth in
                change { $0.smooth = smooth }
            }
            row("Wheel mode", value: scroll.wheel,
                choices: [(.ratchet, "Ratchet"), (.smartShift, "SmartShift"), (.freeSpin, "Free spin")]) { wheel in
                change { $0.wheel = wheel }
            }
        }
    }

    /// A setting's choices, headed by the one that leaves it alone.
    private func row<Value: Hashable>(_ title: String, value: Value?, choices: [(Value, String)],
                                      set: @escaping (Value?) -> Void) -> some View {
        SettingRow(title: title) {
            Picker(title, selection: Binding { value } set: { set($0) }) {
                Text("Same as All Apps").tag(Value?.none)
                Divider()
                ForEach(choices, id: \.0) { choice in
                    Text(choice.1).tag(Value?.some(choice.0))
                }
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    private func change(_ edit: (inout AppScroll) -> Void) {
        var scroll = model.scroll(for: app)
        edit(&scroll)
        model.set(scroll, for: app)
    }
}

private struct SmartShiftRows: View {
    @Environment(PointerModel.self) private var pointer
    let setting: SmartShiftSetting
    @State private var modeWrite = PendingWrite()

    var body: some View {
        SettingRow(title: "Wheel mode") {
            HStack(spacing: 6) {
                modeWrite.spinner(isWorking: pointer.isWorking)
                Picker("Wheel mode", selection: Binding {
                    setting.ratchet
                } set: { ratchet in
                    modeWrite.begin()
                    write { $0.ratchet = ratchet }
                }) {
                    Text("Ratchet").tag(true)
                    Text("Free spin").tag(false)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
        }
        .onChange(of: pointer.isWorking) { _, working in modeWrite.update(isWorking: working) }
        if setting.ratchet {
            SwitchRow(title: "SmartShift", isOn: Binding {
                setting.smart
            } set: { smart in
                write { $0.smart = smart }
            }, isWorking: pointer.isWorking)
            SettingSlider(
                title: "Free spin above",
                value: Double(setting.threshold),
                range: Double(setting.thresholdMin)...Double(setting.thresholdMax),
                step: 1,
                format: { String(format: "%.1f turns/s", $0 / 4) },
                commit: { threshold in
                    write { $0.threshold = UInt8(threshold.rounded()) }
                },
                reset: setting.threshold == setting.thresholdDefault ? nil : {
                    write { $0.threshold = setting.thresholdDefault }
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
        SettingsCard(title: "Horizontal scrolling",
                     note: "Hold the button and turn the wheel to scroll left and right. A press without scrolling still goes back or forward.") {
            SwitchRow(title: "Hold Back to scroll sideways", isOn: Binding {
                hold.back
            } set: { pointer.setWheelHold(.back, on: $0) }, isWorking: pointer.isWorking)
            SwitchRow(title: "Hold Forward to scroll sideways", isOn: Binding {
                hold.forward
            } set: { pointer.setWheelHold(.forward, on: $0) }, isWorking: pointer.isWorking)
        }
    }
}

// MARK: Rows

/// A slider that writes when let go, with a spinner until the mouse's answer
/// arrives and an optional Reset button beside the value.
private struct SettingSlider: View {
    @Environment(PointerModel.self) private var pointer
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String
    let commit: (Double) -> Void
    var reset: (() -> Void)?

    var body: some View {
        SliderRow(title: title, value: value, range: range, step: step,
                  isWorking: pointer.isWorking, showsProgress: true,
                  format: format, commit: commit) {
            if let reset {
                Button("Reset", action: reset)
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .help("Go back to the default")
                    .accessibilityLabel("Reset \(title)")
            }
        }
    }
}

extension UInt16 {
    /// A report rate in hertz, as Logi Options+ writes it.
    var reportRateLabel: String {
        self >= 1000 && self % 1000 == 0 ? "\(self / 1000) kHz" : "\(self) Hz"
    }
}
