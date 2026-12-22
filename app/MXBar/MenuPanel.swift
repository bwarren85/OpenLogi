import SwiftUI

/// The menu bar panel: how you look, the light on you, and a word about a
/// mouse that's running out. Reads the app's models and hands plain values to
/// `MenuPanelLayout`.
struct MenuPanel: View {
    @Environment(AgentModel.self) private var model
    @Environment(FloatingPreview.self) private var floating
    @Environment(LoginItems.self) private var loginItems
    @Environment(KeyLightModel.self) private var light
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        MenuPanelLayout(
            camera: model.panelCamera,
            popOut: PopOut(isShown: floating.isShown, shortcut: floating.shortcut?.label,
                           toggle: floating.toggle),
            light: light,
            warning: PanelWarning.first(connection: model.connection, permissions: model.permissions,
                                        loginItems: loginItems),
            mice: model.panelMice,
            showProblem: {
                // The home page has the whole story and the buttons.
                model.selection = nil
                openMainWindow()
            },
            openMainWindow: openMainWindow,
            openSettings: {
                dismiss()
                openSettings()
                NSApplication.shared.activate()
            },
            video: { LivePreview() })
            .environment(model.preview)
            .onAppear { loginItems.refresh() }
    }

    private func openMainWindow() {
        dismiss()
        openWindow(id: MXBarApp.mainWindowID)
        NSApplication.shared.activate()
    }
}

// MARK: What it shows

/// What the top of the panel has to show.
enum PanelCamera: Equatable {
    /// The first scan for the camera hasn't finished.
    case searching
    case notConnected
    /// The preview is explaining why there's no picture, so nothing is drawn
    /// over it.
    case message
    /// A picture, or one about to start. `status` says who the camera is
    /// streaming to; `nil` while it isn't.
    case picture(status: String?)
}

/// The floating preview's button.
struct PopOut {
    let isShown: Bool
    /// As menus show it, such as "⌃⌥⌘P".
    let shortcut: String?
    let toggle: () -> Void
}

/// A connected mouse, for its battery.
struct PanelMouse: Identifiable {
    let id: DeviceID
    let battery: Battery

    /// Enough to tell the two mice apart.
    var shortName: String {
        switch id {
        case .master: "Master 4"
        case .anywhere: "Anywhere 3S"
        case .brio: id.displayName
        }
    }
}

extension AgentModel {
    fileprivate var panelCamera: PanelCamera {
        guard let brio else { return .searching }
        guard brio != nil else { return .notConnected }
        switch preview.status {
        case .needsAccess, .denied, .unavailable, .failed: return .message
        // The stream is counted before the preview says it's running, so
        // until then it can't be told from another app's.
        case .idle, .starting: return .picture(status: nil)
        // `sharesCamera` is as of the preview's start, the only time MXBar
        // can tell its own use of the camera from another app's.
        case .running:
            return .picture(status: preview.sharesCamera ? "In use by another app" : brioLiveLabel)
        }
    }

    /// The mice that are online and have reported a battery.
    fileprivate var panelMice: [PanelMouse] {
        DeviceID.shown.compactMap { id in
            guard let mouse = mouse(id), mouse.online, let battery = mouse.battery else { return nil }
            return PanelMouse(id: id, battery: battery)
        }
    }
}

enum PanelWarning {
    /// The problem to mention, causes before their effects, in a few words;
    /// `nil` when there's none. Connecting isn't a problem yet.
    @MainActor
    static func first(connection: ConnectionState, permissions: AgentPermissions?,
                      loginItems: LoginItems) -> String? {
        if loginItems.agentNeedsApproval { return "MXBar needs to be allowed in Login Items" }
        if loginItems.agentSetupProblem != nil { return "MXBar Agent couldn't be set up" }
        switch connection {
        case .connected: return permissions?.notice?.title
        case .connecting: return nil
        case .agentNotRunning: return "MXBar Agent isn't running"
        case .agentOutdated: return "MXBar Agent is older than MXBar"
        case .appOutdated: return "MXBar is older than MXBar Agent"
        case .failed: return "MXBar can't reach its agent"
        }
    }
}

// MARK: Layout

/// The panel from plain values, so every state can be previewed. `video` is
/// the live preview, or a stand-in for it.
struct MenuPanelLayout<Video: View>: View {
    let camera: PanelCamera
    let popOut: PopOut
    let light: KeyLightModel
    let warning: String?
    let mice: [PanelMouse]
    let showProblem: () -> Void
    let openMainWindow: () -> Void
    let openSettings: () -> Void
    @ViewBuilder let video: Video

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelCameraView(camera: camera, popOut: popOut) { video }
            KeyLightSection(light: light)
            if let warning {
                WarningLine(message: warning, action: showProblem)
            }
            if !mice.isEmpty {
                MouseBatteries(mice: mice)
                    .padding(.horizontal, Design.cardPadding)
            }
            Divider()
                .padding(.horizontal, Design.cardPadding)
            HStack(spacing: 14) {
                Button("Open MXBar", action: openMainWindow)
                Button("Settings…", action: openSettings)
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, Design.cardPadding)
            .padding(.bottom, 2)
        }
        .padding(10)
        .frame(width: 360)
        // Offered too little height, the picture would shrink to fit it.
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The picture with its status and pop-out button over it, or one quiet row
/// when there's no camera to show.
private struct PanelCameraView<Video: View>: View {
    let camera: PanelCamera
    let popOut: PopOut
    @ViewBuilder let video: Video

    var body: some View {
        switch camera {
        case .searching:
            NoCameraRow(title: "Looking for the MX Brio…")
        case .notConnected:
            NoCameraRow(title: "MX Brio isn't connected",
                        detail: "The preview starts when it's back.")
        // One case, so the video keeps its identity, and the camera keeps
        // running, whatever is drawn over it.
        case .message, .picture:
            video
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay(alignment: .bottom) { controls }
                .clipShape(.rect(cornerRadius: Design.cardRadius, style: .continuous))
        }
    }

    @ViewBuilder private var controls: some View {
        if case .picture(let status) = camera {
            HStack(spacing: 8) {
                if let status {
                    HStack(spacing: 6) {
                        StatusDot(isPresent: true, isLive: true)
                        Text(status)
                    }
                    .previewCapsule()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Camera")
                    .accessibilityValue(status)
                }
                Spacer(minLength: 0)
                PopOutButton(popOut: popOut)
            }
            .lineLimit(1)
            .padding(8)
        }
    }
}

private struct PopOutButton: View {
    let popOut: PopOut

    var body: some View {
        Button(action: popOut.toggle) {
            HStack(spacing: 6) {
                Image(systemName: popOut.isShown ? "pip.exit" : "pip.enter")
                Text(popOut.isShown ? "Put Back" : "Pop Out")
                if let shortcut = popOut.shortcut {
                    Text(shortcut)
                        .foregroundStyle(.secondary)
                }
            }
            .previewCapsule()
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(popOut.isShown ? "Hide the floating preview" : "Show the preview in a floating window")
        .accessibilityLabel(popOut.isShown ? "Put Back Preview" : "Pop Out Preview")
    }
}

private extension View {
    /// Something drawn over the picture.
    func previewCapsule() -> some View {
        self
            .font(.callout)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(.regularMaterial, in: .capsule)
    }
}

private struct NoCameraRow: View {
    let title: String
    var detail: String?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "web.camera")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// One line about a problem. The window it opens has the details.
private struct WarningLine: View {
    let message: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                Text(message)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, Design.cardPadding)
            .padding(.vertical, 9)
            .background(hovering ? AnyShapeStyle(.fill.tertiary) : AnyShapeStyle(.fill.quaternary),
                        in: .rect(cornerRadius: Design.cardRadius, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Open MXBar to fix this")
        .accessibilityLabel("Problem: \(message)")
        .accessibilityHint("Opens MXBar")
    }
}

/// The connected mice's batteries: quiet until one is nearly empty.
private struct MouseBatteries: View {
    let mice: [PanelMouse]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(mice) { mouse in
                MouseBattery(mouse: mouse, isNamed: mice.count > 1)
                if mouse.id != mice.last?.id {
                    Spacer(minLength: 0)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One mouse's battery, by symbol when it's the only mouse and by name when
/// it isn't. Nearly empty, it says so on a red fill.
private struct MouseBattery: View {
    let mouse: PanelMouse
    let isNamed: Bool

    var body: some View {
        let isLow = mouse.battery.isNearlyEmpty
        HStack(spacing: 6) {
            if isNamed {
                Text(mouse.shortName)
            } else {
                Image(systemName: mouse.id.systemImage)
            }
            if isLow {
                Text(isNamed ? "Low" : "Battery low")
                    .fontWeight(.semibold)
            }
            BatteryMeter(battery: mouse.battery)
        }
        .font(.callout)
        // The second style is the percentage's, too faint on red as it is.
        .foregroundStyle(isLow ? .primary : .secondary, isLow ? .primary : .secondary)
        .fixedSize()
        .padding(.vertical, 4)
        // Reaches past the text, which stays in line with the rows around it.
        .background {
            if isLow {
                Capsule().fill(.red.opacity(0.22))
                    .padding(.horizontal, -9)
            }
        }
        .help("\(mouse.id.displayName) battery")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(mouse.id.displayName) battery")
        .accessibilityValue(isLow ? "\(mouse.battery.label), low" : mouse.battery.label)
    }
}

private extension Battery {
    /// Where the meter turns red. A charging mouse isn't about to die.
    var isNearlyEmpty: Bool { fraction < 0.15 && power != .charging }
}
