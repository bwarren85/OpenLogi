import SwiftUI

/// The open device on its stage, with a tab in the toolbar for each device.
/// The menu bar and ⌘1–3 choose one too. A device that's away keeps its tab
/// and its page.
struct MainWindow: View {
    @Environment(AgentModel.self) private var model
    @Environment(LoginItems.self) private var loginItems
    /// The camera's page has been open in this window.
    @State private var hasOpenedCamera = false

    var body: some View {
        let id = model.selection
        let page = model.page(of: id)
        let showsCamera = page == .camera || page == .cameraAway
        ZStack {
            // Once opened it stays, out of sight and with the camera let go,
            // so the preview and the light's settings are the same ones when
            // its tab is chosen again.
            if showsCamera || hasOpenedCamera {
                CameraPanelView()
                    .environment(model.camera)
                    .environment(model.preview)
                    .environment(\.showsLivePreview, showsCamera)
                    .opacity(showsCamera ? 1 : 0)
                    .disabled(!showsCamera)
                    .allowsHitTesting(showsCamera)
                    // Not `accessibilityHidden(!showsCamera)`: hidden set to
                    // false brings back what's hidden inside the page.
                    .accessibilityHidden(true, isEnabled: !showsCamera)
            }
            if !showsCamera {
                mousePage(id)
                    .id(id)
            }
        }
        .onChange(of: showsCamera, initial: true) { if showsCamera { hasOpenedCamera = true } }
        // The pages and the toolbar's toggle agree on whether the window is
        // narrow, and on settings opened over a narrow page for the moment:
        // until another device is chosen, this one comes or goes, or the
        // window closes.
        .environment(model.narrowPanels)
        .onChange(of: id) { model.narrowPanels.pageChanged() }
        .onChange(of: page) { model.narrowPanels.pageChanged() }
        .onDisappear { model.narrowPanels.pageChanged() }
        .frame(minWidth: 720, minHeight: 540)
        .background { WindowFrameMemory(name: "MXBarMainWindow").accessibilityHidden(true) }
        .onAppear {
            model.images?.retryMissing()
            loginItems.refresh()
        }
        .toolbar(removing: .title)
        // The window reads as one surface, with or without panels to scroll.
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .toolbar { toolbar(for: id) }
        .showsInDock()
    }

    @ViewBuilder private func mousePage(_ id: DeviceID) -> some View {
        if let pointer = model.pointers[id], let buttons = model.buttons[id] {
            MousePanelView(id: id)
                .environment(pointer)
                .environment(buttons)
        } else {
            // The bridge couldn't start, which the banner explains.
            StageScaffold(hasPanels: false,
                          deviceNotices: WindowNotice.list(model: model, loginItems: loginItems), dismiss: { _ in },
                          backdrop: {}, stage: {}, bottomBar: {}, panels: {})
        }
    }

    @ToolbarContentBuilder private func toolbar(for id: DeviceID) -> some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            DeviceTabs()
        }
        .visibilityPriority(.high)
        ToolbarSpacer(.flexible)
        ToolbarItem {
            DeviceStatusItem(id: id)
                .padding(.horizontal, 8)
        }
        // It's read, not pressed, so it doesn't look like a button.
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem {
            SettingsLink {
                Label("Settings", systemImage: "gearshape")
            }
            .help("Emmex Settings")
        }
        ToolbarSpacer(.fixed)
        ToolbarItem {
            PanelsToggle(model: model)
                .disabled(!model.page(of: id).hasPanels)
        }
    }
}

/// A tab for each device: a mark for its state, and its name.
private struct DeviceTabs: View {
    @Environment(AgentModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Picker("Device", selection: $model.selection) {
            ForEach(DeviceID.shown) { id in
                let state = TabState(isPresent: model.isPresent(id),
                                     isLive: id == .brio && model.brioLiveLabel != nil)
                Text("\(state.mark) \(id.displayName)")
                    .tag(id)
                    // After the tag, which makes it the view's label. As the
                    // `Text`'s own, it's lost when a tab changes or is chosen,
                    // and VoiceOver reads the mark.
                    .accessibilityLabel("\(id.displayName), \(state.label)")
            }
        }
        .pickerStyle(.tabs)
        .labelsHidden()
    }
}

/// A device's state as its tab shows it. A system tab draws text in one
/// colour and leaves out an image beside it, so the mark is a character whose
/// shape shows the state.
private enum TabState {
    case connected, live, away

    init(isPresent: Bool, isLive: Bool) {
        self = if isLive {
            .live
        } else if isPresent {
            .connected
        } else {
            .away
        }
    }

    var mark: String {
        switch self {
        case .connected: "●"
        case .live: "◉"
        case .away: "○"
        }
    }

    var label: String {
        switch self {
        case .connected: "connected"
        case .live: "live"
        case .away: "not connected"
        }
    }
}

extension AgentModel {
    /// Connected right now: an online mouse, or a plugged-in Brio.
    func isPresent(_ id: DeviceID) -> Bool {
        switch id {
        case .master, .anywhere: mouse(id)?.online == true
        case .brio: isBrioConnected
        }
    }

    func page(of id: DeviceID) -> DevicePageKind {
        DevicePageKind(id, isFound: id == .brio ? isBrioConnected : mouse(id) != nil)
    }

    /// How an online mouse reaches the Mac; `nil` for the camera, and for a
    /// mouse that's asleep or missing.
    func transport(of id: DeviceID) -> Transport? {
        guard id != .brio, let mouse = mouse(id), mouse.online else { return nil }
        return mouse.transport
    }

    /// A few words on the device's state, with what to do about a missing
    /// mouse.
    func status(of id: DeviceID) -> String {
        switch id {
        case .master, .anywhere:
            guard let mouse = mouse(id) else {
                guard connection.isConnected else { return "Waiting for Emmex Agent" }
                guard permissions?.inputMonitoring != false else { return "Waiting for Input Monitoring" }
                return id == .anywhere ? "Not found. Is it on and paired?" : "Not found. Check the Bolt receiver."
            }
            guard mouse.online else { return "Asleep" }
            return mouse.battery?.label ?? "Connected"
        case .brio:
            switch brio {
            case .none: return "Checking…"
            case .some(.none): return "Not connected"
            case .some(.some): return brioLiveLabel ?? "Connected over USB"
            }
        }
    }
}
