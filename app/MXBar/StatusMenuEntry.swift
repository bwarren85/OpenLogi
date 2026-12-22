import AppKit

/// What the menu bar icon's right-click menu and the panel's More button
/// offer, in order.
enum StatusMenuEntry: CaseIterable {
    case openMXBar
    case settings
    case quit

    var title: String {
        switch self {
        case .openMXBar: "Open MXBar"
        case .settings: "Settings…"
        case .quit: "Quit MXBar"
        }
    }

    /// The key pressed with ⌘, where macOS has a standard one to show.
    var commandKey: Character? {
        self == .settings ? "," : nil
    }

    /// Whether a separator goes above it.
    var startsGroup: Bool { self == .quit }

    /// Whether a click on the icon asks for this menu rather than the panel:
    /// a right click, or a click with Control held.
    static func isAsked(by type: NSEvent.EventType, _ modifiers: NSEvent.ModifierFlags) -> Bool {
        type == .rightMouseUp || (type == .leftMouseUp && modifiers.contains(.control))
    }
}
