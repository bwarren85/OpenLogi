import SwiftUI

/// The MX Brio's page: live preview, profiles, and the camera's controls
/// grouped as Framing, Exposure, Colour and Focus.
struct CameraPanelView: View {
    @Environment(CameraModel.self) private var camera

    /// Below this width the two columns stack into one.
    private static let twoColumnWidth: CGFloat = 860

    var body: some View {
        GeometryReader { geometry in
            if geometry.size.width >= Self.twoColumnWidth {
                HStack(alignment: .top, spacing: 0) {
                    Form { lookColumn }
                    Form { adjustColumn }
                }
            } else {
                Form {
                    lookColumn
                    adjustColumn
                }
            }
        }
        .formStyle(.grouped)
    }

    /// What the camera sees and how it's framed.
    @ViewBuilder private var lookColumn: some View {
        if let problem = camera.problem {
            ProblemRow(message: problem, dismiss: camera.dismissProblem)
        }
        PreviewSection()
        if let panel = camera.panel {
            ProfileSection(panel: panel)
            FramingSection(panel: panel)
        }
    }

    /// The picture's exposure, colour and focus.
    @ViewBuilder private var adjustColumn: some View {
        if let panel = camera.panel {
            ExposureSection(panel: panel)
            ColourSection(panel: panel)
            FocusSection(panel: panel)
        } else {
            Section {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Reading the camera…").foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct ProblemRow: View {
    let message: String
    let dismiss: () -> Void

    var body: some View {
        Section {
            HStack(alignment: .firstTextBaseline) {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                Spacer()
                Button("Dismiss", action: dismiss)
            }
        }
    }
}

// MARK: Preview

private struct PreviewSection: View {
    @Environment(CameraModel.self) private var camera
    @Environment(CameraPreview.self) private var preview
    @Environment(FloatingPreview.self) private var floating

    var body: some View {
        @Bindable var preview = preview
        Section {
            LivePreview()
                .aspectRatio(aspectRatio, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 6))
                .listRowInsets(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
            Picker("Resolution", selection: sizeSelection) {
                ForEach(sizes, id: \.self) { size in
                    Text(size.label).tag(Optional(size))
                }
            }
            .disabled(preview.modes.isEmpty)
            Picker("Frame rate", selection: rateSelection) {
                ForEach(rates, id: \.self) { fps in
                    Text("\(fps) fps").tag(Optional(fps))
                }
            }
            .disabled(preview.modes.isEmpty)
            LabeledContent("Floating preview") {
                Button(floating.isShown ? "Hide" : "Pop Out") { floating.toggle() }
            }
            Toggle("Mirror preview", isOn: $preview.mirrored)
            Toggle("Show framing grid", isOn: $preview.showsGrid)
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if preview.keptOtherAppsFormat {
                    Text("Another app is using the camera, so the preview kept its resolution. Picking one here changes it in that app too.")
                } else if preview.sharesCamera {
                    Text("This resolution also applies to the other app using the camera.")
                } else {
                    Text("Apps that open the camera while the preview is showing get this resolution too.")
                }
                if let slow = camera.panel?.slowLink {
                    Label("The camera is on a \(slow.speed) link but supports \(slow.capable), so it offers fewer resolutions. Connect it directly or through a faster hub to see them all.",
                          systemImage: "exclamationmark.triangle")
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }

    private var aspectRatio: CGFloat {
        guard let mode = preview.activeMode, mode.height > 0 else { return 16.0 / 9 }
        return CGFloat(mode.width) / CGFloat(mode.height)
    }

    private var active: PreviewMode? { preview.activeMode }

    /// The short list of sizes the camera offers, plus the one it's streaming
    /// at if another app chose something else.
    private var sizes: [FrameSize] {
        var sizes = FrameSize.offered.filter { size in preview.modes.contains { size.matches($0) } }
        if let active, !sizes.contains(where: { $0.matches(active) }) {
            sizes.append(FrameSize(width: active.width, height: active.height))
        }
        return sizes
    }

    /// The short list of rates the current size offers, plus the active one.
    private var rates: [UInt32] {
        guard let active else { return [] }
        var rates = FrameSize.rates.filter { fps in
            preview.modes.contains { $0.width == active.width && $0.height == active.height && $0.fps == fps }
        }
        if !rates.contains(active.fps) { rates.append(active.fps) }
        return rates.sorted()
    }

    private var sizeSelection: Binding<FrameSize?> {
        Binding {
            active.map { FrameSize(width: $0.width, height: $0.height) }
        } set: { size in
            guard let size else { return }
            // Keep the frame rate if the new size has it, else the fastest
            // listed rate it does have.
            let offered = preview.modes.filter(size.matches)
            let fps = active.map(\.fps).flatMap { fps in offered.first { $0.fps == fps }?.fps }
                ?? FrameSize.rates.reversed().first { fps in offered.contains { $0.fps == fps } }
                ?? offered.first?.fps
            guard let fps else { return }
            choose(PreviewMode(width: size.width, height: size.height, fps: fps))
        }
    }

    private var rateSelection: Binding<UInt32?> {
        Binding {
            active?.fps
        } set: { fps in
            guard let fps, let active else { return }
            choose(PreviewMode(width: active.width, height: active.height, fps: fps))
        }
    }

    private func choose(_ mode: PreviewMode) {
        preview.choose(mode)
        camera.setPreviewMode(mode)
    }
}

// MARK: Profiles

private struct ProfileSection: View {
    @Environment(CameraModel.self) private var camera
    let panel: CameraPanel

    @State private var naming: Naming?
    @State private var draftName = ""

    private enum Naming: Identifiable {
        case new
        case rename(String)
        var id: String {
            switch self {
            case .new: "new"
            case .rename(let name): "rename-\(name)"
            }
        }
    }

    var body: some View {
        Section {
            Picker("Profile", selection: selection) {
                if panel.activeProfile == nil {
                    Text("Custom").tag(String?.none)
                }
                ForEach(panel.profiles, id: \.id) { profile in
                    Text(profile.displayName).tag(Optional(profile.id))
                }
            }
            HStack {
                Button("Save as New Profile…") {
                    draftName = ""
                    naming = .new
                }
                if let active = activeCustom {
                    Button("Rename…") {
                        draftName = active
                        naming = .rename(active)
                    }
                    Button("Delete", role: .destructive) { camera.deleteProfile(active) }
                }
                Spacer()
            }
        } footer: {
            Text("Changes made while a saved profile is selected are saved to it. The camera gets the selected profile back whenever it reconnects.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .alert(naming.map(title(for:)) ?? "", isPresented: isNaming, presenting: naming) { mode in
            TextField("Name", text: $draftName)
            Button(mode.id == "new" ? "Save" : "Rename") { finish(mode) }
                .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) {}
        }
    }

    private var activeCustom: String? {
        guard let active = panel.activeProfile,
              panel.profiles.contains(where: { $0.id == active && !$0.builtin }) else { return nil }
        return active
    }

    private var selection: Binding<String?> {
        Binding {
            panel.activeProfile
        } set: { id in
            if let id { camera.applyProfile(id) }
        }
    }

    private var isNaming: Binding<Bool> {
        Binding { naming != nil } set: { if !$0 { naming = nil } }
    }

    private func title(for mode: Naming) -> String {
        switch mode {
        case .new: "Save the camera's current settings as a profile"
        case .rename(let name): "Rename “\(name)”"
        }
    }

    private func finish(_ mode: Naming) {
        switch mode {
        case .new: camera.saveProfile(named: draftName)
        case .rename(let name): camera.renameProfile(name, to: draftName)
        }
    }
}

// MARK: Control groups

private struct FramingSection: View {
    @Environment(CameraModel.self) private var camera
    let panel: CameraPanel

    var body: some View {
        Section("Framing") {
            Picker("Field of view", selection: fov) {
                ForEach([Fov.wide, .medium, .narrow], id: \.self) { fov in
                    Text(fov.label).tag(Optional(fov))
                }
            }
            .pickerStyle(.segmented)
            .disabled(panel.fov == nil)
            ControlRow(panel: panel, control: .zoom)
            ControlRow(panel: panel, control: .pan)
            ControlRow(panel: panel, control: .tilt)
        }
    }

    private var fov: Binding<Fov?> {
        Binding { panel.fov } set: { if let fov = $0 { camera.setFov(fov) } }
    }
}

private struct ExposureSection: View {
    let panel: CameraPanel

    var body: some View {
        Section("Exposure") {
            AutoRow(panel: panel, auto: .exposure)
            ControlRow(panel: panel, control: .exposure, gatedBy: .exposure)
            ControlRow(panel: panel, control: .gain)
            ControlRow(panel: panel, control: .lowLightCompensation)
            ControlRow(panel: panel, control: .powerLineFrequency)
        }
    }
}

private struct ColourSection: View {
    let panel: CameraPanel

    var body: some View {
        Section("Colour") {
            AutoRow(panel: panel, auto: .whiteBalance)
            ControlRow(panel: panel, control: .whiteBalance, gatedBy: .whiteBalance)
            ControlRow(panel: panel, control: .tint)
            ControlRow(panel: panel, control: .brightness)
            ControlRow(panel: panel, control: .contrast)
            ControlRow(panel: panel, control: .saturation)
            ControlRow(panel: panel, control: .sharpness)
        }
    }
}

private struct FocusSection: View {
    let panel: CameraPanel

    var body: some View {
        Section("Focus") {
            AutoRow(panel: panel, auto: .focus)
            ControlRow(panel: panel, control: .focus, gatedBy: .focus)
        }
    }
}

// MARK: Rows

/// An automatic mode's switch, if the camera has that mode.
private struct AutoRow: View {
    @Environment(CameraModel.self) private var camera
    let panel: CameraPanel
    let auto: Auto

    var body: some View {
        if let info = panel.autos.first(where: { $0.auto == auto }) {
            Toggle(auto.label, isOn: Binding {
                info.on
            } set: { camera.setAuto(auto, on: $0) })
        }
    }
}

/// One control, drawn to suit it: a switch for on/off controls, a menu for
/// anti-flicker, otherwise a slider. Hidden when the camera lacks it.
private struct ControlRow: View {
    let panel: CameraPanel
    let control: Control
    var gatedBy: Auto?

    var body: some View {
        if let info = panel.controls.first(where: { $0.control == control }), info.max > info.min {
            let automatic = gatedBy.flatMap { auto in panel.autos.first { $0.auto == auto }?.on } ?? false
            switch control {
            case .lowLightCompensation where info.min == 0 && info.max == 1:
                ControlSwitchRow(info: info)
            case .powerLineFrequency:
                ChoiceRow(info: info)
            default:
                SliderRow(info: info, automatic: automatic)
            }
        }
    }
}

private struct ControlSwitchRow: View {
    @Environment(CameraModel.self) private var camera
    let info: ControlInfo

    var body: some View {
        Toggle(info.control.label, isOn: Binding {
            info.current != 0
        } set: { camera.commit(info.control, $0 ? 1 : 0) })
    }
}

private struct ChoiceRow: View {
    @Environment(CameraModel.self) private var camera
    let info: ControlInfo

    var body: some View {
        Picker(info.control.label, selection: Binding {
            info.current
        } set: { camera.commit(info.control, $0) }) {
            ForEach(values, id: \.self) { value in
                Text(Control.antiFlickerLabel(value)).tag(value)
            }
        }
    }

    private var values: [Int32] {
        info.choices.isEmpty ? Array(info.min...info.max) : info.choices
    }
}

/// A slider that sets the camera live while dragged and saves when let go.
private struct SliderRow: View {
    @Environment(CameraModel.self) private var camera
    let info: ControlInfo
    /// The control's automatic mode is on, so it can't be set by hand.
    let automatic: Bool

    /// The value under the thumb while dragging, and until the camera's
    /// answer to the release arrives.
    @State private var held: Double?
    @State private var editing = false

    var body: some View {
        let value = held ?? Double(info.current)
        LabeledContent {
            HStack(spacing: 10) {
                Slider(value: Binding {
                    value
                } set: { newValue in
                    held = newValue
                    camera.drag(info.control, to: Int32(newValue.rounded()))
                }, in: Double(info.min)...Double(info.max), step: info.control.step) { isEditing in
                    editing = isEditing
                    if !isEditing, let held {
                        camera.commit(info.control, Int32(held.rounded()))
                    }
                }
                .labelsHidden()
                Text(automatic ? "Auto" : info.control.format(Int32(value.rounded()), in: info))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 64, alignment: .trailing)
            }
        } label: {
            Text(info.control.label)
        }
        .disabled(automatic)
        .onChange(of: camera.isWorking) { _, working in
            if !working, !editing { held = nil }
        }
        .accessibilityValue(info.control.format(Int32(value.rounded()), in: info))
    }
}

// MARK: Labels

extension Profile {
    var displayName: String {
        guard builtin else { return id }
        switch id {
        case "default": return "Default"
        case "streaming": return "Streaming"
        case "video_call": return "Video call"
        default: return id
        }
    }
}

extension Fov {
    var label: String {
        switch self {
        case .wide: "90°"
        case .medium: "78°"
        case .narrow: "65°"
        }
    }
}

extension Auto {
    var label: String {
        switch self {
        case .focus: "Autofocus"
        case .exposure: "Auto exposure"
        case .whiteBalance: "Auto white balance"
        }
    }
}

/// A frame size in the resolution picker.
private struct FrameSize: Hashable {
    let width: UInt32
    let height: UInt32

    /// The sizes worth offering; the camera has many smaller ones.
    static let offered = [
        FrameSize(width: 3840, height: 2160),
        FrameSize(width: 2560, height: 1440),
        FrameSize(width: 1920, height: 1080),
        FrameSize(width: 1280, height: 720),
    ]
    /// The frame rates worth offering.
    static let rates: [UInt32] = [24, 30, 60]

    func matches(_ mode: PreviewMode) -> Bool { mode.width == width && mode.height == height }

    var label: String {
        switch (width, height) {
        case (3840, 2160): "4K (3840 × 2160)"
        case (2560, 1440): "1440p (2560 × 1440)"
        case (1920, 1080): "1080p (1920 × 1080)"
        case (1280, 720): "720p (1280 × 720)"
        default: "\(width) × \(height)"
        }
    }
}

extension Control {
    var label: String {
        switch self {
        case .zoom: "Zoom"
        case .pan: "Pan"
        case .tilt: "Tilt"
        case .focus: "Focus"
        case .exposure: "Exposure"
        case .powerLineFrequency: "Anti-flicker"
        case .lowLightCompensation: "Low-light compensation"
        case .brightness: "Brightness"
        case .contrast: "Contrast"
        case .saturation: "Saturation"
        case .sharpness: "Sharpness"
        case .gain: "Gain"
        case .whiteBalance: "Temperature"
        case .tint: "Tint"
        }
    }

    /// Slider step in the control's own units. Pan and tilt move in
    /// arc-seconds, so a step is one degree.
    var step: Double {
        switch self {
        case .pan, .tilt: 3600
        default: 1
        }
    }

    /// The value in units a person reads.
    func format(_ value: Int32, in info: ControlInfo) -> String {
        switch self {
        case .zoom:
            return (Double(value) / 100).formatted(.number.precision(.fractionLength(1))) + "×"
        case .pan, .tilt:
            return (Double(value) / 3600).formatted(.number.precision(.fractionLength(0))) + "°"
        case .exposure:
            // UVC exposure time is in units of 100 µs.
            return (Double(value) / 10).formatted(.number.precision(.fractionLength(1))) + " ms"
        case .whiteBalance:
            return "\(value) K"
        default:
            let span = Double(info.max - info.min)
            let fraction = span > 0 ? Double(value - info.min) / span : 0
            return fraction.formatted(.percent.precision(.fractionLength(0)))
        }
    }

    /// Anti-flicker's UVC values.
    static func antiFlickerLabel(_ value: Int32) -> String {
        switch value {
        case 0: "Off"
        case 1: "50 Hz"
        case 2: "60 Hz"
        case 3: "Auto"
        default: "\(value)"
        }
    }
}
