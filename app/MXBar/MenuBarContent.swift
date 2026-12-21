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
                      systemImage: mouse.online ? (mouse.battery?.systemImage ?? id.systemImage) : id.systemImage)
            } else {
                Label("\(id.displayName): \(model.connection.isConnected ? "not found" : "unavailable")",
                      systemImage: id.systemImage)
            }
        }
        Label("MX Brio: \(model.brio.flatMap { $0 } == nil ? "not connected" : "connected")",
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
}
