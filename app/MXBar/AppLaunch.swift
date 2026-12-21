import AppKit
import Observation
import SwiftUI

/// Whether the main window should open, decided once MXBar has launched:
/// not when macOS opened MXBar at login (menu bar only), otherwise yes.
/// Asking again (opening MXBar while it runs) sets it once more.
@MainActor
@Observable
final class WindowRequest {
    /// The main window has been asked for and not opened yet.
    var isPending = false
}

/// Keeps MXBar out of the Dock unless its main window is open, and opens the
/// window at launch unless the launch was a login.
final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor let window = WindowRequest()

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            window.isPending = !Self.launchedAtLogin
        }
    }

    /// Opening MXBar again (Finder, Spotlight) while it runs shows the window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows {
            MainActor.assumeIsolated { window.isPending = true }
        }
        return true
    }

    /// Whether macOS opened MXBar as a login item: the open-application
    /// event being handled says so.
    private static var launchedAtLogin: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == AEEventID(kAEOpenApplication)
        else { return false }
        return event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
            == OSType(keyAELaunchedAsLogInItem)
    }
}

/// The menu bar icon. It's always on screen, so it's what opens the main
/// window when one is asked for.
struct MenuBarLabel: View {
    @Environment(\.openWindow) private var openWindow
    let window: WindowRequest

    var body: some View {
        // MXBar's "Pair" mark: the mouse and the camera.
        Image("MenuBarIcon")
            .accessibilityLabel("MXBar")
            .onChange(of: window.isPending, initial: true) { _, pending in
                guard pending else { return }
                window.isPending = false
                openWindow(id: "main")
                NSApplication.shared.activate()
            }
    }
}

extension View {
    /// Show MXBar in the Dock while this view (the main window) is open.
    func showsInDock() -> some View {
        onAppear { NSApplication.shared.setActivationPolicy(.regular) }
            .onDisappear { NSApplication.shared.setActivationPolicy(.accessory) }
    }
}
