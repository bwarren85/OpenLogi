import SwiftUI

/// The menu bar panel: the connected mice at a glance, the Brio with its
/// profile and field of view, and the floating preview one click away.
/// Devices that aren't connected are left out.
struct MenuBarContent: View {
    @Environment(AgentModel.self) private var model
    @Environment(LoginItems.self) private var loginItems
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !model.connection.isConnected {
                AgentNotice(state: model.connection)
            }
            if let problem = loginItems.agentProblem {
                AgentSetupNoticeView(message: problem)
            }
            if let notice = model.permissions?.notice {
                PermissionNoticeView(notice: notice)
            }
            if loginItems.agentNeedsApproval {
                ApprovalNotice()
            }
            if !connectedMice.isEmpty {
                VStack(spacing: 2) {
                    ForEach(connectedMice) { id in
                        MouseRow(id: id, open: open)
                    }
                }
                .card(padding: 6)
            }
            if model.isBrioConnected {
                BrioCard(open: open)
            }
            if connectedMice.isEmpty, !model.isBrioConnected, model.connection.isConnected {
                Text("No devices connected")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 6)
            }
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
        .onAppear { loginItems.refresh() }
    }

    /// The mice that are online right now.
    private var connectedMice: [DeviceID] {
        DeviceID.shown.filter { $0 != .brio && model.mouse($0)?.online == true }
    }

    /// Open the main window, at `device` when one is given.
    private func open(_ device: DeviceID?) {
        if let device { model.selection = device }
        dismiss()
        openWindow(id: MXBarApp.mainWindowID)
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

/// macOS is waiting for the user to allow MXBar's login items.
private struct ApprovalNotice: View {
    @Environment(LoginItems.self) private var loginItems

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 6) {
                Text("MXBar needs to be allowed in Login Items")
                Text("Until then the mice keep their default buttons after you log in.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Open Login Items") { loginItems.openLoginItemsSettings() }
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 10)
    }
}

/// Registering MXBar Agent failed. The window's home page shows it too.
struct AgentSetupNoticeView: View {
    @Environment(LoginItems.self) private var loginItems
    let message: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 6) {
                Text("MXBar Agent couldn't be set up")
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Open Login Items") { loginItems.openLoginItemsSettings() }
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 10)
    }
}

/// A permission MXBar Agent lacks, and what to do about it. The window's home
/// page shows it too.
struct PermissionNoticeView: View {
    @Environment(AgentModel.self) private var model
    @Environment(\.openURL) private var openURL
    let notice: PermissionNotice

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 6) {
                Text(notice.title)
                Text(notice.message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if let url = notice.settingsURL {
                        Button("Open Privacy & Security") { openURL(url) }
                    }
                    if notice.kind == .accessibility {
                        Button("Ask Again") { model.askForAccessibility() }
                    }
                }
                .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 10)
    }
}

/// One connected mouse: picture, name, how it's connected, and its battery.
/// Clicking it opens its page.
private struct MouseRow: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID
    let open: (DeviceID?) -> Void
    @State private var hovering = false

    var body: some View {
        let mouse = model.mouse(id)
        Button { open(id) } label: {
            HStack(spacing: 10) {
                MenuDevicePicture(id: id)
                VStack(alignment: .leading, spacing: 1) {
                    Text(id.displayName)
                    if let mouse {
                        TransportBadge(transport: mouse.transport, size: 10)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                if let battery = mouse?.battery {
                    BatteryMeter(battery: battery)
                        .font(.callout)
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
}

/// The connected Brio: its profile buttons, field of view and the preview.
private struct BrioCard: View {
    @Environment(AgentModel.self) private var model
    let open: (DeviceID?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                BrioRow(open: open)
                PreviewButton()
            }
            if let camera = model.camera, let panel = camera.panel {
                FlowLayout(spacing: 6) {
                    ForEach(panel.profiles, id: \.id) { profile in
                        Chip(title: profile.displayName,
                             isSelected: panel.activeProfile == profile.id) {
                            camera.applyProfile(profile.id)
                        }
                    }
                }
                FovPicker(camera: camera, panel: panel)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help("Field of view")
            }
        }
        .card()
    }
}

/// The Brio's picture, name and status, which open its page.
private struct BrioRow: View {
    @Environment(AgentModel.self) private var model
    let open: (DeviceID?) -> Void
    @State private var hovering = false

    var body: some View {
        Button { open(.brio) } label: {
            HStack(spacing: 10) {
                MenuDevicePicture(id: .brio)
                VStack(alignment: .leading, spacing: 1) {
                    Text(DeviceID.brio.displayName)
                    HStack(spacing: 5) {
                        if model.brioLiveLabel != nil {
                            StatusDot(isPresent: true, isLive: true)
                        }
                        Text(model.brioStatus)
                            .lineLimit(1)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(hovering ? AnyShapeStyle(.fill.quaternary) : AnyShapeStyle(.clear),
                        in: .rect(cornerRadius: 8, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .padding(.horizontal, -6)
        .padding(.vertical, -5)
        .help("Open \(DeviceID.brio.displayName)'s settings")
    }
}

/// Shows or hides the floating preview, with its shortcut.
private struct PreviewButton: View {
    @Environment(FloatingPreview.self) private var floating

    var body: some View {
        Button {
            floating.toggle()
        } label: {
            HStack(spacing: 6) {
                Label(floating.isShown ? "Hide Preview" : "Preview",
                      systemImage: floating.isShown ? "pip.exit" : "pip.enter")
                if let shortcut = floating.shortcut {
                    Text(shortcut.label)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .controlSize(.small)
        .help(floating.shortcut.map { "Show or hide the floating preview (\($0.label))" }
              ?? "Show or hide the floating preview")
    }
}
