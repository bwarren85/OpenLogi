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
        .commands {
            CommandGroup(before: .sidebar) {
                ForEach(Array(DeviceID.allCases.enumerated()), id: \.element) { index, id in
                    Button(id.displayName) { model.selection = id }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
                Divider()
            }
        }

        MenuBarExtra("MXBar", systemImage: "computermouse") {
            MenuBarContent()
                .environment(model)
                .environment(floating)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(floating)
        }
    }
}
