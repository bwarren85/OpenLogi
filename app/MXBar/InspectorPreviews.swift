#if DEBUG
import SwiftUI

/// Every state of the camera's inspector and the line under its bottom bar,
/// without a camera or the light. `PanelGallery` puts them side by side in a
/// window with the menu bar panel's.
enum InspectorExample: String, CaseIterable {
    case light = "K Light"
    case lightByHand = "K Light, set by hand"
    case lightOffering = "K Light, offering to keep"
    case lightPoint = "K Light, point selected"
    case lightNoDongle = "K Light, no dongle"
    case lightInLight = "K Light, light appearance"
    case lightScrolled = "K Light, short window, scrolled to the end"
    case lightScrolledInLight = "K Light, scrolled, light appearance"
    case frame = "L Frame"
    case frameReading = "L Frame, reading"
    case frameUnreadable = "L Frame, unreadable"
    case frameShared = "L Frame, 4K, narrow view, slow link, shared"
    case frameUnsure = "L Frame, no telling who has the camera"
    case frameInLight = "L Frame, light appearance"
    case image = "N Image"
    case imageByHand = "N Image, set by hand"
    case imageReading = "N Image, reading"
    case away = "O Camera away"
    case cycling = "O Changing section every second"
    case barOwn = "P Bar, own profile"
    case barLongName = "P Bar, long name"
    case barBuiltIn = "P Bar, built-in selected"
    case barNoOwn = "P Bar, no profiles of one's own"

    /// The point of the curve the states with one selected show.
    @MainActor private var examplePoint: Int { LightCurve().points[3].id }

    @MainActor @ViewBuilder var view: some View {
        switch self {
        case .light:
            InspectorStandIn(section: .light)
        case .lightByHand:
            InspectorStandIn(section: .light, light: .preview(keepDelay: .seconds(3600)) {
                $0.commitBrightness(40)
                $0.commitTemperature(5200)
            })
        case .lightOffering:
            InspectorStandIn(section: .light, light: .preview { $0.commitBrightness(90) })
        case .lightPoint:
            InspectorStandIn(section: .light, point: examplePoint)
        case .lightNoDongle:
            InspectorStandIn(section: .light, light: .preview(hasDongle: false))
        case .lightInLight:
            InspectorStandIn(section: .light, point: examplePoint, scheme: .light)
        case .lightScrolled:
            InspectorStandIn(section: .light, point: examplePoint, height: 420, startsAtEnd: true)
        case .lightScrolledInLight:
            InspectorStandIn(section: .light, point: examplePoint, scheme: .light, height: 420,
                             startsAtEnd: true)
        case .frame:
            InspectorStandIn(section: .frame)
        case .frameReading:
            InspectorStandIn(section: .frame, camera: .standIn(panel: nil, isWorking: true))
        case .frameUnreadable:
            InspectorStandIn(section: .frame, camera: .standIn(panel: nil))
        case .frameShared:
            InspectorStandIn(
                section: .frame,
                camera: .standIn(panel: .standIn(fov: .narrow, slowLink: SlowLink(
                    speed: "USB 2.0 (480 Mbps)", capable: "USB 3.0 (5 Gbps)"))),
                preview: .standIn(modes: .standIn, active: PreviewMode(width: 3840, height: 2160, fps: 30),
                                  sharesCamera: true, keptFormat: .forOtherApp))
        case .frameUnsure:
            InspectorStandIn(
                section: .frame,
                preview: .standIn(modes: .standIn, active: PreviewMode(width: 1920, height: 1080, fps: 30),
                                  keptFormat: .unsure))
        case .frameInLight:
            InspectorStandIn(section: .frame, scheme: .light)
        case .image:
            InspectorStandIn(section: .image)
        case .imageByHand:
            InspectorStandIn(section: .image, camera: .standIn(panel: .standIn(isAutomatic: false)))
        case .imageReading:
            InspectorStandIn(section: .image, camera: .standIn(panel: nil, isWorking: true))
        case .away:
            InspectorStandIn(section: .image, camera: nil)
        case .cycling:
            InspectorStandIn(section: .frame, cycles: true)
        case .barOwn:
            BarStandIn(own: ["Desk"], active: "Desk")
        case .barLongName:
            let name = "Standing at the window in the afternoon with the blinds half down"
            BarStandIn(own: [name], active: name)
        case .barBuiltIn:
            BarStandIn(own: ["Desk"], active: "video_call")
        case .barNoOwn:
            BarStandIn(own: [], active: "video_call")
        }
    }
}

/// The inspector as the camera's page builds it, beside no picture.
private struct InspectorStandIn: View {
    let section: InspectorSection
    /// `nil` for a camera that's away.
    var camera: CameraModel? = .standIn(panel: .standIn())
    var preview = CameraPreview.standIn(modes: .standIn, active: PreviewMode(width: 1920, height: 1080, fps: 30))
    var light: KeyLightModel?
    var point: Int?
    var scheme = ColorScheme.dark
    var height: CGFloat = 720
    /// Scrolled as far as it goes, to see rows pass under the picker.
    var startsAtEnd = false
    /// Goes round the sections by itself, and says what reached the light
    /// and the camera: changing section should send neither anything.
    var cycles = false

    @State private var driver = PreviewLight()
    @State private var ownLight: KeyLightModel?
    @State private var choice = InspectorChoice()
    @State private var curvePoint: Int?

    var body: some View {
        let light = light ?? ownLight
        let shown = choice.effective(hasCamera: camera != nil)
        VStack(alignment: .leading, spacing: 6) {
            if cycles {
                Text("Sent to the light: \(driver.sent). Asked of the camera: \(camera?.ignoredCalls ?? 0).")
                    .font(.caption)
                    .monospacedDigit()
            }
            if let light {
                InspectorColumn(section: shown) {
                    CameraSectionPicker(section: Binding { shown } set: { choice.choose($0) },
                                        hasCamera: camera != nil)
                } content: {
                    CameraSections(section: shown, panel: camera?.panel, curvePoint: $curvePoint) {
                        choice.lightEdited(hasCamera: camera != nil)
                    }
                }
                .curveEditing(light, selection: $curvePoint)
                .environment(light)
            }
        }
        // Its own width: the window is sized before the light is made.
        .frame(width: Design.panelColumnWidth, height: height)
        .defaultScrollAnchor(startsAtEnd ? .bottom : .top)
        .padding(.horizontal, 16)
        .background { StillLight() }
        .background(.windowBackground)
        .environment(camera)
        .environment(preview)
        .environment(\.colorScheme, scheme)
        .preferredColorScheme(scheme)
        .onAppear {
            ownLight = .preview(driver: driver)
            choice.choose(section)
            curvePoint = point
        }
        .task {
            guard cycles else { return }
            var turn = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                choice.choose(InspectorSection.allCases[turn % InspectorSection.allCases.count])
                turn += 1
            }
        }
    }
}

/// The camera's bottom bar, with `own` as the profiles saved by hand.
private struct BarStandIn: View {
    let own: [String]
    let active: String

    var body: some View {
        GlassEffectContainer(spacing: 6) {
            CameraBottomBar(panel: .standIn(own: own, activeProfile: active))
        }
        .padding()
        .frame(width: 560)
        .background(.windowBackground)
        .environment(CameraPreview.standIn(modes: .standIn, active: nil))
        .preferredColorScheme(.dark)
    }
}

private extension CameraPanel {
    /// What an MX Brio reports, near enough. `isAutomatic` turns its three
    /// automatic modes on.
    static func standIn(fov: Fov = .medium, isAutomatic: Bool = true, own: [String] = ["Desk"],
                        activeProfile: String? = "video_call", slowLink: SlowLink? = nil) -> CameraPanel {
        func control(_ control: Control, _ range: ClosedRange<Int32>, _ current: Int32,
                     choices: [Int32] = []) -> ControlInfo {
            ControlInfo(control: control, min: range.lowerBound, max: range.upperBound, default: current,
                        current: current, choices: choices)
        }
        return CameraPanel(
            controls: [
                control(.zoom, 100...400, 150), control(.pan, -36000...36000, 0), control(.tilt, -36000...36000, 0),
                control(.focus, 0...255, 80), control(.exposure, 3...2047, 156), control(.gain, 0...255, 40),
                control(.lowLightCompensation, 0...1, 1), control(.powerLineFrequency, 0...2, 1, choices: [0, 1, 2]),
                control(.whiteBalance, 2800...7500, 4500), control(.tint, 0...100, 50),
                control(.brightness, 0...255, 128), control(.contrast, 0...255, 128),
                control(.saturation, 0...255, 128), control(.sharpness, 0...255, 128),
            ],
            autos: [Auto.focus, .exposure, .whiteBalance].map { AutoInfo(auto: $0, on: isAutomatic, default: true) },
            fov: fov,
            profiles: ["default", "streaming", "video_call"].map { Profile(id: $0, builtin: true) }
                + own.map { Profile(id: $0, builtin: false) },
            activeProfile: activeProfile, previewMode: nil, slowLink: slowLink)
    }
}

private extension [PreviewMode] {
    static let standIn: [PreviewMode] = [(3840, 2160, 30), (2560, 1440, 30), (1920, 1080, 30), (1920, 1080, 60),
                                         (1280, 720, 30), (1280, 720, 60)]
        .map { PreviewMode(width: $0.0, height: $0.1, fps: $0.2) }
}
#endif
