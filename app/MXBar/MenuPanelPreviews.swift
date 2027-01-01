#if DEBUG
import IOKit
import SwiftUI

/// Every state of the menu bar panel, and the Lighting card, without the
/// agent, a camera or the light. Each is a preview, and `PanelGallery` puts
/// them side by side in a window.
enum PanelExample: String, CaseIterable {
    case normal = "A Normal"
    case normalLight = "A Normal, light appearance"
    case setByHand = "B Set by hand"
    case brightnessByHand = "B Brightness set by hand"
    case offeringToKeep = "B Offering to keep"
    case offeringToKeepBoth = "B Offering to keep both"
    case kept = "B Kept"
    case lightOff = "C Light off"
    case lightOffByHand = "C Light off, temperature set by hand"
    case lowBattery = "D Low battery"
    case lowBatteryOneMouse = "D Low battery, one mouse"
    case lowBatteryBothMice = "D Low battery, both mice"
    case lowBatteryLight = "D Low battery, light appearance"
    case noBrio = "E Brio not connected"
    case searching = "E Looking for the Brio"
    case noDongle = "F No dongle"
    case shared = "G In use by another app"
    case starting = "G Starting"
    case quiet = "G Running, not yet counted"
    case sharedLongShortcut = "G In use, long shortcut"
    case poppedOut = "G Popped out"
    case startingLight = "G Starting, light appearance"
    case noCameraAccess = "H No camera access"
    case agentProblem = "I Agent problem"
    case sendFailure = "J Send failure"
    case sendFailureWithOffer = "J Send failure, offering to keep"
    case lightingNoLocation = "K Lighting, no location"
    case lightingByHand = "K Lighting, set by hand"
    case lightingOffering = "K Lighting, offering to keep"
    case lightingWithCity = "L Lighting, with a city"
    case lightingNoDongle = "L Lighting, no dongle"
    case noMouse = "M No mouse"

    @MainActor @ViewBuilder var view: some View {
        switch self {
        case .normal:
            PreviewPanel(light: .preview(), mice: [.preview(.master, 62), .preview(.anywhere, 81)])
        case .normalLight:
            PreviewPanel(light: .preview(), mice: [.preview(.master, 62), .preview(.anywhere, 81)],
                         scheme: .light)
        case .setByHand:
            // Too soon for the offer to keep it.
            PreviewPanel(light: .preview(keepDelay: .seconds(3600)) {
                $0.commitBrightness(40)
                $0.commitTemperature(5200)
            }, mice: [.preview(.master, 62)])
        case .brightnessByHand:
            PreviewPanel(light: .preview(keepDelay: .seconds(3600)) { $0.commitBrightness(40) },
                         mice: [.preview(.master, 62)])
        case .offeringToKeep:
            PreviewPanel(light: .preview { $0.commitBrightness(90) }, mice: [.preview(.master, 62)])
        case .offeringToKeepBoth:
            PreviewPanel(light: .preview {
                $0.commitBrightness(90)
                $0.commitTemperature(6500)
            }, mice: [.preview(.master, 62)])
        case .kept:
            PreviewPanel(light: .preview {
                $0.commitBrightness(90)
                $0.keep()
            }, mice: [.preview(.master, 62)])
        case .lightOff:
            PreviewPanel(light: .preview { $0.setOn(false) }, mice: [.preview(.master, 62)])
        case .lightOffByHand:
            PreviewPanel(light: .preview(keepDelay: .seconds(3600)) {
                $0.setOn(false)
                $0.commitTemperature(5200)
            }, mice: [.preview(.master, 62)])
        case .lowBattery:
            PreviewPanel(light: .preview(), mice: [.preview(.master, 12), .preview(.anywhere, 55)])
        case .lowBatteryOneMouse:
            PreviewPanel(light: .preview(), mice: [.preview(.master, 12)])
        case .lowBatteryBothMice:
            PreviewPanel(light: .preview(), mice: [.preview(.master, 12), .preview(.anywhere, 14)])
        case .lowBatteryLight:
            PreviewPanel(light: .preview(), mice: [.preview(.master, 12), .preview(.anywhere, 55)],
                         scheme: .light)
        case .noBrio:
            PreviewPanel(camera: .notConnected, light: .preview(), mice: [.preview(.master, 62)])
        case .searching:
            PreviewPanel(camera: .searching, light: .preview(), mice: [.preview(.master, 62)])
        case .noDongle:
            PreviewPanel(light: .preview(hasDongle: false), mice: [.preview(.master, 62)])
        case .shared:
            PreviewPanel(camera: .picture(.shared), light: .preview(), mice: [.preview(.master, 62)])
        case .starting:
            PreviewPanel(camera: .picture(.starting), light: .preview(), mice: [.preview(.master, 62)])
        case .quiet:
            PreviewPanel(camera: .picture(.quiet), light: .preview(), mice: [.preview(.master, 62)])
        case .sharedLongShortcut:
            // The longest status beside a long shortcut: the shortcut gives way.
            PreviewPanel(camera: .picture(.shared), light: .preview(), mice: [.preview(.master, 62)],
                         shortcut: "⌃⌥⇧⌘F12")
        case .poppedOut:
            PreviewPanel(light: .preview(), mice: [.preview(.master, 62)], isPoppedOut: true)
        case .startingLight:
            PreviewPanel(camera: .picture(.starting), light: .preview(keepDelay: .seconds(3600)) {
                $0.commitBrightness(40)
            }, mice: [.preview(.master, 62)], scheme: .light)
        case .noCameraAccess:
            // The real `LivePreview`. With no camera set it can't start one.
            PreviewPanel(camera: .message, light: .preview { $0.setOn(false) }, mice: [.preview(.master, 62)])
                .environment(CameraPreview())
        case .agentProblem:
            PreviewPanel(light: .preview(), warning: "Emmex Agent isn't running")
        case .sendFailure:
            PreviewPanel(light: .preview(failure: .send(kIOReturnNotResponding)), mice: [.preview(.master, 62)])
        case .sendFailureWithOffer:
            PreviewPanel(light: .preview(failure: .send(kIOReturnNotResponding)) { $0.commitBrightness(90) },
                         mice: [.preview(.master, 62)])
        case .lightingNoLocation:
            PreviewLighting(light: .preview())
        case .lightingByHand:
            PreviewLighting(light: .preview(keepDelay: .seconds(3600)) { $0.commitBrightness(40) })
        case .lightingOffering:
            PreviewLighting(light: .preview { $0.commitBrightness(90) })
        case .lightingWithCity:
            PreviewLighting(light: .preview {
                $0.setLocation(SunSchedule.Location(checking: -33.8688, 151.2093, name: "Sydney"))
            })
        case .lightingNoDongle:
            PreviewLighting(light: .preview(hasDongle: false))
        case .noMouse:
            PreviewPanel(light: .preview())
        }
    }
}

#Preview("A Normal", traits: .sizeThatFitsLayout) { PanelExample.normal.view }
#Preview("A Normal, light appearance", traits: .sizeThatFitsLayout) { PanelExample.normalLight.view }
#Preview("B Set by hand", traits: .sizeThatFitsLayout) { PanelExample.setByHand.view }
#Preview("B Brightness set by hand", traits: .sizeThatFitsLayout) { PanelExample.brightnessByHand.view }
#Preview("B Offering to keep", traits: .sizeThatFitsLayout) { PanelExample.offeringToKeep.view }
#Preview("B Offering to keep both", traits: .sizeThatFitsLayout) { PanelExample.offeringToKeepBoth.view }
#Preview("B Kept", traits: .sizeThatFitsLayout) { PanelExample.kept.view }
#Preview("C Light off", traits: .sizeThatFitsLayout) { PanelExample.lightOff.view }
#Preview("C Light off, temperature set by hand", traits: .sizeThatFitsLayout) { PanelExample.lightOffByHand.view }
#Preview("D Low battery", traits: .sizeThatFitsLayout) { PanelExample.lowBattery.view }
#Preview("D Low battery, one mouse", traits: .sizeThatFitsLayout) { PanelExample.lowBatteryOneMouse.view }
#Preview("D Low battery, both mice", traits: .sizeThatFitsLayout) { PanelExample.lowBatteryBothMice.view }
#Preview("D Low battery, light appearance", traits: .sizeThatFitsLayout) { PanelExample.lowBatteryLight.view }
#Preview("E Brio not connected", traits: .sizeThatFitsLayout) { PanelExample.noBrio.view }
#Preview("E Looking for the Brio", traits: .sizeThatFitsLayout) { PanelExample.searching.view }
#Preview("F No dongle", traits: .sizeThatFitsLayout) { PanelExample.noDongle.view }
#Preview("G In use by another app", traits: .sizeThatFitsLayout) { PanelExample.shared.view }
#Preview("G Starting", traits: .sizeThatFitsLayout) { PanelExample.starting.view }
#Preview("G Running, not yet counted", traits: .sizeThatFitsLayout) { PanelExample.quiet.view }
#Preview("G In use, long shortcut", traits: .sizeThatFitsLayout) { PanelExample.sharedLongShortcut.view }
#Preview("G Popped out", traits: .sizeThatFitsLayout) { PanelExample.poppedOut.view }
#Preview("G Starting, light appearance", traits: .sizeThatFitsLayout) { PanelExample.startingLight.view }
#Preview("H No camera access", traits: .sizeThatFitsLayout) { PanelExample.noCameraAccess.view }
#Preview("I Agent problem", traits: .sizeThatFitsLayout) { PanelExample.agentProblem.view }
#Preview("J Send failure", traits: .sizeThatFitsLayout) { PanelExample.sendFailure.view }
#Preview("J Send failure, offering to keep", traits: .sizeThatFitsLayout) { PanelExample.sendFailureWithOffer.view }
#Preview("K Lighting, no location", traits: .sizeThatFitsLayout) { PanelExample.lightingNoLocation.view }
#Preview("K Lighting, set by hand", traits: .sizeThatFitsLayout) { PanelExample.lightingByHand.view }
#Preview("K Lighting, offering to keep", traits: .sizeThatFitsLayout) { PanelExample.lightingOffering.view }
#Preview("L Lighting, with a city", traits: .sizeThatFitsLayout) { PanelExample.lightingWithCity.view }
#Preview("L Lighting, no dongle", traits: .sizeThatFitsLayout) { PanelExample.lightingNoDongle.view }
#Preview("M No mouse", traits: .sizeThatFitsLayout) { PanelExample.noMouse.view }

/// A window of the panel's states side by side, to look at them without the
/// camera or the light: a Debug build opens it when `MXBAR_GALLERY` names
/// the states, by the letters their names start with ("B,C"), or "all".
@MainActor
enum PanelGallery {
    private static var window: NSWindow?

    static func openIfAsked() {
        guard let asked = ProcessInfo.processInfo.environment["MXBAR_GALLERY"] else { return }
        let letters = asked.split(separator: ",")
        let examples = PanelExample.allCases.filter { asked == "all" || letters.contains($0.rawValue.prefix(1)) }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { open(examples) }
        }
    }

    private static func open(_ examples: [PanelExample]) {
        // Sized to the states, or to the screen when there are more than fit:
        // then it scrolls.
        var size = NSHostingView(rootView: Gallery(examples: examples)).fittingSize
        if let screen = NSScreen.main?.visibleFrame.size {
            size = CGSize(width: min(size.width, screen.width - 40), height: min(size.height, screen.height - 60))
        }
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "Panel states"
        window.contentView = NSHostingView(rootView: ScrollView([.horizontal, .vertical]) {
            Gallery(examples: examples)
        })
        window.isReleasedWhenClosed = false
        window.center()
        // In view, but the keyboard stays where it was.
        window.orderFrontRegardless()
        self.window = window
    }

    private struct Gallery: View {
        let examples: [PanelExample]

        var body: some View {
            HStack(alignment: .top, spacing: 16) {
                ForEach(examples, id: \.self) { example in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(example.rawValue)
                            .font(.caption)
                        example.view
                    }
                }
            }
            .padding(16)
        }
    }
}

private struct PreviewLighting: View {
    let light: KeyLightModel
    @State private var selection: Int?

    var body: some View {
        LightSection(selection: $selection)
            .glassPanel()
            .frame(width: 380)
            .padding()
            .curveEditing(light, selection: $selection)
            .environment(light)
            .preferredColorScheme(.dark)
    }
}

private struct PreviewPanel: View {
    var camera = PanelCamera.picture(.live)
    let light: KeyLightModel
    var warning: String?
    var mice: [PanelMouse] = []
    var scheme = ColorScheme.dark
    var shortcut = KeyCombo.defaultFloatingPreview.label
    var isPoppedOut = false

    var body: some View {
        MenuPanelLayout(
            camera: camera,
            popOut: PopOut(isShown: isPoppedOut, shortcut: shortcut, toggle: {}),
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
    /// the way up. What's set by hand is offered at once, unless `keepDelay`
    /// says to wait.
    static func preview(hasDongle: Bool = true, failure: KeyLightFailure? = nil, keepDelay: Duration = .zero,
                        then change: (KeyLightModel) -> Void = { _ in }) -> KeyLightModel {
        let evening = Calendar.current.date(
            from: DateComponents(year: 2026, month: 12, day: 22, hour: 18, minute: 32, second: 30)) ?? .now
        let light = KeyLightModel(driver: PreviewLight(isDonglePresent: hasDongle, failure: failure),
                                  store: MemoryDefaults(), now: { evening }, keepDelay: keepDelay)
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
