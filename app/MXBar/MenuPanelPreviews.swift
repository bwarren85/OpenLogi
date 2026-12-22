#if DEBUG
import IOKit
import SwiftUI

// Every state of the menu bar panel, and the Lighting card, without the
// agent, a camera or the light.

#Preview("A Normal", traits: .sizeThatFitsLayout) {
    PreviewPanel(light: .preview(), mice: [.preview(.master, 62), .preview(.anywhere, 81)])
}

#Preview("A Normal, light appearance", traits: .sizeThatFitsLayout) {
    PreviewPanel(light: .preview(), mice: [.preview(.master, 62), .preview(.anywhere, 81)],
                 scheme: .light)
}

#Preview("B Set by hand", traits: .sizeThatFitsLayout) {
    PreviewPanel(light: .preview {
        $0.commitBrightness(40)
        $0.commitTemperature(5200)
    }, mice: [.preview(.master, 62)])
}

#Preview("B Offering to keep", traits: .sizeThatFitsLayout) {
    PreviewPanel(light: .preview { $0.commitBrightness(90) }, mice: [.preview(.master, 62)])
}

#Preview("B Kept", traits: .sizeThatFitsLayout) {
    PreviewPanel(light: .preview {
        $0.commitBrightness(90)
        $0.keep()
    }, mice: [.preview(.master, 62)])
}

#Preview("C Light off", traits: .sizeThatFitsLayout) {
    PreviewPanel(light: .preview { $0.setOn(false) }, mice: [.preview(.master, 62)])
}

#Preview("D Low battery", traits: .sizeThatFitsLayout) {
    PreviewPanel(light: .preview(), mice: [.preview(.master, 12), .preview(.anywhere, 55)])
}

#Preview("D Low battery, one mouse", traits: .sizeThatFitsLayout) {
    PreviewPanel(light: .preview(), mice: [.preview(.master, 12)])
}

#Preview("D Low battery, both mice", traits: .sizeThatFitsLayout) {
    PreviewPanel(light: .preview(), mice: [.preview(.master, 12), .preview(.anywhere, 14)])
}

#Preview("E Brio not connected", traits: .sizeThatFitsLayout) {
    PreviewPanel(camera: .notConnected, light: .preview(), mice: [.preview(.master, 62)])
}

#Preview("F No dongle", traits: .sizeThatFitsLayout) {
    PreviewPanel(light: .preview(hasDongle: false), mice: [.preview(.master, 62)])
}

#Preview("G In use by another app", traits: .sizeThatFitsLayout) {
    PreviewPanel(camera: .picture(status: "In use by another app"), light: .preview(),
                 mice: [.preview(.master, 62)])
}

// The real `LivePreview`. With no camera set it can't start one.
#Preview("H No camera access", traits: .sizeThatFitsLayout) {
    PreviewPanel(camera: .message, light: .preview { $0.setOn(false) }, mice: [.preview(.master, 62)])
        .environment(CameraPreview())
}

#Preview("I Agent problem", traits: .sizeThatFitsLayout) {
    PreviewPanel(light: .preview(), warning: "MXBar Agent isn't running")
}

#Preview("M No mouse", traits: .sizeThatFitsLayout) {
    PreviewPanel(light: .preview())
}

#Preview("J Send failure", traits: .sizeThatFitsLayout) {
    PreviewPanel(light: .preview(failure: .send(kIOReturnNotResponding)), mice: [.preview(.master, 62)])
}

#Preview("D Low battery, light appearance", traits: .sizeThatFitsLayout) {
    PreviewPanel(light: .preview(), mice: [.preview(.master, 12), .preview(.anywhere, 55)],
                 scheme: .light)
}

#Preview("K Lighting, no location", traits: .sizeThatFitsLayout) {
    PreviewLighting(light: .preview())
}

#Preview("L Lighting, with a city", traits: .sizeThatFitsLayout) {
    PreviewLighting(light: .preview {
        $0.setLocation(SunSchedule.Location(checking: -33.8688, 151.2093, name: "Sydney"))
    })
}

#Preview("L Lighting, no dongle", traits: .sizeThatFitsLayout) {
    PreviewLighting(light: .preview(hasDongle: false))
}

private struct PreviewLighting: View {
    let light: KeyLightModel

    var body: some View {
        LightingCard()
            .frame(width: 380)
            .padding()
            .environment(light)
            .preferredColorScheme(.dark)
    }
}

private struct PreviewPanel: View {
    var camera = PanelCamera.picture(status: "Live")
    let light: KeyLightModel
    var warning: String?
    var mice: [PanelMouse] = []
    var scheme = ColorScheme.dark

    var body: some View {
        MenuPanelLayout(
            camera: camera,
            popOut: PopOut(isShown: false, shortcut: KeyCombo.defaultFloatingPreview.label, toggle: {}),
            light: light, warning: warning, mice: mice,
            showProblem: {}, choose: { _ in },
            video: {
                if camera == .message { LivePreview() } else { VideoStandIn() }
            })
            .background(.windowBackground)
            .environment(\.colorScheme, scheme)
            .preferredColorScheme(scheme)
    }
}

/// Where the camera's picture goes.
private struct VideoStandIn: View {
    var body: some View {
        LinearGradient(colors: [Color(white: 0.5), Color(white: 0.3)], startPoint: .top, endPoint: .bottom)
            .overlay {
                VStack(spacing: 6) {
                    Image(systemName: "person.crop.rectangle")
                        .font(.largeTitle)
                    Text("Stand-in for the live picture")
                        .font(.callout)
                }
                .foregroundStyle(.white.opacity(0.7))
            }
    }
}

private extension PanelMouse {
    static func preview(_ id: DeviceID, _ percent: UInt8) -> PanelMouse {
        PanelMouse(id: id, battery: Battery(percent: percent, level: .good, power: .discharging))
    }
}

private extension KeyLightModel {
    /// On in Auto half an hour before sunset, so the curve is a quarter of
    /// the way up. What's set by hand is offered at once.
    static func preview(hasDongle: Bool = true, failure: KeyLightFailure? = nil,
                        then change: (KeyLightModel) -> Void = { _ in }) -> KeyLightModel {
        let evening = Calendar.current.date(
            from: DateComponents(year: 2026, month: 12, day: 22, hour: 18, minute: 32, second: 30)) ?? .now
        let light = KeyLightModel(driver: PreviewLight(isDonglePresent: hasDongle, failure: failure),
                                  store: MemoryDefaults(), now: { evening }, keepDelay: .zero)
        light.setOn(true)
        change(light)
        return light
    }
}

private final class PreviewLight: KeyLightSending {
    let isDonglePresent: Bool
    let failure: KeyLightFailure?
    var channel = KeyLightChannel.all
    var onDongleChange: ((Bool) -> Void)?

    init(isDonglePresent: Bool, failure: KeyLightFailure?) {
        self.isDonglePresent = isDonglePresent
        self.failure = failure
    }

    func send(_ commands: [KeyLightCommand]) {}
    func sendNow(_ commands: [KeyLightCommand]) {}
    func drag(_ command: KeyLightCommand) {}
}

/// Starts empty and saves nothing, so previews don't share or keep a state.
private final class MemoryDefaults: UserDefaults {
    override func object(forKey defaultName: String) -> Any? { nil }
    override func data(forKey defaultName: String) -> Data? { nil }
    override func set(_ value: Any?, forKey defaultName: String) {}
    override func removeObject(forKey defaultName: String) {}
}
#endif
