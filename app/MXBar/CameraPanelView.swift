import SwiftUI

/// The MX Brio's page. The preview stays put while the controls scroll, so
/// every change can be seen as it's made: side by side in a wide window,
/// preview on top in a narrow one.
struct CameraPanelView: View {
    @Environment(CameraModel.self) private var camera

    /// Below this page width the controls go under the preview.
    private static let wideWidth: CGFloat = 820
    /// The controls column's width in the side-by-side layout.
    private static let controlsWidth: CGFloat = 380

    @State private var width: CGFloat = 0

    var body: some View {
        Group {
            if width >= Self.wideWidth {
                HStack(alignment: .top, spacing: 16) {
                    stage(maxPreviewHeight: nil)
                        .padding([.leading, .vertical], 24)
                    ScrollView {
                        VStack(spacing: 16) { controls }
                            .padding([.trailing, .vertical], 24)
                    }
                    .frame(width: Self.controlsWidth + 24)
                    .frame(minHeight: 0, maxHeight: .infinity)
                }
            } else {
                VStack(spacing: 0) {
                    stage(maxPreviewHeight: 280)
                        .padding([.horizontal, .top], 24)
                        .padding(.bottom, 12)
                    Divider()
                    ScrollView {
                        VStack(spacing: 16) { controls }
                            .padding(24)
                    }
                    .frame(minHeight: 0, maxHeight: .infinity)
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .toolbar(removing: .title)
    }

    /// The part that doesn't scroll: header, any problem, and the preview.
    private func stage(maxPreviewHeight: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            DeviceHeader(id: .brio, isPresent: true, status: "Connected over USB")
            if let problem = camera.problem {
                ProblemBanner(message: problem, dismiss: camera.dismissProblem)
            }
            PreviewCard(maxPreviewHeight: maxPreviewHeight)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Profile and framing first, for the minute before a call, then the
    /// picture's exposure, colour and focus.
    @ViewBuilder private var controls: some View {
        if let panel = camera.panel {
            ProfileCard(panel: panel)
            FramingCard(panel: panel)
            ExposureCard(panel: panel)
            ColourCard(panel: panel)
            FocusCard(panel: panel)
        } else {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Reading the camera…").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: 14)
        }
    }
}

// MARK: Preview

private struct PreviewCard: View {
    @Environment(CameraModel.self) private var camera
    @Environment(CameraPreview.self) private var preview
    @Environment(FloatingPreview.self) private var floating
    /// The tallest the video may be; `nil` lets it fill the column's width.
    let maxPreviewHeight: CGFloat?

    var body: some View {
        @Bindable var preview = preview
        VStack(alignment: .leading, spacing: 10) {
            LivePreview()
                .aspectRatio(aspectRatio, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 8, style: .continuous))
                .frame(maxHeight: maxPreviewHeight)
                .frame(maxWidth: .infinity)
            HStack(spacing: 8) {
                Picker("Resolution", selection: sizeSelection) {
                    ForEach(sizes, id: \.self) { size in
                        Text(size.label).tag(Optional(size))
                    }
                }
                .labelsHidden()
                .fixedSize()
                .help("Resolution")
                Picker("Frame rate", selection: rateSelection) {
                    ForEach(rates, id: \.self) { fps in
                        Text("\(fps) fps").tag(Optional(fps))
                    }
                }
                .labelsHidden()
                .fixedSize()
                .help("Frame rate")
                Spacer(minLength: 8)
                Toggle(isOn: $preview.mirrored) {
                    Label("Mirror", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                }
                .help("Mirror the preview")
                Toggle(isOn: $preview.showsGrid) {
                    Label("Grid", systemImage: "grid")
                }
                .help("Show a framing grid")
                Button {
                    floating.toggle()
                } label: {
                    Label(floating.isShown ? "Hide Floating Preview" : "Pop Out", systemImage: floating.isShown ? "pip.exit" : "pip.enter")
                }
                .help(floating.isShown ? "Hide the floating preview" : "Show the preview in a floating window")
            }
            .toggleStyle(.button)
            .labelStyle(.iconOnly)
            .disabled(preview.modes.isEmpty)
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 10)
    }

    private var active: PreviewMode? { preview.activeMode }

    private var aspectRatio: CGFloat {
        guard let active, active.height > 0 else { return 16.0 / 9 }
        return CGFloat(active.width) / CGFloat(active.height)
    }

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

private struct ProfileCard: View {
    @Environment(CameraModel.self) private var camera
    let panel: CameraPanel

    @State private var naming: Naming?
    @State private var draftName = ""

    private enum Naming {
        case new
        case rename(String)

        var title: String {
            switch self {
            case .new: "Save the camera's current settings as a profile"
            case .rename(let name): "Rename “\(name)”"
            }
        }

        var confirmLabel: String {
            switch self {
            case .new: "Save"
            case .rename: "Rename"
            }
        }
    }

    var body: some View {
        SettingsCard(title: "Profile", systemImage: "person.crop.square",
                     note: "Changes made while a saved profile is selected are saved to it. The camera gets the selected profile back whenever it reconnects.") {
            FlowLayout(spacing: 6) {
                if panel.activeProfile == nil {
                    Chip(title: "Custom", isSelected: true) {}
                        .allowsHitTesting(false)
                }
                ForEach(panel.profiles, id: \.id) { profile in
                    Chip(title: profile.displayName, isSelected: panel.activeProfile == profile.id) {
                        camera.applyProfile(profile.id)
                    }
                }
            }
            HStack(spacing: 8) {
                Button("Save as New…") {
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
            }
            .controlSize(.small)
        }
        .alert(naming?.title ?? "", isPresented: isNaming, presenting: naming) { mode in
            TextField("Name", text: $draftName)
            Button(mode.confirmLabel) { finish(mode) }
                .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) {}
        }
    }

    private var activeCustom: String? {
        guard let active = panel.activeProfile,
              panel.profiles.contains(where: { $0.id == active && !$0.builtin }) else { return nil }
        return active
    }

    private var isNaming: Binding<Bool> {
        Binding { naming != nil } set: { if !$0 { naming = nil } }
    }

    private func finish(_ mode: Naming) {
        switch mode {
        case .new: camera.saveProfile(named: draftName)
        case .rename(let name): camera.renameProfile(name, to: draftName)
        }
    }
}

// MARK: Control groups

private struct FramingCard: View {
    @Environment(CameraModel.self) private var camera
    @Environment(CameraPreview.self) private var preview
    let panel: CameraPanel

    var body: some View {
        SettingsCard(title: "Framing", systemImage: "viewfinder", note: note) {
            SettingRow(title: "Field of view") {
                FovPicker(camera: camera, panel: panel)
                    .fixedSize()
            }
            ControlRow(panel: panel, control: .zoom)
            ControlRow(panel: panel, control: .pan)
            ControlRow(panel: panel, control: .tilt)
        }
    }

    /// The camera crops its sensor for 78° and 65° and can't keep that
    /// smooth at 4K (docs/brio-xu.md), so say so while both are chosen.
    private var note: String? {
        guard let fov = panel.fov, fov != .wide,
              let mode = preview.activeMode, mode.width >= 3840 else { return nil }
        return "At 4K the camera can't keep \(fov.label) smooth, so the picture may stutter. Use 1440p or lower for a narrower view."
    }
}

/// The three field-of-view presets as segments, resting until the camera
/// reports which one it's using. Shared with the menu bar panel.
struct FovPicker: View {
    let camera: CameraModel
    let panel: CameraPanel

    var body: some View {
        Picker("Field of view", selection: Binding {
            panel.fov
        } set: { if let fov = $0 { camera.setFov(fov) } }) {
            ForEach([Fov.wide, .medium, .narrow], id: \.self) { fov in
                Text(fov.label).tag(Optional(fov))
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .disabled(panel.fov == nil)
    }
}

private struct ExposureCard: View {
    let panel: CameraPanel

    var body: some View {
        SettingsCard(title: "Exposure", systemImage: "sun.max") {
            ControlRow(panel: panel, control: .exposure, auto: .exposure)
            ControlRow(panel: panel, control: .gain)
            ControlRow(panel: panel, control: .lowLightCompensation)
            ControlRow(panel: panel, control: .powerLineFrequency)
        }
    }
}

private struct ColourCard: View {
    let panel: CameraPanel

    var body: some View {
        SettingsCard(title: "Colour", systemImage: "paintpalette") {
            ControlRow(panel: panel, control: .whiteBalance, auto: .whiteBalance)
            ControlRow(panel: panel, control: .tint)
            ControlRow(panel: panel, control: .brightness)
            ControlRow(panel: panel, control: .contrast)
            ControlRow(panel: panel, control: .saturation)
            ControlRow(panel: panel, control: .sharpness)
        }
    }
}

private struct FocusCard: View {
    let panel: CameraPanel

    var body: some View {
        SettingsCard(title: "Focus", systemImage: "scope") {
            ControlRow(panel: panel, control: .focus, auto: .focus)
        }
    }
}

// MARK: Rows

/// One control, drawn to suit it: a switch for on/off controls, a menu for
/// anti-flicker, otherwise a slider with its automatic mode beside it. Hidden
/// when the camera lacks it.
private struct ControlRow: View {
    @Environment(CameraModel.self) private var camera
    let panel: CameraPanel
    let control: Control
    var auto: Auto?

    var body: some View {
        let autoInfo = auto.flatMap { auto in panel.autos.first { $0.auto == auto } }
        if let info = panel.controls.first(where: { $0.control == control }), info.max > info.min {
            switch control {
            case .lowLightCompensation where info.min == 0 && info.max == 1:
                SwitchRow(title: control.label, isOn: Binding {
                    info.current != 0
                } set: { camera.commit(control, $0 ? 1 : 0) })
            case .powerLineFrequency:
                ChoiceRow(info: info)
            default:
                ControlSlider(info: info, auto: autoInfo)
            }
        } else if let autoInfo {
            SwitchRow(title: autoInfo.auto.label, isOn: Binding {
                autoInfo.on
            } set: { camera.setAuto(autoInfo.auto, on: $0) })
        }
    }
}

private struct ChoiceRow: View {
    @Environment(CameraModel.self) private var camera
    let info: ControlInfo

    var body: some View {
        SettingRow(title: info.control.label) {
            Picker(info.control.label, selection: Binding {
                info.current
            } set: { camera.commit(info.control, $0) }) {
                ForEach(values, id: \.self) { value in
                    Text(Control.antiFlickerLabel(value)).tag(value)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    private var values: [Int32] {
        info.choices.isEmpty ? Array(info.min...info.max) : info.choices
    }
}

/// A slider that sets the camera live while dragged and saves when let go.
/// With an automatic mode, an Auto button sits beside the value and the
/// slider rests while it's on.
private struct ControlSlider: View {
    @Environment(CameraModel.self) private var camera
    let info: ControlInfo
    let auto: AutoInfo?

    var body: some View {
        let automatic = auto?.on == true
        SliderRow(title: info.control.label,
                  value: Double(info.current),
                  range: Double(info.min)...Double(info.max),
                  step: info.control.step,
                  isWorking: camera.isWorking,
                  showsValue: !automatic,
                  isAdjustable: !automatic,
                  format: { info.control.format(Int32($0.rounded()), in: info) },
                  drag: { camera.drag(info.control, to: Int32($0.rounded())) },
                  commit: { camera.commit(info.control, Int32($0.rounded())) },
                  afterValue: {
                      if let auto {
                          Toggle("Auto", isOn: Binding {
                              auto.on
                          } set: { camera.setAuto(auto.auto, on: $0) })
                          .toggleStyle(.button)
                          .controlSize(.small)
                          .help(auto.auto.label)
                      }
                  })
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
