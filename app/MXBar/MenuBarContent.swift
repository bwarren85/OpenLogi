import SwiftUI

/// The menu bar menu: connection, both mice's batteries, the Brio.
struct MenuBarContent: View {
    @Environment(AgentModel.self) private var model
    @Environment(\.openWindow) private var openWindow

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

        Divider()

        Button("Open MXBar…") {
            openWindow(id: "main")
            NSApplication.shared.activate()
        }
        .keyboardShortcut("o")
        Button("Quit MXBar") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// The battery gauge while the mouse is online, otherwise the device icon.
    private func symbol(for mouse: Mouse, id: DeviceID) -> String {
        guard mouse.online, let battery = mouse.battery else { return id.systemImage }
        return battery.systemImage
    }
}
