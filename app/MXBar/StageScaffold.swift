import SwiftUI

/// The shape every device's page shares: the device on a stage, its settings
/// in glass panels at the trailing edge, a bar under the stage and a banner
/// over it when something's wrong.
///
/// There is one stage, in every layout: only the space around it changes, so a
/// live picture on it keeps running through a resize and as the panels come
/// and go.
struct StageScaffold<Backdrop: View, Stage: View, BottomBar: View, PanelHeader: View, Panels: View>: View {
    private let hasPanels: Bool
    /// What the panels' header is for, when there is one: the settings are
    /// then one inspector, with `panels` as the section under the header.
    private let section: AnyHashable?
    private let panelHeader: PanelHeader
    private let deviceNotices: [WindowNotice]
    private let dismiss: (WindowNotice) -> Void
    private let backdrop: Backdrop
    private let stage: Stage
    private let bottomBar: BottomBar
    private let panels: Panels

    @AppStorage(PanelsToggle.key) private var panelsHidden = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Between the stage and the window's edges, the panels, the banner and
    /// the bottom bar.
    private static var margin: CGFloat { 24 }
    /// Between the panels and the window's edge.
    private static var panelInset: CGFloat { 16 }
    /// What the panels take from the window's trailing edge.
    private static var panelsWidth: CGFloat { Design.panelColumnWidth + panelInset }

    /// The settings as one inspector: `panelHeader` stays put, and `panels`
    /// is the section `section` names, scrolling under it.
    init(deviceNotices: [WindowNotice],
         dismiss: @escaping (WindowNotice) -> Void,
         section: some Hashable,
         @ViewBuilder backdrop: () -> Backdrop,
         @ViewBuilder stage: () -> Stage,
         @ViewBuilder bottomBar: () -> BottomBar,
         @ViewBuilder panelHeader: () -> PanelHeader,
         @ViewBuilder panels: () -> Panels) {
        hasPanels = true
        self.deviceNotices = deviceNotices
        self.dismiss = dismiss
        self.section = AnyHashable(section)
        self.backdrop = backdrop()
        self.stage = stage()
        self.bottomBar = bottomBar()
        self.panelHeader = panelHeader()
        self.panels = panels()
    }

    var body: some View {
        GeometryReader { window in
            let layout = StageLayout(windowWidth: window.size.width, panelsShown: hasPanels && !panelsHidden)
            stageArea(layout.panels)
                .padding(.trailing, layout.panels == .beside ? Self.panelsWidth : 0)
                .overlay(alignment: .trailing) {
                    if layout.panels != .hidden {
                        column
                            .padding(.trailing, Self.panelInset)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .background { backdrop.ignoresSafeArea() }
                // Under the backdrop, so an opaque one hides it.
                .stillLightBehindPanels()
                // Outside the light, so it fades as the column slides.
                .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: panelsHidden)
        }
    }

    @ViewBuilder private var column: some View {
        if let section {
            InspectorColumn(section: section) { panelHeader } content: { panels }
        } else {
            PanelColumn { panels }
        }
    }

    /// The banner, the stage and the bottom bar, one above another. The banner
    /// and the bar are the glass in the container.
    private func stageArea(_ panels: StageLayout.Panels) -> some View {
        // Panels over the stage would cover the banner's and the bar's
        // buttons, so those are centred in what the panels leave: 296 points
        // in the narrowest window.
        let covered = panels == .over ? Self.panelsWidth : 0
        return GlassEffectContainer(spacing: Self.margin / 4) {
            VStack(spacing: Self.margin / 2) {
                if !deviceNotices.isEmpty {
                    WindowBanner(notices: deviceNotices, dismiss: dismiss)
                        .padding(.trailing, covered)
                        .transition(.opacity)
                }
                stage
                    .environment(\.widthUnderPanels, covered)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                bottomBar
                    .padding(.trailing, covered)
            }
            .padding([.horizontal, .bottom], Self.margin)
            .padding(.top, Self.margin / 2)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: deviceNotices.isEmpty)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension StageScaffold where PanelHeader == EmptyView {
    /// The settings as separate panels in a column that scrolls. Without
    /// `hasPanels` there is no column, whatever the toggle says.
    init(hasPanels: Bool = true,
         deviceNotices: [WindowNotice],
         dismiss: @escaping (WindowNotice) -> Void,
         @ViewBuilder backdrop: () -> Backdrop,
         @ViewBuilder stage: () -> Stage,
         @ViewBuilder bottomBar: () -> BottomBar,
         @ViewBuilder panels: () -> Panels) {
        self.hasPanels = hasPanels
        self.deviceNotices = deviceNotices
        self.dismiss = dismiss
        section = nil
        self.backdrop = backdrop()
        self.stage = stage()
        self.bottomBar = bottomBar()
        panelHeader = EmptyView()
        self.panels = panels()
    }
}

extension EnvironmentValues {
    /// How much of a view on the stage is under the settings panels, from its
    /// trailing edge. Zero unless they float over it.
    @Entry var widthUnderPanels: CGFloat = 0
}

extension View {
    /// Centred in what the settings panels leave of the stage.
    func clearOfPanels() -> some View { modifier(ClearOfPanels()) }
}

private struct ClearOfPanels: ViewModifier {
    @Environment(\.widthUnderPanels) private var covered

    func body(content: Content) -> some View {
        content.padding(.trailing, covered)
    }
}

/// Shows or hides the settings panels, in every device's page. In the toolbar
/// and the View menu. Does nothing on a page with no panels, where it
/// would change the saved choice with nothing to show for it.
///
/// It checks when it's chosen instead of disabling itself: macOS only updates
/// the View menu as it opens, so a command disabled while the mouse was away
/// would leave the shortcut dead once it's back. The toolbar disables its own.
struct PanelsToggle: View {
    /// Where the choice is saved.
    static let key = "panelsHidden"

    let model: AgentModel
    @AppStorage(PanelsToggle.key) private var panelsHidden = false

    var body: some View {
        let title = panelsHidden ? "Show Settings Panels" : "Hide Settings Panels"
        Button(title, systemImage: "sidebar.trailing") {
            if model.page(of: model.selection).hasPanels { panelsHidden.toggle() }
        }
        .help(title)
    }
}

#if DEBUG
#Preview("Wide", traits: .fixedLayout(width: 1280, height: 700)) {
    PreviewScaffold(panelsHidden: false)
}

#Preview("Wide, no panels", traits: .fixedLayout(width: 1280, height: 700)) {
    PreviewScaffold(panelsHidden: true)
}

#Preview("Narrow", traits: .fixedLayout(width: 760, height: 560)) {
    PreviewScaffold(panelsHidden: false)
}

#Preview("Narrow, no panels", traits: .fixedLayout(width: 760, height: 560)) {
    PreviewScaffold(panelsHidden: true)
}

private struct PreviewScaffold: View {
    let panelsHidden: Bool

    var body: some View {
        StageScaffold(deviceNotices: .preview(count: 3), dismiss: { _ in }) {
        } stage: {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.teal.gradient)
        } bottomBar: {
            Text("All Apps")
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .glassEffect(.regular, in: .capsule)
        } panels: {
            ForEach(["Pointer", "Scrolling", "Wheel & Panel"], id: \.self) { title in
                SettingsCard(title: title) {
                    SettingRow(title: "Speed") { Text("1.0×") }
                    SettingRow(title: "Smooth") { Text("On") }
                }
            }
        }
        .environment(LoginItems())
        .defaultAppStorage(storage)
    }

    /// The panels' state for this preview only.
    private var storage: UserDefaults {
        let storage = UserDefaults(suiteName: "preview.panels.\(panelsHidden)") ?? .standard
        storage.set(panelsHidden, forKey: PanelsToggle.key)
        return storage
    }
}
#endif
