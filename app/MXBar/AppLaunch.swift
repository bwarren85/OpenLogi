import AppKit
import SwiftUI

/// Closes the main window when macOS opened MXBar at login, so a login shows
/// only the menu bar icon. Otherwise SwiftUI opens the window itself: at
/// launch, and when MXBar is opened again while it runs
/// (`defaultLaunchBehavior(.presented)`). MXBar is a menu bar app from launch
/// (`LSUIElement`); it joins the Dock only while the window is open.
///
/// Also passes on launching, for the menu bar icon, and quitting, sleep and
/// waking, for the key light.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Called once MXBar has launched, at login too.
    var onLaunch: (() -> Void)?
    /// Called just before MXBar quits or the Mac sleeps, which wait for it.
    var onSuspend: (() -> Void)?
    /// Called when the Mac has woken.
    var onWake: (() -> Void)?

    func applicationWillTerminate(_ notification: Notification) { onSuspend?() }

    /// MXBar stays in the menu bar. SwiftUI would otherwise quit an app whose
    /// only window has closed.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidFinishLaunching(_ notification: Notification) {
        onLaunch?()
        // Sleep and waking are announced on the workspace's own notification centre.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.onSuspend?() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.onWake?() }
        }
        guard Self.launchedAtLogin else { return }
        // SwiftUI creates the window during launch; close it once it exists.
        DispatchQueue.main.async {
            for window in NSApplication.shared.windows
            where window.identifier?.rawValue.hasPrefix(MXBarApp.mainWindowID) == true {
                window.close()
            }
        }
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

/// MXBar's "Pair" mark (the mouse and the camera) for the menu bar: a plain
/// template image, made once. A bare image in the button, with nothing attached, is
/// what menu bar managers such as Thaw can move and hide.
@MainActor
enum MenuBarIcon {
    static let image: NSImage = {
        let image = NSImage(named: "MenuBarIcon")?.copy() as? NSImage ?? NSImage()
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        image.accessibilityDescription = "MXBar"
        return image
    }()
}

extension View {
    /// Show MXBar in the Dock while this view (the main window) is open.
    func showsInDock() -> some View {
        onAppear { NSApplication.shared.setActivationPolicy(.regular) }
            .onDisappear { NSApplication.shared.setActivationPolicy(.accessory) }
    }
}
