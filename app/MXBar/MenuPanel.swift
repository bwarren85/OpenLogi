import AVFoundation
import SwiftUI

/// The menu bar panel: how you look, the light on you, and a word about a
/// mouse that's running out. Reads the app's models and hands plain values to
/// `MenuPanelLayout`.
struct MenuPanel: View {
    /// Closes the panel and does what the entry says.
    let choose: (StatusMenuEntry) -> Void
    @Environment(AgentModel.self) private var model
    @Environment(FloatingPreview.self) private var floating
    @Environment(LoginItems.self) private var loginItems
    @Environment(KeyLightModel.self) private var light

    var body: some View {
        MenuPanelLayout(
            camera: model.panelCamera,
            popOut: PopOut(isShown: floating.isShown, shortcut: floating.shortcut?.label,
                           toggle: floating.toggle),
            light: light,
            warning: PanelWarning.first(connection: model.connection, permissions: model.permissions,
                                        loginItems: loginItems),
            mice: PanelMouse.connected(model.mouse),
            // The window's banner has the whole story and the buttons, on
            // whichever device it's showing.
            showProblem: { choose(.openMXBar) },
            choose: choose,
            video: { LivePreview() })
            .environment(model.preview)
            .onAppear { loginItems.refresh() }
            .onDisappear { light.panelClosed() }
    }
}

// MARK: What it shows

/// The floating preview's button.
struct PopOut {
    let isShown: Bool
    /// As menus show it, such as "⌃⌥⌘P".
    let shortcut: String?
    let toggle: () -> Void
}

extension AgentModel {
    fileprivate var panelCamera: PanelCamera {
        let phase: PanelCamera.Preview = switch preview.status {
        case .needsAccess, .denied, .unavailable, .failed: .explaining
        case .idle: .idle
        case .starting: .starting
        case .running: .running
        }
        // Only read, never asked for: the preview does the asking.
        let hasAccess = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        return PanelCamera(isFound: brio.map { $0 != nil }, preview: phase, hasAccess: hasAccess,
                           sharesCamera: preview.sharesCamera, isStreaming: cameraLive.isStreaming)
    }
}

enum PanelWarning {
    /// The problem to mention, causes before their effects, in a few words;
    /// `nil` when there's none. Connecting isn't a problem yet.
    @MainActor
    static func first(connection: ConnectionState, permissions: AgentPermissions?,
                      loginItems: LoginItems) -> String? {
        if loginItems.agentNeedsApproval { return "Emmex needs to be allowed in Login Items" }
        if loginItems.agentSetupProblem != nil { return "Emmex Agent couldn't be set up" }
        switch connection {
        case .connected: return permissions?.notice?.title
        case .connecting: return nil
        case .agentNotRunning: return "Emmex Agent isn't running"
        case .agentOutdated: return "Emmex Agent is older than Emmex"
        case .appOutdated: return "Emmex is older than Emmex Agent"
        case .failed: return "Emmex can't reach its agent"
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
    let choose: (StatusMenuEntry) -> Void
    @ViewBuilder let video: Video

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelCameraView(camera: camera, popOut: popOut) { video }
            KeyLightSection(light: light)
            if let warning {
                WarningLine(message: warning, action: showProblem)
            }
            HStack(spacing: 12) {
                MouseBatteries(mice: mice)
                MoreMenu(choose: choose)
            }
            .padding(.horizontal, Design.cardPadding)
        }
        .padding(10)
        .frame(width: 360)
        // Offered too little height, the picture would shrink to fit it.
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The picture, clear, with one row under it for its status and the pop-out
/// button, or one quiet row when there's no camera to show.
private struct PanelCameraView<Video: View>: View {
    let camera: PanelCamera
    let popOut: PopOut
    @ViewBuilder let video: Video
    @Environment(\.showsLivePreview) private var isShowing
    /// What `camera` last was while the panel was showing.
    @State private var lastShown: PanelCamera?

    /// A closing panel lets the camera go as it fades, which `camera` then
    /// reports as a preview that's about to start. What was there stays
    /// until it's gone, so nothing is said, and nothing moves, on the way out.
    private var shown: PanelCamera { isShowing ? camera : lastShown ?? camera }

    var body: some View {
        content
            .onChange(of: isShowing ? camera : nil, initial: true) { _, showing in
                if let showing { lastShown = showing }
            }
    }

    @ViewBuilder private var content: some View {
        switch shown {
        case .searching:
            NoCameraRow(title: "Looking for the MX Brio…")
        case .notConnected:
            NoCameraRow(title: "MX Brio isn't connected",
                        detail: "The preview starts when it's back.")
        // One case with the video first in it, so the video keeps its
        // identity, and the camera keeps running, as the row comes and goes.
        case .message, .picture:
            VStack(spacing: 0) {
                video
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: Design.cardRadius, style: .continuous))
                // The preview's own message has its button; it needs no row.
                if case .picture(let status) = shown {
                    PictureStatusRow(status: status, popOut: popOut)
                }
            }
        }
    }
}

/// Under the picture: what the camera is doing at the leading side, and the
/// floating preview's button at the trailing side.
private struct PictureStatusRow: View {
    let status: PanelCamera.PictureStatus
    let popOut: PopOut

    /// As tall as this with nothing to say, so the panel keeps its height
    /// from starting to live. With the gap above it, 36 pt in all.
    private static let height: CGFloat = 30
    /// Evens the space over the button with the space under it, which the
    /// panel's own spacing adds to.
    private static let gapAbove: CGFloat = 6

    var body: some View {
        HStack(spacing: 8) {
            if let label = status.label {
                HStack(spacing: 6) {
                    if status.marksStream { StatusDot() }
                    Text(label)
                }
                // The button gives way first: see `PopOutButton`.
                .layoutPriority(2)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Camera")
                .accessibilityValue(label)
            }
            Spacer(minLength: 0)
            PopOutButton(popOut: popOut)
                // Ahead of the spacer, which would otherwise be offered half
                // of what's left and leave the button its shortest form.
                .layoutPriority(1)
        }
        .font(.callout)
        .lineLimit(1)
        .frame(minHeight: Self.height)
        .padding(.top, Self.gapAbove)
        // The words line up with the cards' contents; the button's capsule
        // reaches a little past them.
        .padding(.leading, Design.cardPadding)
        .padding(.trailing, 8)
    }
}

/// Shows or puts back the floating preview. Where there's no room it drops
/// its shortcut, then its name: the status beside it stays whole.
private struct PopOutButton: View {
    let popOut: PopOut
    @State private var hovering = false

    var body: some View {
        Button(action: popOut.toggle) {
            ViewThatFits(in: .horizontal) {
                label(shortcut: popOut.shortcut)
                label(shortcut: nil)
                symbol
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(hovering ? AnyShapeStyle(.fill.secondary) : AnyShapeStyle(.fill.tertiary), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(popOut.isShown ? "Put Back Preview" : "Pop Out Preview")
    }

    /// With the shortcut, which the button itself may have had no room for,
    /// and which VoiceOver doesn't hear from its name.
    private var help: String {
        let action = popOut.isShown ? "Hide the floating preview" : "Show the preview in a floating window"
        return popOut.shortcut.map { "\(action) (\($0))" } ?? action
    }

    private var symbol: some View {
        Image(systemName: popOut.isShown ? "pip.exit" : "pip.enter")
    }

    private func label(shortcut: String?) -> some View {
        HStack(spacing: 6) {
            symbol
            Text(popOut.isShown ? "Put Back" : "Pop Out")
            if let shortcut {
                Text(shortcut)
                    .foregroundStyle(.secondary)
            }
        }
        .fixedSize()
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
        .help("Open Emmex to fix this")
        .accessibilityLabel("Problem: \(message)")
        .accessibilityHint("Opens Emmex")
    }
}

/// The icon's right-click menu again, for whoever wouldn't think to right
/// click, or can't.
private struct MoreMenu: View {
    let choose: (StatusMenuEntry) -> Void

    var body: some View {
        Menu {
            ForEach(StatusMenuEntry.allCases, id: \.self) { entry in
                if entry.startsGroup { Divider() }
                Button(entry.title) { choose(entry) }
                    .keyboardShortcut(entry.commandKey.map { KeyboardShortcut(KeyEquivalent($0)) })
            }
        } label: {
            Image(systemName: "ellipsis")
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 20)
                .contentShape(.rect)
        }
        .menuStyle(.button)
        // No border either way, but the borderless style draws the dots in its
        // own, louder colour.
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        // Lines the dots up with the edge of the rows above.
        .padding(.trailing, -5)
        .help("Open Emmex, Settings and Quit")
        .accessibilityLabel("More")
    }
}

/// The connected mice's batteries: quiet until one is nearly empty.
private struct MouseBatteries: View {
    let mice: [PanelMouse]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(mice) { mouse in
                MouseBattery(mouse: mouse, isNamed: mice.needNames)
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
            if isLow, isNamed {
                // Two mice and the More button leave no room for a bar here.
                Text(mouse.battery.charge)
                    .monospacedDigit()
            } else {
                BatteryMeter(battery: mouse.battery)
            }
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
