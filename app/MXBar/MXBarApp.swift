import SwiftUI

@main
struct MXBarApp: App {
    static let mainWindowID = "main"

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model: AgentModel
    @State private var floating: FloatingPreview
    @State private var loginItems: LoginItems
    @State private var keyLight: KeyLightModel
    /// Held here so it lives as long as MXBar.
    @State private var agentRestart: AgentRestart

    init() {
        // Before `loginItems.setUp()` starts the agent: creating the bridge
        // turns off the agent's own menu bar item, even on a new config.
        let model = AgentModel()
        _model = State(initialValue: model)
        _floating = State(initialValue: FloatingPreview(preview: model.preview))
        let loginItems = LoginItems()
        loginItems.setUp()
        _loginItems = State(initialValue: loginItems)
        let restart = AgentRestart(loginItems: loginItems)
        model.onConnectionState = { restart.connectionChanged($0) }
        _agentRestart = State(initialValue: restart)
        let driver = KeyLightDriver()
        let keyLight = KeyLightModel(driver: driver)
        model.cameraLive.onStreamingChanged = { keyLight.cameraChanged(isStreaming: $0) }
        _keyLight = State(initialValue: keyLight)
        appDelegate.onSuspend = { keyLight.suspend() }
        // The camera may have streamed all through sleep, with no new start.
        appDelegate.onWake = { keyLight.cameraChanged(isStreaming: model.cameraLive.isStreaming) }
        #if DEBUG
        KeyLightCheck.runIfAsked(with: driver)
        #endif
    }

    var body: some Scene {
        Window("MXBar", id: Self.mainWindowID) {
            MainWindow()
                .environment(model)
                .environment(floating)
                .environment(loginItems)
        }
        .defaultSize(width: 1280, height: 820)
        // Opens at launch and when MXBar is opened again; the app delegate
        // closes it after a login launch. Never restored.
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)
        .commands {
            CommandGroup(before: .sidebar) {
                Button("All Devices") { model.selection = nil }
                    .keyboardShortcut("0", modifiers: .command)
                ForEach(Array(DeviceID.shown.enumerated()), id: \.element) { index, id in
                    Button(id.displayName) { model.selection = id }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                        .disabled(!model.hasPage(id))
                }
                Divider()
            }
        }

        MenuBarExtra {
            MenuPanel()
                .environment(model)
                .environment(floating)
                .environment(loginItems)
                .environment(keyLight)
        } label: {
            Image(nsImage: MenuBarIcon.image)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(floating)
                .environment(loginItems)
                .environment(keyLight)
        }
    }
}
