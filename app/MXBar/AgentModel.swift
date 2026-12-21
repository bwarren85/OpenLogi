import Foundation
import Observation

/// The three devices MXBar supports, in sidebar order.
enum DeviceID: String, CaseIterable, Identifiable {
    case master, anywhere, brio

    var id: Self { self }

    /// The devices the app shows, in order. The MX Anywhere 3S is left out
    /// until it's needed on a work MacBook (2027): its support is all still
    /// here, so adding `.anywhere` back is the whole change.
    static let shown: [DeviceID] = [.master, .brio]

    var displayName: String {
        switch self {
        case .master: "MX Master 4"
        case .anywhere: "MX Anywhere 3S"
        case .brio: "MX Brio"
        }
    }

    var systemImage: String {
        switch self {
        case .master, .anywhere: "computermouse"
        case .brio: "web.camera"
        }
    }
}

/// App-wide state fed by the Rust bridge. Owned by `MXBarApp`.
@MainActor
@Observable
final class AgentModel {
    private(set) var connection: ConnectionState = .connecting
    private(set) var mice = AgentModel.noMice
    /// `nil` until the first camera scan finishes, then `.some(nil)` when absent.
    private(set) var brio: Brio??
    /// The device page the main window shows, or `nil` for the home page.
    /// The menu bar panel sets it too.
    var selection: DeviceID? = AgentModel.launchPage

    /// Debug builds open on the page `MXBAR_OPEN` names (`master`, `anywhere`
    /// or `brio`), so a page can be checked without clicking into it.
    private static var launchPage: DeviceID? {
        #if DEBUG
        ProcessInfo.processInfo.environment["MXBAR_OPEN"].flatMap(DeviceID.init(rawValue:))
            .flatMap { DeviceID.shown.contains($0) ? $0 : nil }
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
    /// Each device's render, for its icon; `nil` only if the bridge couldn't start.
    let images: DeviceImages?

    private static let noMice = Mice(master: nil, anywhere: nil)

    @ObservationIgnored private var bridge: Bridge?

    init() {
        do {
            let bridge = try Bridge()
            let camera = CameraModel(bridge: bridge)
            self.camera = camera
            pointers = [
                .master: PointerModel(bridge: bridge, mouse: .master),
                .anywhere: PointerModel(bridge: bridge, mouse: .anywhere),
            ]
            buttons = [
                .master: ButtonsModel(bridge: bridge, mouse: .master),
                .anywhere: ButtonsModel(bridge: bridge, mouse: .anywhere),
            ]
            let images = DeviceImages(bridge: bridge)
            images.loadAll()
            self.images = images
            self.bridge = bridge
            let preview = preview
            camera.onPanel = { panel in preview.setPreferred(panel.previewMode) }
            bridge.start(listener: BridgeEvents(model: self))
        } catch {
            camera = nil
            pointers = [:]
            buttons = [:]
            images = nil
            connection = .failed(message: error.localizedDescription)
        }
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
        // What the agent last reported says nothing once it's gone; the next
        // connection's first snapshot repopulates the mice.
        if state != .connected { apply(Self.noMice) }
    }
    fileprivate func apply(_ mice: Mice) {
        self.mice = mice
        pointers[.master]?.seen(mice.master)
        pointers[.anywhere]?.seen(mice.anywhere)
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

    private func onMain(_ update: @escaping @MainActor (AgentModel) -> Void) {
        let model = model
        DispatchQueue.main.async {
            MainActor.assumeIsolated { update(model) }
        }
    }
}
