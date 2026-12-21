import SwiftUI

/// The menu bar panel: both mice at a glance, the Brio with its profile and
/// field of view, and the floating preview one click away.
struct MenuBarContent: View {
    @Environment(AgentModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !model.connection.isConnected {
                AgentNotice(state: model.connection)
            }
            VStack(spacing: 2) {
                MouseRow(id: .master, open: open)
                MouseRow(id: .anywhere, open: open)
            }
            .card(padding: 6)
            BrioCard(open: open)
            Divider()
                .padding(.horizontal, 4)
            HStack(spacing: 14) {
                Button("Open MXBar") { open(nil) }
                Button("Settings…") {
                    dismiss()
                    openSettings()
                    NSApplication.shared.activate()
                }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 6)
        }
        .padding(10)
        .frame(width: 340)
    }

    /// Open the main window, at `device` when one is given.
    private func open(_ device: DeviceID?) {
        if let device { model.selection = device }
        dismiss()
        openWindow(id: "main")
        NSApplication.shared.activate()
    }
}

/// Why the mice can't be shown, and what to do.
private struct AgentNotice: View {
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
        .card(padding: 10)
        .accessibilityElement(children: .combine)
    }
}

/// One mouse: tile, name, how it's connected, and its battery. Clicking it
/// opens its page.
private struct MouseRow: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID
    let open: (DeviceID?) -> Void
    @State private var hovering = false

    var body: some View {
        let mouse = model.mouse(id)
        Button { open(id) } label: {
            HStack(spacing: 10) {
                DeviceTile(id: id, size: 30, isPresent: mouse?.online == true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(id.displayName)
                    Text(subtitle(mouse))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if let mouse, mouse.online, let battery = mouse.battery {
                    BatteryMeter(battery: battery)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(hovering ? AnyShapeStyle(.fill.quaternary) : AnyShapeStyle(.clear),
                        in: .rect(cornerRadius: 8, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Open \(id.displayName)'s settings")
    }

    private func subtitle(_ mouse: Mouse?) -> String {
        guard let mouse else {
            return model.connection.isConnected ? "Off or out of range" : "Waiting for the agent"
        }
        return mouse.online ? mouse.transport.label : "Asleep or out of range"
    }
}

/// The Brio: its state, profile buttons, field of view and the preview.
private struct BrioCard: View {
    @Environment(AgentModel.self) private var model
    let open: (DeviceID?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                DeviceTile(id: .brio, size: 30, isPresent: model.isBrioConnected)
                VStack(alignment: .leading, spacing: 1) {
                    Text(DeviceID.brio.displayName)
                    Text(model.isBrioConnected ? activeProfileName : "Not connected")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if model.isBrioConnected {
                    PreviewButton()
                }
            }
            .contentShape(.rect)
            .onTapGesture { open(.brio) }
            if model.isBrioConnected, let camera = model.camera, let panel = camera.panel {
                FlowLayout(spacing: 6) {
                    ForEach(panel.profiles, id: \.id) { profile in
                        Chip(title: profile.displayName,
                             isSelected: panel.activeProfile == profile.id) {
                            camera.applyProfile(profile.id)
                        }
                    }
                }
                Picker("Field of view", selection: Binding {
                    panel.fov
                } set: { if let fov = $0 { camera.setFov(fov) } }) {
                    ForEach([Fov.wide, .medium, .narrow], id: \.self) { fov in
                        Text(fov.label).tag(Optional(fov))
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .disabled(panel.fov == nil)
                .help("Field of view")
            }
        }
        .card()
    }

    private var activeProfileName: String {
        guard let panel = model.camera?.panel else { return "Connected" }
        guard let active = panel.activeProfile,
              let profile = panel.profiles.first(where: { $0.id == active }) else { return "Custom settings" }
        return profile.displayName
    }
}

/// Shows or hides the floating preview, with its shortcut.
private struct PreviewButton: View {
    @Environment(FloatingPreview.self) private var floating

    var body: some View {
        Button {
            floating.toggle()
        } label: {
            Label(floating.isShown ? "Hide Preview" : "Preview",
                  systemImage: floating.isShown ? "pip.exit" : "pip.enter")
        }
        .controlSize(.small)
        .help(floating.shortcut.map { "Show or hide the floating preview (\($0.label))" }
              ?? "Show or hide the floating preview")
    }
}
