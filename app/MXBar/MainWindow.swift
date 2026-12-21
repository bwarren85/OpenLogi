import AppKit
import SwiftUI

/// Sidebar of the three devices; the detail shows the selected one.
struct MainWindow: View {
    @Environment(AgentModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let selection = model.selection
        NavigationSplitView {
            List(DeviceID.allCases, selection: $model.selection) { id in
                DeviceRow(id: id)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
        } detail: {
            if selection == .brio, model.isBrioConnected, let camera = model.camera {
                CameraPanelView()
                    .environment(camera)
                    .environment(model.preview)
                    .navigationTitle(DeviceID.brio.displayName)
            } else if let selection, model.mouse(selection) != nil, let pointer = model.pointers[selection],
                      let buttons = model.buttons[selection] {
                MousePanelView(id: selection)
                    .environment(pointer)
                    .environment(buttons)
            } else if let selection {
                DeviceDetail(id: selection)
            } else {
                ContentUnavailableView("Select a device", systemImage: "sidebar.left")
            }
        }
    }
}

private struct DeviceRow: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID

    var body: some View {
        HStack(spacing: 10) {
            icon
                .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(id.displayName)
                Text(subtitle)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }

    /// The device's render when one is cached, its symbol otherwise. Dimmed
    /// while the device isn't connected.
    @ViewBuilder private var icon: some View {
        if let image = model.images?[id] {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .opacity(isPresent ? 1 : 0.6)
                .accessibilityHidden(true)
        } else {
            Image(systemName: id.systemImage)
                .font(.title3)
                .foregroundStyle(isPresent ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .accessibilityHidden(true)
        }
    }

    /// Connected right now: an online mouse, or a plugged-in Brio.
    private var isPresent: Bool {
        switch id {
        case .master, .anywhere: model.mouse(id)?.online == true
        case .brio: model.isBrioConnected
        }
    }

    private var subtitle: String {
        switch id {
        case .master, .anywhere:
            guard let mouse = model.mouse(id) else {
                return model.connection.isConnected ? "Not found" : "Agent not running"
            }
            guard mouse.online else { return "Asleep" }
            return [mouse.battery?.label, mouse.transport.label].compactMap(\.self).joined(separator: " · ")
        case .brio:
            switch model.brio {
            case .none: return "Checking…"
            case .some(.none): return "Not connected"
            case .some(.some): return model.brioStatus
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
