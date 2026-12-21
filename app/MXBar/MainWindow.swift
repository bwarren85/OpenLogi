import SwiftUI

/// Sidebar of the three devices; the detail shows the selected one.
struct MainWindow: View {
    @Environment(AgentModel.self) private var model
    @State private var selection: DeviceID? = .master

    var body: some View {
        NavigationSplitView {
            List(DeviceID.allCases, selection: $selection) { id in
                DeviceRow(id: id)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
        } detail: {
            if let selection {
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
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: id.systemImage)
        }
        .padding(.vertical, 2)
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
                if case .some(.some(let brio)) = model.brio {
                    LabeledContent("Status", value: "Connected")
                    LabeledContent("Name", value: brio.name)
                } else {
                    LabeledContent("Status", value: "Not connected")
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(id.displayName)
    }
}

private struct ConnectionBanner: View {
    let state: ConnectionState

    var body: some View {
        Label(state.summary, systemImage: "exclamationmark.triangle")
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(.bar)
    }
}
