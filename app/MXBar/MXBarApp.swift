import SwiftUI

@main
struct MXBarApp: App {
    @State private var model: AgentModel
    @State private var floating: FloatingPreview

    init() {
        let model = AgentModel()
        _model = State(initialValue: model)
        _floating = State(initialValue: FloatingPreview(preview: model.preview))
    }

    var body: some Scene {
        Window("MXBar", id: "main") {
            MainWindow()
                .environment(model)
                .environment(floating)
        }
        .defaultSize(width: 1100, height: 760)

        MenuBarExtra("MXBar", systemImage: "computermouse") {
            MenuBarContent()
                .environment(model)
                .environment(floating)
        }

        Settings {
            SettingsView()
                .environment(floating)
        }
    }
}
