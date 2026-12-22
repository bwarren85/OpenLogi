/// What a device's page in the main window shows.
enum DevicePageKind: Equatable {
    case mouse
    /// The MX Brio's preview and controls, and the light on its picture.
    case camera
    /// The MX Brio's page without the camera: only the light's settings.
    case cameraAway

    /// `nil` when there's nothing to set. A mouse MXBar can't find has no
    /// page; one that's asleep still does. The Brio always has one, because
    /// the light's settings are saved in MXBar.
    init?(_ id: DeviceID, isFound: Bool) {
        switch id {
        case .master, .anywhere:
            guard isFound else { return nil }
            self = .mouse
        case .brio:
            self = isFound ? .camera : .cameraAway
        }
    }
}
