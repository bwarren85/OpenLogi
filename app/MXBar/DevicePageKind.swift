import CoreGraphics

/// What a device's page in the main window shows.
enum DevicePageKind: Equatable, CaseIterable {
    case mouse
    /// The mouse's page while MXBar can't find it.
    case mouseAway
    /// The MX Brio's preview and controls, and the light on its picture.
    case camera
    /// The MX Brio's page without the camera: only the light's settings.
    case cameraAway

    /// Every device always has a page, so its tab can stay selected while it's
    /// away. A mouse that's asleep is still found.
    init(_ id: DeviceID, isFound: Bool) {
        self = switch id {
        case .master, .anywhere: isFound ? .mouse : .mouseAway
        case .brio: isFound ? .camera : .cameraAway
        }
    }

    /// Whether the page has settings panels to show or hide. The camera's has
    /// the light's without the camera; a mouse's has none without the mouse.
    var hasPanels: Bool { self != .mouseAway }

    /// Whether a narrow window starts with the page's settings tucked away.
    /// A mouse's button map needs the whole stage: its labels stand either
    /// side of the mouse. The camera's picture is only dimmed under them.
    var tucksPanelsWhenNarrow: Bool { self == .mouse }

    /// The window width below which the page is narrow: its settings float
    /// over its stage, or, on a page that tucks them away, start out of
    /// sight. A mouse's page is narrow sooner than the camera's.
    var narrowWidth: CGFloat {
        tucksPanelsWhenNarrow ? StageLayout.mouseNarrowWidth : StageLayout.narrowWidth
    }
}
