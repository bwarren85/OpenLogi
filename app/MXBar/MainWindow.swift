import AppKit
import SwiftUI

/// A home page of the three devices; clicking one opens its page, and the
/// toolbar's back button returns. The menu bar and ⌘1–3 open a page directly.
/// A mouse MXBar can't find has no page: if it goes away while its page is
/// open (a KVM switch), home shows until it's back, then the page returns. The
/// Brio's page stays, with only the light's settings until it's back.
struct MainWindow: View {
    @Environment(AgentModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: Binding {
            model.selection.flatMap { model.hasPage($0) ? [$0] : nil } ?? []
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

/// The page for one device.
private struct DeviceView: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID

    var body: some View {
        switch model.page(of: id) {
        // One case, so the light's settings keep their place, and a city
        // search or a selected point stays, when the camera comes or goes.
        case .camera, .cameraAway:
            CameraPanelView()
                .environment(model.camera)
                .environment(model.preview)
                .navigationTitle(DeviceID.brio.displayName)
        case .mouse:
            if let pointer = model.pointers[id], let buttons = model.buttons[id] {
                MousePanelView(id: id)
                    .environment(pointer)
                    .environment(buttons)
            }
        case nil:
            EmptyView()
        }
    }
}

/// MXBar's header, and every device as a card with its render, name and state.
private struct HomeView: View {
    @Environment(AgentModel.self) private var model
    @Environment(LoginItems.self) private var loginItems

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                HomeHeader()
                if let recovery = model.connection.recovery(agentIsRegistered: loginItems.agentIsRegistered) {
                    NoticeCard(title: model.connection.summary, message: recovery,
                               systemImage: "exclamationmark.triangle.fill", tint: .yellow)
                }
                if let problem = loginItems.agentSetupProblem {
                    AgentSetupNoticeView(message: problem)
                }
                if let notice = model.permissions?.notice {
                    PermissionNoticeView(notice: notice)
                }
                if loginItems.agentNeedsApproval {
                    ApprovalNotice()
                }
            }
            // Where a device page's header sits, so it doesn't move.
            .padding([.horizontal, .top], 24)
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
        }
        .onAppear {
            model.images?.retryMissing()
            loginItems.refresh()
        }
        // No toolbar band: the page reads as one surface, like a device page.
        .scrollEdgeEffectHidden(true, for: .top)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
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

/// MXBar's icon and name, laid out like a device page's header, and how many
/// devices are connected.
private struct HomeHeader: View {
    @Environment(AgentModel.self) private var model

    var body: some View {
        let connected = DeviceID.shown.count(where: model.isPresent)
        HStack(spacing: 16) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            PageTitle("MXBar")
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                StatusDot(isPresent: connected > 0)
                Text("\(connected) of \(DeviceID.shown.count) connected")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .font(.title3)
            .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Draws a card as it is. The plain style also dims a disabled one, which
/// would make a missing device's advice hard to read.
private struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// One device. Clicking it opens its page, if it has one.
private struct DeviceCard: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isHighlighted: Bool { hovering && model.hasPage(id) }

    var body: some View {
        Button { model.selection = id } label: {
            VStack(spacing: 18) {
                picture
                    .frame(height: 210)
                    .frame(maxWidth: .infinity)
                    .scaleEffect(isHighlighted && !reduceMotion ? 1.03 : 1)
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
            .background(isHighlighted ? AnyShapeStyle(.fill.tertiary) : AnyShapeStyle(.fill.quaternary),
                        in: .rect(cornerRadius: Design.cardRadius, style: .continuous))
            .contentShape(.rect(cornerRadius: Design.cardRadius, style: .continuous))
        }
        .buttonStyle(CardButtonStyle())
        .disabled(!model.hasPage(id))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHighlighted)
        .accessibilityLabel([id.displayName, model.status(of: id), model.transport(of: id)?.label]
            .compactMap(\.self).joined(separator: ", "))
        .accessibilityHint(model.hasPage(id) ? "Shows its settings" : "")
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

    func page(of id: DeviceID) -> DevicePageKind? {
        DevicePageKind(id, isFound: id == .brio ? isBrioConnected : mouse(id) != nil)
    }

    func hasPage(_ id: DeviceID) -> Bool { page(of: id) != nil }

    /// How an online mouse reaches the Mac; `nil` for the camera, and for a
    /// mouse that's asleep or missing.
    func transport(of id: DeviceID) -> Transport? {
        guard id != .brio, let mouse = mouse(id), mouse.online else { return nil }
        return mouse.transport
    }

    /// One line on the device's state, for its card, with what to do about a
    /// missing one.
    func status(of id: DeviceID) -> String {
        switch id {
        case .master, .anywhere:
            guard let mouse = mouse(id) else {
                guard connection.isConnected else { return "Waiting for MXBar Agent" }
                guard permissions?.inputMonitoring != false else { return "Waiting for Input Monitoring" }
                return id == .anywhere ? "Not found. Is it on and paired?" : "Not found. Check the Bolt receiver."
            }
            guard mouse.online else { return "Asleep" }
            return mouse.battery?.label ?? "Connected"
        case .brio:
            switch brio {
            case .none: return "Checking…"
            case .some(.none): return "Not connected. Plug it in over USB."
            case .some(.some): return brioStatus
            }
        }
    }
}
