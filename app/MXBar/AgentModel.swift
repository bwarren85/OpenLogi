import Foundation
import Observation

/// App-wide state fed by the Rust bridge. Owned by `MXBarApp`.
@MainActor
@Observable
final class AgentModel {
    private(set) var connection: ConnectionState = .connecting
    private(set) var mice = AgentModel.noMice
    /// What the agent may do; `nil` until it says, and while disconnected.
    private(set) var permissions: AgentPermissions?
    /// `nil` until the first camera scan finishes, then `.some(nil)` when absent.
    private(set) var brio: Brio??
    /// The device the main window shows. A fresh launch starts on the first
    /// one: the Brio's page starts its camera, so it only opens when chosen.
    var selection = DeviceID.opening(requested: AgentModel.launchPage)
    /// What the main window's pages and its panels toggle share.
    let narrowPanels = NarrowPanels()

    /// Debug builds open on the page `MXBAR_OPEN` names (`master`, `anywhere`
    /// or `brio`), so a page can be checked without clicking into it.
    private static var launchPage: DeviceID? {
        #if DEBUG
        ProcessInfo.processInfo.environment["MXBAR_OPEN"].flatMap(DeviceID.init(rawValue:))
        #else
        nil
        #endif
    }

    /// The Brio's camera panel; `nil` only if the bridge couldn't start.
    let camera: CameraModel?
    /// The Brio's live preview, shared by every view that shows it.
    let preview = CameraPreview()
    /// Whether the Brio is streaming, to MXBar or another app.
    let cameraLive = CameraLive()
    /// Each mouse's pointer settings; empty only if the bridge couldn't start.
    let pointers: [DeviceID: PointerModel]
    /// Each mouse's button mappings; empty only if the bridge couldn't start.
    let buttons: [DeviceID: ButtonsModel]
    /// The MX Master 4's scroll settings for single apps; `nil` only if the
    /// bridge couldn't start. (The agent keeps one scroll speed for all mice,
    /// so only one mouse can have them.)
    let appScroll: AppScrollModel?
    /// Each device's Logitech render; `nil` only if the bridge couldn't start.
    let images: DeviceImages?

    private static let noMice = Mice(master: nil, anywhere: nil)

    /// Hold-to-scroll shows in a mouse's settings and on its button map, so
    /// a change saved through one is read again by the other
    /// (`HoldToScrollLink`).
    private static func link(_ pointer: PointerModel, _ buttons: ButtonsModel) {
        pointer.onButtonsChanged = { [weak buttons] in buttons?.refresh() }
        buttons.onSaved = { [weak pointer] in
            guard let pointer, HoldToScrollLink.rereadsSettings(
                isWrite: true, succeeded: true, hasHoldToScroll: pointer.panel?.wheelHold != nil) else { return }
            pointer.refresh()
        }
    }

    @ObservationIgnored private var bridge: Bridge?
    /// Told every connection state as it arrives.
    @ObservationIgnored var onConnectionState: ((ConnectionState) -> Void)?

    init() {
        do {
            let bridge = try Bridge()
            let camera = CameraModel(bridge: bridge)
            self.camera = camera
            let master = PointerModel(bridge: bridge, mouse: .master)
            pointers = [
                .master: master,
                .anywhere: PointerModel(bridge: bridge, mouse: .anywhere),
            ]
            buttons = [
                .master: ButtonsModel(bridge: bridge, mouse: .master),
                .anywhere: ButtonsModel(bridge: bridge, mouse: .anywhere),
            ]
            let appScroll = AppScrollModel(driver: master, store: Self.appScrollStore)
            self.appScroll = appScroll
            let images = DeviceImages(bridge: bridge)
            images.loadAll()
            self.images = images
            self.bridge = bridge
            let preview = preview
            camera.onPanel = { panel in preview.setPreferred(panel.previewMode) }
            for (id, pointer) in pointers {
                guard let buttons = buttons[id] else { continue }
                Self.link(pointer, buttons)
            }
            bridge.start(listener: BridgeEvents(model: self))
            appScroll.followFrontApp()
        } catch {
            camera = nil
            pointers = [:]
            buttons = [:]
            appScroll = nil
            images = nil
            connection = .failed(message: error.localizedDescription)
        }
    }

    /// Where per-app scrolling is saved. A build using the mock agent
    /// (`OPENLOGI_PROFILE`) keeps its own, away from the real mouse's.
    private static var appScrollStore: UserDefaults {
        ProcessInfo.processInfo.environment["OPENLOGI_PROFILE"]
            .flatMap { UserDefaults(suiteName: "com.bwarren85.mxbar.\($0)") } ?? .standard
    }

    /// The last camera scan found the Brio.
    var isBrioConnected: Bool {
        if case .some(.some) = brio { true } else { false }
    }

    func mouse(_ id: DeviceID) -> Mouse? {
        switch id {
        case .master: mice.master
        case .anywhere: mice.anywhere
        case .brio: nil
        }
    }

    fileprivate func apply(_ state: ConnectionState) {
        connection = state
        onConnectionState?(state)
        if state == .connected { images?.retryMissing() }
        // What the agent last reported says nothing once it's gone; the next
        // connection's first snapshot repopulates the mice. The bridge doesn't
        // clear the permissions itself.
        if state != .connected {
            permissions = nil
            apply(Self.noMice)
        }
    }
    fileprivate func apply(_ permissions: AgentPermissions) {
        self.permissions = permissions
    }
    fileprivate func apply(_ mice: Mice) {
        self.mice = mice
        pointers[.master]?.seen(mice.master)
        pointers[.anywhere]?.seen(mice.anywhere)
        buttons[.master]?.seen(mice.master)
        buttons[.anywhere]?.seen(mice.anywhere)
        appScroll?.mouseSeen(online: mice.master?.online == true)
        if mice.master != nil { images?.seen(.master) }
        if mice.anywhere != nil { images?.seen(.anywhere) }
    }
    fileprivate func apply(_ brio: Brio?) {
        self.brio = .some(brio)
        preview.setCamera(brio?.uniqueId)
        cameraLive.watch(brio?.uniqueId)
        // The bridge has already written the saved settings to a Brio that
        // just appeared, so the panel reads what the camera has now.
        if brio != nil { camera?.refresh() } else { camera?.clear() }
    }

    fileprivate func cameraReapplied() { camera?.refresh() }

    /// Have the agent show macOS's Accessibility prompt again.
    func askForAccessibility() { bridge?.requestAccessibilityPrompt() }
}

extension AgentModel {
    /// What the Brio is streaming to, or `nil` while it's idle. CoreMediaIO
    /// counts MXBar's own preview too.
    var brioLiveLabel: String? {
        guard cameraLive.isStreaming else { return nil }
        return preview.status == .running ? "Live" : "In use by another app"
    }
}

extension AgentModel {
    /// What the menu bar icon says. A light without its dongle isn't counted:
    /// nothing has been sent to it.
    func menuBarMark(light: KeyLightModel) -> MenuBarMark {
        MenuBarMark(isCameraLive: cameraLive.isStreaming,
                    isLightOn: light.isOn && light.isDonglePresent,
                    isMouseLow: PanelMouse.connected(mouse).contains(where: \.battery.isNearlyEmpty))
    }
}

/// Receives the bridge's callbacks on its background threads and replays them
/// on the main queue, in the order they arrived.
private final class BridgeEvents: BridgeListener {
    private let model: AgentModel

    init(model: AgentModel) { self.model = model }

    func onConnection(state: ConnectionState) {
        onMain { $0.apply(state) }
    }

    func onMice(mice: Mice) {
        onMain { $0.apply(mice) }
    }

    func onBrio(brio: Brio?) {
        onMain { $0.apply(brio) }
    }

    func onCameraReapplied() {
        onMain { $0.cameraReapplied() }
    }

    func onPermissions(permissions: AgentPermissions) {
        onMain { $0.apply(permissions) }
    }

    private func onMain(_ update: @escaping @MainActor (AgentModel) -> Void) {
        let model = model
        DispatchQueue.main.async {
            MainActor.assumeIsolated { update(model) }
        }
    }
}
