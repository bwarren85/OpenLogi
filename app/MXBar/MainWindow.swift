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
            } else if let selection, let pointer = model.pointers[selection] {
                MousePanelView(id: selection)
                    .environment(pointer)
            } else if let selection {
                DeviceDetail(id: selection)
            } else {
                ContentUnavailableView("Select a device", systemImage: "sidebar.left")
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !model.connection.isConnected {
                ConnectionBanner(state: model.connection)
            }
        }
    }
}

private struct DeviceRow: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(id.displayName)
                Text(subtitle)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: id.systemImage)
                .foregroundStyle(isPresent ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
        }
        .padding(.vertical, 2)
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
            if let mouse = model.mouse(id) {
                mouse.statusLine
            } else {
                model.connection.isConnected ? "Not found" : "Unavailable"
            }
        case .brio:
            switch model.brio {
            case .none: "Checking…"
            case .some(.none): "Not connected"
            case .some(.some): "Connected"
            }
        }
    }
}

private struct DeviceDetail: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID

    var body: some View {
        Form {
            switch id {
            case .master, .anywhere:
                if let mouse = model.mouse(id) {
                    LabeledContent("Status", value: mouse.online ? "Connected" : "Not connected")
                    LabeledContent("Connection", value: mouse.transport.label)
                    LabeledContent("Battery") {
                        if let battery = mouse.battery, mouse.online {
                            Label(battery.label, systemImage: battery.systemImage)
                                .monospacedDigit()
                        } else {
                            Text("—")
                        }
                    }
                } else if model.connection.isConnected {
                    LabeledContent("Status", value: "The agent hasn't seen this mouse")
                } else {
                    LabeledContent("Status", value: "Waiting for the OpenLogi agent")
                }
            case .brio:
                LabeledContent("Status", value: "Not connected")
            }
        }
        .formStyle(.grouped)
        .navigationTitle(id.displayName)
    }
}

private struct ConnectionBanner: View {
    let state: ConnectionState

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.summary)
                if let recovery = state.recovery {
                    Text(recovery)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
        .accessibilityElement(children: .combine)
    }
}
