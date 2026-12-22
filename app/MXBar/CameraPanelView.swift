import SwiftUI

/// The MX Brio's page. The preview stays put while the controls scroll, so
/// every change can be seen as it's made: side by side in a wide window,
/// preview on top in a narrow one. Without the camera, a notice stands in for
/// the preview and only the light's settings are left.
struct CameraPanelView: View {
    @Environment(CameraModel.self) private var cameraModel: CameraModel?
    @Environment(AgentModel.self) private var model

    /// `nil` while the Brio isn't connected.
    private var camera: CameraModel? { model.page(of: .brio) == .camera ? cameraModel : nil }

    /// Below this page width the controls go under the preview.
    private static let wideWidth: CGFloat = 820
    /// The controls column's width in the side-by-side layout.
    private static let controlsWidth: CGFloat = 380

    @State private var width: CGFloat = 0

    var body: some View {
        Group {
            // Nothing until the page is measured, so the first layout is the
            // right one.
            if width == 0 {
                Color.clear
            } else {
                page(wide: width >= Self.wideWidth)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .toolbar(removing: .title)
    }

    /// One container whose layout changes with the width, so the preview keeps
    /// its identity, and the camera keeps running, when the window is resized.
    private func page(wide: Bool) -> some View {
        let layout = wide
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 16))
            : AnyLayout(VStackLayout(spacing: 0))
        return layout {
            stage(maxPreviewHeight: wide ? nil : 280)
                .padding([.leading, .top], 24)
                .padding(.trailing, wide ? 0 : 24)
                .padding(.bottom, wide ? 24 : 12)
            if !wide {
                Divider()
            }
            ScrollView {
                VStack(spacing: 16) { controls }
                    .padding([.trailing, .vertical], 24)
                    .padding(.leading, wide ? 0 : 24)
            }
            .frame(width: wide ? Self.controlsWidth + 24 : nil)
            .frame(minHeight: 0, maxHeight: .infinity)
        }
    }

    /// The part that doesn't scroll: header, any problem, and the preview.
    private func stage(maxPreviewHeight: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if let camera {
                DeviceHeader(id: .brio, isPresent: true,
                             status: model.brioLiveLabel ?? "Connected over USB",
                             isLive: model.brioLiveLabel != nil)
                if let problem = camera.problem {
                    ProblemBanner(message: problem, dismiss: camera.dismissProblem)
                }
                PreviewCard(maxPreviewHeight: maxPreviewHeight)
            } else {
                // Until the first scan finishes, it may well be connected.
                let isChecking = model.brio == nil
                DeviceHeader(id: .brio, isPresent: false, status: isChecking ? "Checking…" : "Not connected")
                if !isChecking {
                    NoticeCard(title: "The camera isn't connected",
                               message: "Plug it in over USB to see its picture and controls. The light can be set up without it.",
                               systemImage: DeviceID.brio.systemImage)
                }
            }
        }
        // The notice is short, so above the controls it takes only its height.
        .frame(maxWidth: .infinity, maxHeight: camera == nil && maxPreviewHeight != nil ? nil : .infinity,
               alignment: .topLeading)
    }

    /// Profile and framing first, for the minute before a call, then the light
    /// on the picture, and its exposure, colour and focus.
    @ViewBuilder private var controls: some View {
        if let panel = camera?.panel {
            ProfileCard(panel: panel)
            FramingCard(panel: panel)
        } else if camera != nil {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Reading the camera…").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: 14)
        }
        // Outside, so it doesn't wait for the camera.
        LightingCard()
        if let panel = camera?.panel {
            ExposureCard(panel: panel)
            ColourCard(panel: panel)
            FocusCard(panel: panel)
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
                .modifier(FramingGestures())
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
                // A pick made while the preview restarts would replace the
                // one being applied.
                .disabled(preview.status == .starting)
                Picker("Frame rate", selection: rateSelection) {
                    ForEach(rates, id: \.self) { fps in
                        Text("\(fps) fps").tag(Optional(fps))
                    }
                }
                .labelsHidden()
                .fixedSize()
                .help("Frame rate")
                // A pick made while the preview restarts would replace the
                // one being applied.
                .disabled(preview.status == .starting)
                Spacer(minLength: 8)
                Toggle(isOn: $preview.mirrored) {
                    Label("Mirror", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                }
                .help("Mirror the preview")
                Toggle(isOn: $preview.showsGrid) {
                    Label("Grid", systemImage: "squareshape.split.3x3")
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

// MARK: Manual framing

/// Manual framing on the preview: drag to pan and tilt, pinch or scroll the
/// wheel to zoom, double-click to reset. Values go to the camera live and are
/// saved when the gesture ends, as the sliders do. The Brio's pan and tilt
/// are digital, so a drag only moves the picture once zoomed in.
private struct FramingGestures: ViewModifier {
    @Environment(CameraModel.self) private var camera
    @Environment(CameraPreview.self) private var preview

    @State private var width: CGFloat = 0
    @State private var dragStart: (pan: Int32, tilt: Int32)?
    @State private var pinchStart: Int32?
    @State private var showsZoomHint = false
    @State private var scroll = ScrollZoom()
    /// What the gesture last sent each control, to save when it ends.
    @State private var sent: [Control: Int32] = [:]

    func body(content: Content) -> some View {
        content
            .contentShape(.rect)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .gesture(drag)
            .simultaneousGesture(pinch)
            .onTapGesture(count: 2, perform: reset)
            .onHover { scroll.hovering = $0 }
            .onAppear { scroll.start { zoom(byScrolling: $0) } }
            .onDisappear { scroll.stop() }
            .pointerStyle(isZoomed ? (dragStart == nil ? .grabIdle : .grabActive) : nil)
            .overlay(alignment: .bottom) {
                if showsZoomHint {
                    Text("Zoom in first to move the picture")
                        .font(.callout)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.regularMaterial, in: .capsule)
                        .padding(10)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: showsZoomHint)
            .accessibilityHint("Drag to move the picture, pinch to zoom, double-click to reset. The Framing controls do the same.")
    }

    private func info(_ control: Control) -> ControlInfo? {
        camera.panel?.adjustable(control)
    }

    private var isZoomed: Bool { camera.panel?.isZoomed == true }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                guard let pan = info(.pan), let tilt = info(.tilt), let zoom = info(.zoom),
                      width > 0 else { return }
                guard zoom.current > zoom.min else {
                    showsZoomHint = true
                    return
                }
                let start = dragStart ?? (pan.current, tilt.current)
                dragStart = start
                // Arc-seconds per point: how many pan degrees span the visible
                // width, over the preview's width. Dragging moves the picture
                // with the pointer, so the camera turns the other way.
                let span = (panel?.fov ?? .wide).panDegreesAcross * 100 / Double(zoom.current)
                let perPoint = span / Double(width) * 3600
                let across = preview.mirrored ? value.translation.width : -value.translation.width
                send(.pan, clampToStep(Double(start.pan) + across * perPoint, pan))
                send(.tilt, clampToStep(Double(start.tilt) + value.translation.height * perPoint, tilt))
            }
            .onEnded { _ in
                showsZoomHint = false
                guard dragStart != nil else { return }
                dragStart = nil
                save(.pan)
                save(.tilt)
            }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                guard let zoom = info(.zoom) else { return }
                let start = pinchStart ?? zoom.current
                pinchStart = start
                send(.zoom, clamp(Double(start) * value.magnification, zoom))
            }
            .onEnded { _ in
                guard pinchStart != nil else { return }
                pinchStart = nil
                save(.zoom)
            }
    }

    /// One scroll-wheel event over the preview: wheel away from you zooms in.
    private func zoom(byScrolling event: NSEvent) {
        guard let zoom = info(.zoom) else { return }
        let base = scroll.zoom ?? zoom.current
        // Undo natural scrolling so the wheel's direction always means the same.
        let delta = event.isDirectionInvertedFromDevice ? -event.scrollingDeltaY : event.scrollingDeltaY
        let rate = event.hasPreciseScrollingDeltas ? 0.004 : 0.06
        let next = clamp(Double(base) * exp(delta * rate), zoom)
        scroll.zoom = next
        camera.drag(.zoom, to: next)
        scroll.commitSoon { [camera] in
            camera.commit(.zoom, next)
        }
    }

    private func reset() {
        showsZoomHint = false
        camera.resetFraming()
    }

    private var panel: CameraPanel? { camera.panel }

    /// Set a control live while the gesture runs.
    private func send(_ control: Control, _ value: Int32) {
        sent[control] = value
        camera.drag(control, to: value)
    }

    /// Save the value the gesture last sent, when it sent one.
    private func save(_ control: Control) {
        guard let value = sent.removeValue(forKey: control) else { return }
        camera.commit(control, value)
    }

    private func clamp(_ value: Double, _ info: ControlInfo) -> Int32 {
        Int32(min(Double(info.max), max(Double(info.min), value.rounded())))
    }

    /// Clamp a pan or tilt value and round it to whole degrees: the Brio
    /// keeps finer values but only moves its crop a degree at a time
    /// (docs/brio-xu.md), so anything finer is a write that changes nothing.
    private func clampToStep(_ value: Double, _ info: ControlInfo) -> Int32 {
        clamp((value / 3600).rounded() * 3600, info)
    }
}

/// Scroll-wheel zoom over the preview. SwiftUI has no scroll-wheel gesture on
/// the Mac, so a local event monitor takes wheel events while the pointer is
/// over the preview, and saves the zoom once the wheel rests.
@MainActor
private final class ScrollZoom {
    var hovering = false
    /// The zoom last sent while scrolling, until it's saved.
    var zoom: Int32?
    private var monitor: Any?
    private var commit: Task<Void, Never>?

    func start(_ handle: @escaping (NSEvent) -> Void) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, self.hovering, event.scrollingDeltaY != 0 else { return event }
            handle(event)
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        commit?.cancel()
    }

    func commitSoon(_ save: @escaping @MainActor () -> Void) {
        commit?.cancel()
        commit = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.zoom = nil
            save()
        }
    }
}

extension CameraPanel {
    /// `control`'s state, if the camera has it and its range leaves anything
    /// to adjust.
    func adjustable(_ control: Control) -> ControlInfo? {
        controls.first { $0.control == control && $0.max > $0.min }
    }

    /// The picture is cropped, so pan and tilt have somewhere to move it.
    var isZoomed: Bool {
        guard let zoom = adjustable(.zoom) else { return false }
        return zoom.current > zoom.min
    }
}

extension Fov {
    /// How many degrees of the camera's pan span the picture's width at 1×
    /// zoom. Measured at 90°: at 4× one pan degree moves the picture about 7%
    /// of its width (docs/brio-xu.md). The narrower presets are scaled by
    /// their angle, which is an estimate.
    var panDegreesAcross: Double {
        switch self {
        case .wide: 57
        case .medium: 49
        case .narrow: 40
        }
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
        SettingsCard(title: "Profile",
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
        SettingsCard(title: "Framing", note: note) {
            SettingRow(title: "Field of view") {
                FovPicker(camera: camera, panel: panel)
                    .fixedSize()
            }
            ControlRow(panel: panel, control: .zoom)
            // The Brio's pan and tilt are digital: they only move the picture
            // once zoomed in.
            ControlRow(panel: panel, control: .pan)
                .disabled(!panel.isZoomed)
            ControlRow(panel: panel, control: .tilt)
                .disabled(!panel.isZoomed)
            Button("Reset Framing", action: camera.resetFraming)
                .controlSize(.small)
        }
    }

    /// How to frame by hand on the preview, plus a warning while a narrow
    /// field of view is chosen at 4K: the camera crops its sensor for 78° and
    /// 65° and can't keep that smooth (docs/brio-xu.md).
    private var note: String {
        let hint = "Drag the preview to move the picture once zoomed in. Scroll or pinch on it to zoom, and double-click it to reset."
        guard let fov = panel.fov, fov != .wide,
              let mode = preview.activeMode, mode.width >= 3840 else { return hint }
        return hint + "\n\nAt 4K the camera can't keep \(fov.label) smooth, so the picture may stutter. Use 1440p or lower for a narrower view."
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
        SettingsCard(title: "Exposure") {
            ControlRow(panel: panel, control: .exposure, auto: .exposure)
            // Auto exposure sets gain too: the camera ignores a manual
            // gain while it's on.
            ControlRow(panel: panel, control: .gain, setBy: .exposure)
            ControlRow(panel: panel, control: .lowLightCompensation)
            ControlRow(panel: panel, control: .powerLineFrequency)
        }
    }
}

private struct ColourCard: View {
    let panel: CameraPanel

    var body: some View {
        SettingsCard(title: "Colour") {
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
        SettingsCard(title: "Focus") {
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
    /// Another control's automatic mode that also sets this one, so the
    /// slider rests while it's on.
    var setBy: Auto?

    var body: some View {
        let autoInfo = state(of: auto)
        let setByInfo = state(of: setBy)
        if let info = panel.controls.first(where: { $0.control == control }), info.max > info.min {
            switch control {
            case .lowLightCompensation where info.min == 0 && info.max == 1:
                SwitchRow(title: control.label, isOn: Binding {
                    info.current != 0
                } set: { camera.commit(control, $0 ? 1 : 0) }, isWorking: camera.isWorking)
            case .powerLineFrequency:
                ChoiceRow(info: info)
            default:
                ControlSlider(info: info, auto: autoInfo, setBy: setByInfo)
            }
        } else if let autoInfo {
            SwitchRow(title: autoInfo.auto.label, isOn: Binding {
                autoInfo.on
            } set: { camera.setAuto(autoInfo.auto, on: $0) }, isWorking: camera.isWorking)
        }
    }

    /// What the camera reports for `auto`, if it has that mode.
    private func state(of auto: Auto?) -> AutoInfo? {
        auto.flatMap { auto in panel.autos.first { $0.auto == auto } }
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
/// slider rests while it's on, showing what the camera had chosen when the
/// panel was last read (it isn't polled: every read seizes the camera).
private struct ControlSlider: View {
    @Environment(CameraModel.self) private var camera
    let info: ControlInfo
    let auto: AutoInfo?
    var setBy: AutoInfo?

    var body: some View {
        let automatic = auto?.on == true || setBy?.on == true
        SliderRow(title: info.control.label,
                  value: Double(info.current),
                  range: Double(info.min)...Double(info.max),
                  step: info.control.step,
                  isWorking: camera.isWorking,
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
                          .accessibilityLabel("Auto \(info.control.label)")
                      } else if let setBy, setBy.on {
                          Text("Auto")
                              .foregroundStyle(.secondary)
                              .help("Set by \(setBy.auto.label.lowercased()). Turn that off to set it yourself.")
                      }
                  })
    }
}

// MARK: Labels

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
