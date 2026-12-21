import SwiftUI

@main
struct MXBarApp: App {
    @State private var model = AgentModel()

    var body: some Scene {
        Window("MXBar", id: "main") {
            MainWindow()
                .environment(model)
        }
        .defaultSize(width: 720, height: 460)

        MenuBarExtra("MXBar", systemImage: "computermouse") {
            MenuBarContent()
                .environment(model)
        }
    }
}
