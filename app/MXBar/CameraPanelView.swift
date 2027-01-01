import SwiftUI

/// The MX Brio's page: its picture on the stage, and its settings in one
/// inspector. Without the camera, only the light's section is left.
struct CameraPanelView: View {
    @Environment(CameraModel.self) private var cameraModel: CameraModel?
    @Environment(AgentModel.self) private var model
    @Environment(LoginItems.self) private var loginItems
    @Environment(KeyLightModel.self) private var light
    /// Kept here, above the inspector, so hiding it forgets neither.
    @State private var choice = InspectorChoice()
    /// The point of the light's curve being edited.
    @State private var curvePoint: Int?
    /// From the last time the camera's settings were read: they're read
    /// again on every reconnect, and the bar shouldn't grow when they arrive.
    @State private var hadOwnProfiles = false

    /// `nil` while the Brio isn't connected.
    private var camera: CameraModel? { model.page(of: .brio) == .camera ? cameraModel : nil }

    var body: some View {
        let section = choice.effective(hasCamera: camera != nil)
        StageScaffold(deviceNotices: notices, dismiss: { _ in camera?.dismissProblem() }, section: section) {
            PictureGlow()
        } stage: {
            // Until the first scan finishes, it may well be connected.
            CameraStage(isConnected: camera != nil, isMissing: camera == nil && model.brio != nil)
        } bottomBar: {
            if let camera {
                CameraBottomBar(panel: camera.panel, hadOwnProfiles: hadOwnProfiles)
            }
        } panelHeader: {
            CameraSectionPicker(section: Binding { section } set: { choice.choose($0) }, hasCamera: camera != nil)
        } panels: {
            CameraSections(section: section, panel: camera?.panel, curvePoint: $curvePoint) {
                choice.lightEdited(hasCamera: camera != nil)
            }
        }
        .curveEditing(light, selection: $curvePoint)
        .onChange(of: camera?.panel?.hasOwnProfiles, initial: true) { _, has in
            if let has { hadOwnProfiles = has }
        }
    }

    private var notices: [WindowNotice] {
        WindowNotice.list(model: model, loginItems: loginItems,
                          refusedChanges: [camera?.problem].compactMap(\.self))
    }
}

// MARK: Inspector

/// Frame, Light or Image. Without the camera it stays in place, on Light and
/// out of use, so the inspector keeps its shape as the camera comes and goes.
struct CameraSectionPicker: View {
    @Binding var section: InspectorSection
    let hasCamera: Bool

    var body: some View {
        Picker("Section", selection: $section) {
            ForEach(InspectorSection.allCases) { section in
                Text(section.title).tag(section)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(maxWidth: .infinity)
        .disabled(!hasCamera)
        .help(hasCamera ? "" : "Frame and Image come back with the camera")
    }
}

/// One section of the inspector: groups of rows, for a surface that is
/// already glass. Frame and Image are only asked for with a camera.
struct CameraSections: View {
    let section: InspectorSection
    /// `nil` until the camera's settings are read.
    let panel: CameraPanel?
    @Binding var curvePoint: Int?
    /// The light was changed by hand in its section.
    let lightEdited: () -> Void

    var body: some View {
        switch section {
        case .frame: FrameSection(panel: panel)
        // It doesn't wait for the camera.
        case .light: LightSection(selection: $curvePoint, edited: lightEdited)
        case .image: ImageSection(panel: panel)
        }
    }
}

// MARK: Stage

/// The picture, whole, as large as fits. The same view with and without the
/// camera, so the preview behind it is never made again: a placeholder covers
/// it while the camera is away.
private struct CameraStage: View {
    @Environment(CameraPreview.self) private var preview
    @Environment(\.widthUnderPanels) private var covered
    @Environment(\.colorScheme) private var scheme
    let isConnected: Bool
    /// MXBar has looked, and the camera isn't there.
    let isMissing: Bool

    var body: some View {
        GeometryReader { area in
            let size = StageLayout.fitted(aspect: aspectRatio, in: area.size)
            // The picture's own share, where it's narrower than the stage.
            let under = max(0, covered - (area.size.width - size.width) / 2)
            LivePreview()
                .modifier(FramingGestures(isConnected: isConnected))
                .disabled(!isConnected)
                .allowsHitTesting(isConnected)
                .accessibilityHidden(true, isEnabled: !isConnected)
                .overlay {
                    if !isConnected {
                        PreviewPlaceholder(showsSymbol: !isMissing)
                            .overlay { if isMissing { missing } }
                    }
                }
                .overlay(alignment: .trailing) {
                    if under > 0 { PictureGlow.dimming(scheme).frame(width: under).allowsHitTesting(false) }
                }
                .environment(\.widthUnderPanels, under)
                .frame(width: size.width, height: size.height)
                .clipShape(.rect(cornerRadius: Design.panelRadius, style: .continuous))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var missing: some View {
        PreviewMessage(title: "The camera isn’t connected",
                       detail: "Plug it in over USB to see its picture and controls. The light can be set up without it.",
                       systemImage: DeviceID.brio.systemImage)
    }

    private var aspectRatio: CGFloat {
        guard let active = preview.activeMode, active.height > 0 else { return 16.0 / 9 }
        return CGFloat(active.width) / CGFloat(active.height)
    }
}

// MARK: Manual framing

/// Manual framing on the preview: drag to pan and tilt, pinch or scroll the
/// wheel to zoom, double-click to reset. Values go to the camera live and are
/// saved when the gesture ends, as the sliders do. The Brio's pan and tilt
/// are digital, so a drag only moves the picture once zoomed in.
private struct FramingGestures: ViewModifier {
    @Environment(CameraModel.self) private var camera: CameraModel?
    @Environment(CameraPreview.self) private var preview
    @Environment(\.showsLivePreview) private var isShowing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.widthUnderPanels) private var covered
    let isConnected: Bool

    @State private var size = CGSize.zero
    @State private var dragStart: (pan: Int32, tilt: Int32)?
    @State private var pinchStart: Int32?
    @State private var showsZoomHint = false
    @State private var scroll = ScrollZoom()
    /// What the gesture last sent each control, to save when it ends.
    @State private var sent: [Control: Int32] = [:]

    func body(content: Content) -> some View {
        content
            // Not under the panels, which keep their own drags and clicks.
            .contentShape(ClearPart(covered: covered))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .onChange(of: StageLayout.clearPart(of: size, covered: covered), initial: true) { scroll.clearPart = $1 }
            .gesture(drag)
            .simultaneousGesture(pinch)
            .onTapGesture(count: 2, perform: reset)
            // Each move says where the pointer is, not only the first: after
            // `scroll` stops, the next move over the picture is enough.
            .onContinuousHover { phase in
                if case .active(let location) = phase { scroll.pointer = location } else { scroll.pointer = nil }
            }
            .onAppear(perform: watchScrolling)
            .onChange(of: isShowing) {
                watchScrolling()
                if !isShowing { endGestures() }
            }
            .onChange(of: isConnected) {
                watchScrolling()
                if !isConnected { forgetGestures() }
            }
            .onDisappear {
                scroll.stop(saving: isConnected)
                // The window closed, perhaps with the picture still held.
                endGestures()
            }
            .pointerStyle(pointerStyle)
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
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: showsZoomHint)
            .accessibilityHint("Drag to move the picture, pinch to zoom, double-click to reset. The controls in the Frame section do the same.")
    }

    /// The wheel zooms only while there's a camera and its picture is showing.
    /// The page would otherwise go on taking its events.
    private func watchScrolling() {
        if isShowing, isConnected {
            scroll.start { zoom(byScrolling: $0) }
        } else {
            scroll.stop(saving: isConnected)
        }
    }

    /// Another tab was chosen, or the window closed, perhaps in the middle
    /// of a gesture that now never ends. What it set is saved, unless the
    /// camera is gone: the camera already has it, and left unsaved it would
    /// ride along with the next change that is saved.
    private func endGestures() {
        if isConnected { sent.keys.forEach(save) }
        forgetGestures()
    }

    /// The camera left, perhaps in the middle of a gesture that now never
    /// ends. The next one starts afresh, with nothing left to save.
    private func forgetGestures() {
        dragStart = nil
        pinchStart = nil
        sent = [:]
        showsZoomHint = false
    }

    private var panel: CameraPanel? { camera?.panel }

    private func info(_ control: Control) -> ControlInfo? {
        panel?.adjustable(control)
    }

    /// A hand while the picture can be dragged, closed during the drag.
    private var pointerStyle: PointerStyle? {
        guard panel?.isZoomed == true else { return nil }
        return dragStart == nil ? .grabIdle : .grabActive
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                guard isShowing, let pan = info(.pan), let tilt = info(.tilt), let zoom = info(.zoom),
                      size.width > 0 else { return }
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
                let perPoint = span / Double(size.width) * 3600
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
                guard isShowing, let zoom = info(.zoom) else { return }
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
        camera?.drag(.zoom, to: next)
        scroll.zoomed(to: next) { [camera] in camera?.commit(.zoom, $0) }
    }

    private func reset() {
        showsZoomHint = false
        camera?.resetFraming()
    }

    /// Set a control live while the gesture runs.
    private func send(_ control: Control, _ value: Int32) {
        sent[control] = value
        camera?.drag(control, to: value)
    }

    /// Save the value the gesture last sent, when it sent one.
    private func save(_ control: Control) {
        guard let value = sent.removeValue(forKey: control) else { return }
        camera?.commit(control, value)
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

/// The part of the picture that takes gestures.
private struct ClearPart: Shape {
    let covered: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(StageLayout.clearPart(of: rect.size, covered: covered))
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

// MARK: Control groups

/// How the picture is framed, once the camera's settings are read, and the
/// size it streams at, which doesn't wait for them.
private struct FrameSection: View {
    @Environment(CameraModel.self) private var camera
    @Environment(CameraPreview.self) private var preview
    let panel: CameraPanel?

    var body: some View {
        SettingsGroup(title: "Framing", note: panel.map(note)) {
            if let panel {
                SettingRow(title: "Field of view") {
                    FovPicker(camera: camera, panel: panel)
                        .fixedSize()
                }
                ControlRow(panel: panel, control: .zoom)
                // The Brio's pan and tilt are digital: they only move the
                // picture once zoomed in.
                ControlRow(panel: panel, control: .pan)
                    .disabled(!panel.isZoomed)
                ControlRow(panel: panel, control: .tilt)
                    .disabled(!panel.isZoomed)
                Button("Reset Framing", action: camera.resetFraming)
                    .controlSize(.small)
            } else {
                CameraReadState()
            }
        }
        SettingsGroup(title: "Format") {
            StreamRows(slowLink: panel?.slowLink)
        }
    }

    /// How to frame by hand on the preview, plus a warning while a narrow
    /// field of view is chosen at 4K: the camera crops its sensor for 78° and
    /// 65° and can't keep that smooth (docs/brio-xu.md).
    private func note(for panel: CameraPanel) -> String {
        let hint = "Drag the preview to move the picture once zoomed in. Scroll or pinch on it to zoom, and double-click it to reset."
        guard let fov = panel.fov, fov != .wide,
              let mode = preview.activeMode, mode.width >= 3840 else { return hint }
        return hint + "\n\nAt 4K the camera can't keep \(fov.label) smooth, so the picture may stutter. Use 1440p or lower for a narrower view."
    }
}

/// The size and rate the camera streams at, and who else that affects.
private struct StreamRows: View {
    @Environment(CameraModel.self) private var camera
    @Environment(CameraPreview.self) private var preview
    let slowLink: SlowLink?

    var body: some View {
        // A pick made while the preview restarts would replace the one being
        // applied.
        let isResting = preview.modes.isEmpty || preview.status == .starting
        SettingRow(title: "Resolution") {
            Picker("Resolution", selection: sizeSelection) {
                ForEach(sizes, id: \.self) { size in
                    Text(size.label).tag(Optional(size))
                }
            }
            .labelsHidden()
            .fixedSize()
        }
        .disabled(isResting)
        SettingRow(title: "Frame rate") {
            Picker("Frame rate", selection: rateSelection) {
                ForEach(rates, id: \.self) { fps in
                    Text("\(fps) fps").tag(Optional(fps))
                }
            }
            .labelsHidden()
            .fixedSize()
        }
        .disabled(isResting)
        VStack(alignment: .leading, spacing: 4) {
            if preview.keptFormat == .forOtherApp {
                Text("Another app is using the camera, so the preview kept its resolution. Picking one here changes it in that app too.")
            } else if preview.keptFormat == .unsure {
                Text("Emmex couldn’t tell whether another app is using the camera, so the preview kept its resolution. Picking one here sets it.")
            } else if preview.sharesCamera {
                Text("This resolution also applies to the other app using the camera.")
            } else {
                Text("Apps that open the camera while the preview is showing get this resolution too.")
            }
            if let slowLink {
                Label("The camera is on a \(slowLink.speed) link but supports \(slowLink.capable), so it offers fewer resolutions. Connect it directly or through a faster hub to see them all.",
                      systemImage: "exclamationmark.triangle")
            }
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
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

/// The picture's exposure, colour and focus, once the camera's settings are
/// read.
private struct ImageSection: View {
    let panel: CameraPanel?

    var body: some View {
        if let panel {
            SettingsGroup(title: "Exposure") {
                ControlRow(panel: panel, control: .exposure, auto: .exposure)
                // Auto exposure sets gain too: the camera ignores a manual
                // gain while it's on.
                ControlRow(panel: panel, control: .gain, setBy: .exposure)
                ControlRow(panel: panel, control: .lowLightCompensation)
                ControlRow(panel: panel, control: .powerLineFrequency)
            }
            SettingsGroup(title: "Colour") {
                ControlRow(panel: panel, control: .whiteBalance, auto: .whiteBalance)
                ControlRow(panel: panel, control: .tint)
                ControlRow(panel: panel, control: .brightness)
                ControlRow(panel: panel, control: .contrast)
                ControlRow(panel: panel, control: .saturation)
                ControlRow(panel: panel, control: .sharpness)
            }
            SettingsGroup(title: "Focus") {
                ControlRow(panel: panel, control: .focus, auto: .focus)
            }
        } else {
            CameraReadState()
        }
    }
}

/// In place of the settings the camera hasn't reported.
private struct CameraReadState: View {
    @Environment(CameraModel.self) private var camera

    var body: some View {
        if camera.isWorking {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Reading the camera…")
            }
        } else {
            Text("The camera's settings couldn't be read.")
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
                              .font(.callout)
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
