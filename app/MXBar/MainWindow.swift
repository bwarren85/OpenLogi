import AppKit
import SwiftUI

/// A home page of the three devices; clicking one opens its page, and the
/// toolbar's back button returns. The menu bar and ⌘1–3 open a page directly.
struct MainWindow: View {
    @Environment(AgentModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: Binding {
            model.selection.map { [$0] } ?? []
        } set: { path in
            model.selection = path.last
        }) {
            HomeView()
                .navigationDestination(for: DeviceID.self) { id in
                    DeviceView(id: id)
                }
        }
        .showsInDock()
    }
}

/// The page for one device: its settings when MXBar can reach it, otherwise
/// what's wrong.
private struct DeviceView: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID

    var body: some View {
        if id == .brio, model.isBrioConnected, let camera = model.camera {
            CameraPanelView()
                .environment(camera)
                .environment(model.preview)
                .navigationTitle(DeviceID.brio.displayName)
        } else if model.mouse(id) != nil, let pointer = model.pointers[id], let buttons = model.buttons[id] {
            MousePanelView(id: id)
                .environment(pointer)
                .environment(buttons)
        } else {
            DeviceDetail(id: id)
        }
    }
}

/// Every device as a card with its render, name and state.
private struct HomeView: View {
    var body: some View {
        ScrollView {
            // Side by side and centred, or stacked when the window is too
            // narrow for a row.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) { cards }
                VStack(spacing: 20) { cards }
            }
            .padding(32)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center)
        // No toolbar band: the page reads as one surface, like a device page.
        .scrollEdgeEffectHidden(true, for: .top)
        .navigationTitle("Devices")
        // A toolbar item keeps the title bar as tall as a device page's,
        // whose back button sits there, so the window controls don't jump.
        .toolbar(removing: .title)
        .toolbar {
            ToolbarSpacer(.flexible)
            ToolbarItem {
                SettingsLink {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("MXBar Settings")
            }
        }
    }

    private var cards: some View {
        ForEach(DeviceID.shown) { id in
            DeviceCard(id: id)
                .frame(width: 300)
        }
    }
}

private struct DeviceCard: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button { model.selection = id } label: {
            VStack(spacing: 18) {
                picture
                    .frame(height: 210)
                    .frame(maxWidth: .infinity)
                    .scaleEffect(hovering && !reduceMotion ? 1.03 : 1)
                VStack(spacing: 5) {
                    Text(id.displayName)
                        .font(.title3.weight(.semibold))
                    HStack(spacing: 6) {
                        StatusDot(isPresent: model.isPresent(id), isLive: id == .brio && model.brioLiveLabel != nil)
                        Text(model.status(of: id))
                            .lineLimit(1)
                        if let transport = model.transport(of: id) {
                            TransportBadge(transport: transport, size: 11)
                        }
                    }
                    .foregroundStyle(.secondary)
                    .font(.callout)
                    .monospacedDigit()
                }
            }
            .padding(.vertical, 28)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
            .background(hovering ? AnyShapeStyle(.fill.tertiary) : AnyShapeStyle(.fill.quaternary),
                        in: .rect(cornerRadius: Design.cardRadius, style: .continuous))
            .contentShape(.rect(cornerRadius: Design.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .accessibilityLabel([id.displayName, model.status(of: id), model.transport(of: id)?.label]
            .compactMap(\.self).joined(separator: ", "))
        .accessibilityHint("Shows its settings")
    }

    /// The render when one is cached, the device's symbol otherwise. Dimmed
    /// while the device isn't connected.
    @ViewBuilder private var picture: some View {
        if let image = model.images?[id] {
            DeviceRender(image: image)
                // The camera is wide and short; held narrower it weighs about
                // the same as the mice beside it.
                .frame(maxWidth: id == .brio ? 210 : nil)
                .opacity(model.isPresent(id) ? 1 : 0.55)
        } else {
            Image(systemName: id.systemImage)
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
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

    /// How an online mouse reaches the Mac; `nil` for the camera, and for a
    /// mouse that's asleep or missing.
    func transport(of id: DeviceID) -> Transport? {
        guard id != .brio, let mouse = mouse(id), mouse.online else { return nil }
        return mouse.transport
    }

    /// One line on the device's state, for its card.
    func status(of id: DeviceID) -> String {
        switch id {
        case .master, .anywhere:
            guard let mouse = mouse(id) else {
                return connection.isConnected ? "Not found" : "Agent not running"
            }
            guard mouse.online else { return "Asleep" }
            return mouse.battery?.label ?? "Connected"
        case .brio:
            switch brio {
            case .none: return "Checking…"
            case .some(.none): return "Not connected"
            case .some(.some): return brioStatus
            }
        }
    }
}

/// A device MXBar can't show settings for: what's wrong and what to do.
private struct DeviceDetail: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID

    var body: some View {
        DevicePage {
            switch id {
            case .master, .anywhere:
                MouseHeader(id: id, mouse: model.mouse(id))
                if !model.connection.isConnected {
                    NoticeCard(title: model.connection.summary,
                               message: model.connection.recovery ?? "",
                               systemImage: "exclamationmark.triangle.fill",
                               tint: .yellow)
                } else if model.mouse(id) == nil {
                    NoticeCard(title: "MXBar hasn't found this mouse",
                               message: id == .anywhere
                                ? "Turn it on, or pair it in System Settings › Bluetooth. It shows up here on its own."
                                : "Turn it on and check the Logi Bolt receiver is plugged in. It shows up here on its own.",
                               systemImage: "magnifyingglass",
                               action: recovery)
                }
            case .brio:
                DeviceHeader(id: .brio, isPresent: false, status: "Not connected")
                NoticeCard(title: "Plug in the MX Brio",
                           message: "Connect it over USB. MXBar puts its profile back on as soon as it's plugged in.",
                           systemImage: "cable.connector")
            }
        }
        .navigationTitle(id.displayName)
    }

    /// The Anywhere 3S pairs over Bluetooth, so its notice opens the pane.
    private var recovery: (title: String, perform: () -> Void)? {
        guard id == .anywhere else { return nil }
        return (title: "Open Bluetooth Settings", perform: Self.openBluetoothSettings)
    }

    private static func openBluetoothSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") else { return }
        NSWorkspace.shared.open(url)
    }
}
