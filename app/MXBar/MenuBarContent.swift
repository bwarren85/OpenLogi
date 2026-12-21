import SwiftUI

/// The menu bar menu: connection, both mice's batteries, the Brio.
struct MenuBarContent: View {
    @Environment(AgentModel.self) private var model
    @Environment(FloatingPreview.self) private var floating
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Text(model.connection.summary)
        if let recovery = model.connection.recovery {
            Text(recovery)
        }

        Divider()

        ForEach([DeviceID.master, .anywhere]) { id in
            if let mouse = model.mouse(id) {
                Label("\(id.displayName): \(mouse.statusLine)",
                      systemImage: symbol(for: mouse, id: id))
            } else {
                Label("\(id.displayName): \(model.connection.isConnected ? "not found" : "unavailable")",
                      systemImage: id.systemImage)
            }
        }
        Label("MX Brio: \(model.isBrioConnected ? "connected" : "not connected")",
              systemImage: DeviceID.brio.systemImage)
        Button(floating.isShown ? "Hide Floating Preview" : "Show Floating Preview") {
            floating.toggle()
        }
        .modifier(GlobalShortcutHint(combo: floating.shortcut))

        Divider()

        Button("Open MXBar…") {
            openWindow(id: "main")
            NSApplication.shared.activate()
        }
        .keyboardShortcut("o")
        Button("Settings…") {
            openSettings()
            NSApplication.shared.activate()
        }
        .keyboardShortcut(",")
        Button("Quit MXBar") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// The battery gauge while the mouse is online, otherwise the device icon.
    private func symbol(for mouse: Mouse, id: DeviceID) -> String {
        guard mouse.online, let battery = mouse.battery else { return id.systemImage }
        return battery.systemImage
    }
}

/// Shows a global shortcut beside a menu item. The menu doesn't handle it:
/// the shortcut works system-wide through `GlobalHotKey`.
private struct GlobalShortcutHint: ViewModifier {
    let combo: KeyCombo?

    func body(content: Content) -> some View {
        if let combo, let shortcut = combo.keyboardShortcut {
            content.keyboardShortcut(shortcut)
        } else {
            content
        }
    }
}
