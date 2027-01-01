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
    @State private var windows: AppWindows
    /// The menu bar icon and its panel. Held here like `agentRestart`.
    @State private var statusItem: StatusItem

    init() {
        // Before `loginItems.setUp()` starts the agent: creating the bridge
        // turns off the agent's own menu bar item, even on a new config.
        let model = AgentModel()
        _model = State(initialValue: model)
        let floating = FloatingPreview(preview: model.preview)
        _floating = State(initialValue: floating)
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
        let windows = AppWindows()
        _windows = State(initialValue: windows)
        let statusItem = StatusItem(mark: { model.menuBarMark(light: keyLight) }, perform: windows.perform) { choose in
            MenuPanel(choose: choose)
                .environment(model)
                .environment(floating)
                .environment(loginItems)
                .environment(keyLight)
        }
        _statusItem = State(initialValue: statusItem)
        appDelegate.onLaunch = statusItem.install
        appDelegate.onSuspend = { keyLight.suspend() }
        // The camera may have streamed all through sleep, with no new start.
        appDelegate.onWake = { keyLight.cameraChanged(isStreaming: model.cameraLive.isStreaming) }
        #if DEBUG
        KeyLightCheck.runIfAsked(with: driver)
        PanelGallery.openIfAsked()
        #endif
    }

    var body: some Scene {
        Window("Emmex", id: Self.mainWindowID) {
            MainWindow()
                .environment(model)
                .environment(floating)
                .environment(loginItems)
                .environment(keyLight)
        }
        .defaultSize(width: 1500, height: 895)
        // No smaller than `MainWindow` allows.
        .windowResizability(.contentMinSize)
        // Opens at launch and when MXBar is opened again; the app delegate
        // closes it after a login launch. Never restored.
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)
        .commands {
            WindowActions(windows: windows)
            CommandGroup(before: .sidebar) {
                ForEach(Array(DeviceID.shown.enumerated()), id: \.element) { index, id in
                    Button(id.displayName) { model.selection = id }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
                Divider()
                PanelsToggle(model: model)
                    .keyboardShortcut("i", modifiers: [.command, .control])
                Divider()
            }
        }

        Settings {
            SettingsView()
                .environment(model.preview)
                .environment(floating)
                .environment(loginItems)
                .environment(keyLight)
        }
    }
}
