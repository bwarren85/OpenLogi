import Foundation

/// What to tell the user about a permission MXBar Agent lacks.
struct PermissionNotice: Equatable {
    enum Kind { case inputMonitoring, accessibility, deviceBlocked }
    let kind: Kind
    let title: String
    let message: String
    /// The Privacy & Security pane to open; nil for `.deviceBlocked`.
    let settingsURL: URL?
}

extension AgentPermissions {
    /// The most important thing missing, or nil when nothing is.
    var notice: PermissionNotice? {
        if !inputMonitoring {
            PermissionNotice(
                kind: .inputMonitoring,
                title: "Emmex Agent needs Input Monitoring",
                message: "Without it Emmex can't see your mice. Turn on Emmex Agent in Privacy & Security > Input Monitoring.",
                settingsURL: Self.pane("Privacy_ListenEvent"))
        } else if deviceBlocked {
            PermissionNotice(
                kind: .deviceBlocked,
                title: "Another app is holding your mouse",
                message: "Quit Logi Options+ if it's running. If that doesn't help, log out and back in.",
                settingsURL: nil)
        } else if !accessibility {
            PermissionNotice(
                kind: .accessibility,
                title: "Emmex Agent needs Accessibility",
                message: "Without it your buttons keep their default actions. Allow Emmex Agent in Privacy & Security > Accessibility. On macOS 27 it's under System & App Protection Override.",
                settingsURL: Self.pane("Privacy_Accessibility"))
        } else {
            nil
        }
    }

    private static func pane(_ anchor: String) -> URL? {
        URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")
    }
}
