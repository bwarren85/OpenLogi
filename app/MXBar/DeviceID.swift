/// The three devices MXBar supports, in the order of their tabs.
enum DeviceID: String, CaseIterable, Identifiable {
    case master, anywhere, brio

    var id: Self { self }

    /// The devices the app shows, in order. The MX Anywhere 3S is left out
    /// until it's needed on a work MacBook (2027): its support is all still
    /// here, so adding `.anywhere` back is the whole change.
    static let shown: [DeviceID] = [.master, .brio]

    /// The device a fresh launch opens on: the one asked for if it's shown,
    /// else the first shown. Never remembered across launches.
    static func opening(requested: DeviceID?) -> DeviceID {
        if let requested, shown.contains(requested) { requested } else { shown[0] }
    }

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
