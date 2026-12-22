import AppKit
import SwiftUI

/// Opens MXBar's windows from outside SwiftUI's scenes: the menu bar icon's
/// menu and its panel are AppKit's, where `openWindow` and `openSettings`
/// do nothing.
@MainActor
final class AppWindows {
    fileprivate var openWindow: OpenWindowAction?
    fileprivate var openSettings: OpenSettingsAction?

    func perform(_ entry: StatusMenuEntry) {
        switch entry {
        case .openMXBar:
            openWindow?(id: MXBarApp.mainWindowID)
            NSApplication.shared.activate()
        case .settings:
            openSettings?()
            NSApplication.shared.activate()
        case .quit:
            NSApplication.shared.terminate(nil)
        }
    }
}

/// Adds no commands. SwiftUI builds the main menu at every launch, with or
/// without a window, and hands a `Commands` type the scenes' own actions,
/// which go on working after the window closes.
///
/// The empty group matters: SwiftUI never asks for the `body` of a type whose
/// commands are `EmptyCommands`, and nothing would be captured.
struct WindowActions: Commands {
    let windows: AppWindows
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some Commands {
        let _ = capture()
        CommandGroup(after: .appSettings) {}
    }

    private func capture() {
        windows.openWindow = openWindow
        windows.openSettings = openSettings
    }
}
