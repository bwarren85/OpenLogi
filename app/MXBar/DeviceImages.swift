import AppKit
import Observation

/// Each device's Logitech render, fetched by the bridge into MXBar's cache
/// and shown at the top of its page. A device without one keeps its SF Symbol.
@MainActor
@Observable
final class DeviceImages {
    private(set) var images: [DeviceID: NSImage] = [:]

    @ObservationIgnored private let bridge: Bridge
    @ObservationIgnored private let queue = DispatchQueue(label: "mxbar.device-images", qos: .utility)
    @ObservationIgnored private var requested: Set<DeviceID> = []
    /// Mice whose render was loaded after they were seen, so in their colour.
    @ObservationIgnored private var inTheirColour: Set<DeviceID> = []

    /// Where fetched renders are kept: MXBar's own cache, never the repo.
    static var cache: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches
            .appending(path: Bundle.main.bundleIdentifier ?? "MXBar")
            .appending(path: "device-art")
    }

    init(bridge: Bridge) {
        self.bridge = bridge
    }

    subscript(id: DeviceID) -> NSImage? { images[id] }

    /// Load every device's render, mice in the default colour.
    func loadAll() {
        for id in DeviceID.allCases { load(id) }
    }

    /// A mouse was seen and can report its colour: load its render again,
    /// once, in that colour.
    func seen(_ id: DeviceID) {
        guard inTheirColour.insert(id).inserted else { return }
        requested.remove(id)
        load(id)
    }

    private func load(_ id: DeviceID) {
        guard requested.insert(id).inserted else { return }
        let bridge = bridge
        let device: ArtDevice = switch id {
        case .master: .master
        case .anywhere: .anywhere
        case .brio: .brio
        }
        let cache = Self.cache.path
        queue.async {
            let image = (try? bridge.deviceImage(device: device, cacheDir: cache))
                .flatMap { NSImage(contentsOfFile: $0) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if let image { self.images[id] = image } else { self.requested.remove(id) }
                }
            }
        }
    }
}
