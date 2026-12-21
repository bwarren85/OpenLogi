import SwiftUI

@main
struct MXBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model: AgentModel
    @State private var floating: FloatingPreview
    @State private var loginItems: LoginItems

    init() {
        let model = AgentModel()
        _model = State(initialValue: model)
        _floating = State(initialValue: FloatingPreview(preview: model.preview))
        let loginItems = LoginItems()
        loginItems.setUp()
        _loginItems = State(initialValue: loginItems)
    }

    var body: some Scene {
        Window("MXBar", id: "main") {
            MainWindow()
                .environment(model)
                .environment(floating)
        }
        .defaultSize(width: 1280, height: 820)
        // The app delegate decides whether it opens (not at login), so
        // SwiftUI neither opens nor restores it on its own.
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commands {
            CommandGroup(before: .sidebar) {
                Button("All Devices") { model.selection = nil }
                    .keyboardShortcut("0", modifiers: .command)
                ForEach(Array(DeviceID.shown.enumerated()), id: \.element) { index, id in
                    Button(id.displayName) { model.selection = id }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
                Divider()
            }
        }

        MenuBarExtra {
            MenuBarContent()
                .environment(model)
                .environment(floating)
                .environment(loginItems)
        } label: {
            MenuBarLabel(window: appDelegate.window)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(floating)
                .environment(loginItems)
        }
    }
}
