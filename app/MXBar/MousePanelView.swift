import SwiftUI

/// A mouse's page: the mouse and what each button does on the stage, and its
/// settings in the inspector beside it.
struct MousePanelView: View {
    @Environment(AgentModel.self) private var model
    @Environment(LoginItems.self) private var loginItems
    @Environment(PointerModel.self) private var pointer
    @Environment(ButtonsModel.self) private var buttons
    let id: DeviceID

    var body: some View {
        let page = model.page(of: id)
        let isAway = page == .mouseAway
        // One scaffold for both, so the page stays put as the mouse comes and
        // goes, which it does on every KVM switch.
        StageScaffold(hasPanels: page.hasPanels, tucksPanelsWhenNarrow: page.tucksPanelsWhenNarrow,
                      narrowWidth: page.narrowWidth,
                      deviceNotices: notices(isAway: isAway), dismiss: dismiss) {
        } stage: {
            if isAway {
                AwayMouse(id: id)
            } else {
                MouseStage(appScroll: appScroll)
            }
        } bottomBar: {
        } panels: {
            if !isAway {
                MouseSettings(appScroll: appScroll)
            }
        }
        .onChange(of: isAway, initial: true) { if !isAway { buttons.refresh() } }
    }

    /// Apps' own scrolling, on the mouse that has it.
    private var appScroll: AppScrollModel? { id == .master ? model.appScroll : nil }

    /// While the mouse is away nothing can be read or set, so a failed read
    /// isn't news.
    private func notices(isAway: Bool) -> [WindowNotice] {
        WindowNotice.list(model: model, loginItems: loginItems,
                          refusedChanges: isAway ? [] : [pointer.problem, buttons.problem].compactMap(\.self),
                          mouseIsAsleep: model.mouse(id)?.online == false)
    }

    private func dismiss(_ notice: WindowNotice) {
        if notice.title == pointer.problem {
            pointer.dismissProblem()
        } else {
            buttons.dismissProblem()
        }
    }
}

/// The buttons on the mouse, under whose they are.
struct MouseStage: View {
    @Environment(ButtonsModel.self) private var buttons
    /// Apps' own scrolling, on the mouse that has it.
    let appScroll: AppScrollModel?

    var body: some View {
        VStack(spacing: 12) {
            // Above the map and always there, so the profile can be changed
            // while one is being read, or couldn't be.
            ButtonsHeading(appScroll: appScroll)
                .clearOfPanels()
            Group {
                if let panel = buttons.shownPanel {
                    ButtonMap(panel: panel)
                } else if buttons.isWorking {
                    ProgressView()
                        .accessibilityLabel("Reading the buttons")
                        .clearOfPanels()
                } else {
                    Button("Try Again") { buttons.refresh() }
                        .clearOfPanels()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let panel = buttons.shownPanel {
                Text(panel.hint(app: buttons.app.map { EditingName.short(AppInfo.name($0)) },
                                hasPicture: !buttons.artUnavailable))
                    // At full strength: it's small, and in the light
                    // appearance secondary falls short over the stage.
                    .font(.callout)
                    .lineLimit(3)
                    .multilineTextAlignment(.center)
                    .clearOfPanels()
            }
        }
    }
}

/// A mouse's settings, in one inspector: the open app's own first, then the
/// ones every app shares, under a heading that says so.
struct MouseSettings: View {
    @Environment(PointerModel.self) private var pointer
    @Environment(ButtonsModel.self) private var buttons
    /// Apps' own scrolling, on the mouse that has it.
    let appScroll: AppScrollModel?

    var body: some View {
        if let app = buttons.app, let appScroll {
            AppScrollGroup(app: app, model: appScroll)
                .id(app)
        }
        if let panel = pointer.panel {
            AllAppsGroup(panel: panel)
        } else if pointer.isWorking {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Reading the mouse…")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

/// What the map under it is, and whose buttons it shows and changes.
private struct ButtonsHeading: View {
    let appScroll: AppScrollModel?

    var body: some View {
        // Settings over a narrow stage leave 296 pt, and an app's name can
        // take most of that: the menu stays whole, and what's beside it
        // gives way.
        ViewThatFits(in: .horizontal) {
            row(showsHeading: true, showsWord: true)
            row(showsHeading: true, showsWord: false)
            row(showsHeading: false, showsWord: false)
        }
    }

    private func row(showsHeading: Bool, showsWord: Bool) -> some View {
        HStack(spacing: 8) {
            if showsHeading {
                Text("Buttons")
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: showsHeading ? 12 : 0)
            if showsWord {
                Text("Editing")
                    .font(.callout)
                    .lineLimit(1)
                    // The menu says it.
                    .accessibilityHidden(true)
            }
            EditingMenu(appScroll: appScroll)
        }
    }
}

/// A mouse MXBar can't find: its render, dimmed, and what to do about it.
private struct AwayMouse: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID

    var body: some View {
        VStack(spacing: 24) {
            Group {
                if let image = model.images?[id] {
                    DeviceRender(image: image)
                        .frame(maxHeight: 360)
                } else {
                    Image(systemName: id.systemImage)
                        .resizable()
                        .scaledToFit()
                        .fontWeight(.ultraLight)
                        .frame(maxHeight: 160)
                        .accessibilityHidden(true)
                }
            }
            .opacity(0.4)
            Text(model.status(of: id))
                .font(.title3)
        }
    }
}

/// What can be set on a mouse whichever app is in front. The pointer's speed
/// leads, always in reach; the rest opens from its title, and says what it's
/// set to while closed. Settings a mouse doesn't have are left out, and so is
/// a group with none.
private struct AllAppsGroup: View {
    let panel: PointerPanel
    @AppStorage("mouse.showsScrolling") private var showsScrolling = false
    @AppStorage("mouse.showsWheel") private var showsWheel = false
    @AppStorage("mouse.showsAdvanced") private var showsAdvanced = false

    var body: some View {
        SettingsGroup(title: "All Apps") {
            PointerRows(panel: panel)
            SettingsDisclosure(title: "Scrolling", summary: panel.scrollingSummary(),
                               // Only worth saying of both while the app shows both.
                               note: panel.scrollingNote(forBothMice: DeviceID.shown.contains(.anywhere)),
                               isExpanded: $showsScrolling) {
                ScrollingRows(panel: panel)
            }
            if let title = panel.wheelTitle {
                SettingsDisclosure(title: title, summary: panel.wheelSummary, isExpanded: $showsWheel) {
                    WheelAndPanelRows(panel: panel)
                }
            }
            if panel.hasAdvanced {
                SettingsDisclosure(title: "Advanced", isExpanded: $showsAdvanced) {
                    AdvancedRows(panel: panel)
                }
            }
        }
    }
}

// MARK: Pointer

private struct PointerRows: View {
    @Environment(PointerModel.self) private var pointer
    let panel: PointerPanel

    var body: some View {
        if let dpi = panel.dpi {
            let steps = SliderSteps(range: Double(dpi.min)...Double(dpi.max), step: Double(max(dpi.step, 1)))
            SettingSlider(
                title: "Tracking speed",
                value: Double(dpi.current),
                range: steps.range,
                step: steps.step,
                format: { "\(Int($0)) DPI" },
                commit: { pointer.setDpi(UInt16($0)) },
                typed: { steps.typed($0, unit: "DPI") })
            .disabled(!panel.online)
            DpiPresetsRow(dpi: dpi)
                .disabled(!panel.online)
        } else if let speed = panel.pointerSpeed {
            // The DPI is the pointer's speed on a mouse that has one.
            SettingSlider(
                title: "Pointer speed",
                value: Double(speed),
                range: 0...100,
                step: 1,
                format: { "\(Int($0.rounded()))%" },
                commit: { pointer.setPointerSpeed(Float($0)) })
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
        // Beside the name, or under it when there are too many for that.
        ViewThatFits(in: .horizontal) {
            SettingRow(title: "Presets") { chips }
            VStack(alignment: .leading, spacing: 6) {
                Text("Presets")
                chips
            }
        }
    }

    private var chips: some View {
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
                .accessibilityLabel("\(String(preset)) DPI")
                .accessibilityAction(named: "Remove Preset") {
                    pointer.setDpiPresets(dpi.presets.filter { $0 != preset })
                }
            }
            if !dpi.presets.contains(dpi.current), dpi.presets.count < Self.limit {
                Button {
                    pointer.setDpiPresets(dpi.presets + [dpi.current])
                } label: {
                    Label("Add \(String(dpi.current))", systemImage: "plus")
                }
                .panelTextButton()
                .help("Save the current DPI as a preset")
                .accessibilityLabel("Add \(String(dpi.current)) DPI as a preset")
            }
        }
    }
}

// MARK: Scrolling

/// How scrolling feels on this Mac.
private struct ScrollingRows: View {
    @Environment(PointerModel.self) private var pointer
    let panel: PointerPanel

    var body: some View {
        speedSlider(title: "Scroll speed", position: panel.scroll.speed, commit: pointer.setScrollSpeed)
        if let thumb = panel.thumbWheelSpeed {
            // Its right end is the mouse's own speed: the agent can't go faster.
            speedSlider(title: "Thumb wheel speed", position: thumb, normal: 100,
                        multiplier: thumbWheelMultiplier, commit: pointer.setThumbWheelSpeed)
        }
        SwitchRow(title: "Smooth", isOn: Binding {
            panel.scroll.smooth
        } set: { pointer.setSmoothScroll($0) }, isWorking: pointer.isWorking)
        SwitchRow(title: "Reverse direction", isOn: Binding {
            panel.scroll.inverted
        } set: { pointer.setScrollInverted($0) }, isWorking: pointer.isWorking)
        if let hold = panel.wheelHold {
            SwitchRow(title: "Hold Back to scroll sideways", isOn: Binding {
                hold.back
            } set: { pointer.setWheelHold(.back, on: $0) }, isWorking: pointer.isWorking)
            SwitchRow(title: "Hold Forward to scroll sideways", isOn: Binding {
                hold.forward
            } set: { pointer.setWheelHold(.forward, on: $0) }, isWorking: pointer.isWorking)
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
            format: { multiplier(Float($0)).multipleLabel },
            commit: { commit(Float($0)) },
            reset: abs(position - normal) < 0.5 ? nil : { commit(normal) })
    }
}

/// The scroll settings one app has of its own, in effect while it's in front.
private struct AppScrollGroup: View {
    let app: String
    let model: AppScrollModel

    /// Where a new speed of its own starts: normal, in the slider's middle.
    private static let normalSpeed: Float = 50

    var body: some View {
        let scroll = model.scroll(for: app)
        SettingsGroup(title: "Scrolling in \(AppInfo.name(app))",
                      note: "In effect while \(AppInfo.name(app)) is in front and Emmex is running.") {
            row("Scroll speed", value: scroll.speed == nil ? nil : true,
                choices: [(true, "Custom")]) { custom in
                change { $0.speed = custom == nil ? nil : Self.normalSpeed }
            }
            if let speed = scroll.speed {
                SliderRow(title: "Speed", value: Double(speed), range: 0...100, isWorking: false,
                          format: { speedMultiplier(position: Float($0)).multipleLabel },
                          commit: { speed in change { $0.speed = Float(speed) } })
            }
            row("Smooth", value: scroll.smooth,
                choices: [(true, "On"), (false, "Off")]) { smooth in
                change { $0.smooth = smooth }
            }
            row("Scroll wheel", value: scroll.wheel,
                choices: WheelMode.choices.map { ($0, $0.title) }) { wheel in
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

// MARK: Wheel and panel

/// How the wheel turns and how hard the thumb panel presses, stored on the
/// mouse.
private struct WheelAndPanelRows: View {
    @Environment(PointerModel.self) private var pointer
    let panel: PointerPanel

    var body: some View {
        if let smartshift = panel.smartshift {
            WheelRows(setting: smartshift)
                .disabled(!panel.online)
        }
        if let force = panel.force {
            SettingSlider(
                title: "Thumb panel firmness",
                value: Double(force.current),
                range: Double(force.min)...Double(force.max),
                step: 1,
                format: { describe($0, of: force) },
                commit: { pointer.setPressForce(UInt16($0.rounded())) },
                reset: force.current == force.default ? nil : { pointer.setPressForce(force.default) })
            .help("How hard you press the thumb panel before it clicks")
            .disabled(!panel.online)
        }
    }

    /// The force as a share of the range between lightest and firmest.
    private func describe(_ value: Double, of force: ForceSetting) -> String {
        let span = Double(force.max) - Double(force.min)
        guard span > 0 else { return "—" }
        if Int(value.rounded()) == Int(force.default) { return "Default" }
        let percent = Int(((value - Double(force.min)) / span * 100).rounded())
        return "\(percent)%"
    }
}

private struct WheelRows: View {
    @Environment(PointerModel.self) private var pointer
    let setting: SmartShiftSetting
    @State private var modeWrite = PendingWrite()

    var body: some View {
        let mode = WheelMode(setting)
        VStack(alignment: .leading, spacing: 6) {
            SettingRow(title: "Scroll wheel") {
                HStack(spacing: 6) {
                    modeWrite.spinner(isWorking: pointer.isWorking)
                    Picker("Scroll wheel", selection: Binding {
                        mode
                    } set: { mode in
                        modeWrite.begin()
                        pointer.setSmartShift(mode.applied(to: setting))
                    }) {
                        ForEach(WheelMode.choices, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityHint(mode.detail)
                }
            }
            Text(mode.detail)
                .font(.callout)
        }
        .onChange(of: pointer.isWorking) { _, working in modeWrite.update(isWorking: working) }
        if mode == .smartShift {
            SettingSlider(
                title: "Flick speed to spin",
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
        }
        if mode != .freeSpin, let torque = setting.torque {
            SettingSlider(
                title: "Click strength",
                value: Double(torque),
                range: 1...100,
                step: 1,
                format: { "\(Int($0.rounded()))%" },
                commit: { force in
                    write { $0.torque = UInt8(force.rounded()) }
                })
        }
    }

    /// Write the current setting with one part changed.
    private func write(_ change: (inout SmartShiftSetting) -> Void) {
        var next = setting
        change(&next)
        pointer.setSmartShift(next)
    }
}

// MARK: Advanced

/// What's set once, if ever.
private struct AdvancedRows: View {
    @Environment(PointerModel.self) private var pointer
    let panel: PointerPanel

    var body: some View {
        if let high = panel.scroll.highResolution {
            SwitchRow(title: "Finer scroll steps", isOn: Binding {
                high
            } set: { pointer.setHighResolutionScroll($0) }, isWorking: pointer.isWorking)
            .disabled(!panel.online)
        }
        if let rate = panel.reportRateChoice {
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
            .disabled(!panel.online)
        }
    }
}

// MARK: Rows

/// A slider that writes when let go, with a spinner if the mouse is slow to
/// answer and an optional Reset button beside the value.
private struct SettingSlider: View {
    @Environment(PointerModel.self) private var pointer
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String
    let commit: (Double) -> Void
    /// Reads a value from text, for one that can be typed.
    var typed: ((String) -> Double?)?
    var reset: (() -> Void)?

    var body: some View {
        SliderRow(title: title, value: value, range: range, step: step,
                  isWorking: pointer.isWorking, showsProgress: true,
                  format: format, commit: commit, typed: typed) {
            if let reset {
                Button("Reset", action: reset)
                    .panelTextButton()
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
