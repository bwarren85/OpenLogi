import AppKit
import SwiftUI

/// The mouse's render with a callout for each button showing what it does.
/// Clicking a callout opens the action inspector for that button.
///
/// The render and the button positions come from the bridge's local cache of
/// upstream's asset mirrors; when there is none, the callouts show as a list.
struct ButtonMap: View {
    @Environment(ButtonsModel.self) private var buttons
    let panel: BindingsPanel

    @State private var editing: MouseControl?
    @State private var hovered: MouseControl?

    /// The callouts' column width either side of the render.
    private static let calloutWidth: CGFloat = 170

    var body: some View {
        if let art = buttons.art, let image = buttons.artImage {
            picture(art: art, image: image)
        } else if buttons.artUnavailable {
            calloutList(panel.controls)
        } else {
            ProgressView()
                .accessibilityLabel("Loading the mouse’s picture")
        }
    }

    // MARK: Picture

    private func picture(art: MouseArt, image: NSImage) -> some View {
        let markers = Dictionary(art.markers.map { ($0.control, $0) }, uniquingKeysWith: { a, _ in a })
        let shown = panel.controls.filter { markers[$0.control] != nil }
        return GeometryReader { proxy in
            let layout = Layout(size: proxy.size, aspect: art.aspect, markers: markers,
                                heights: Dictionary(uniqueKeysWithValues: shown.map { ($0.control, calloutHeight($0)) }),
                                calloutWidth: Self.calloutWidth)
            ZStack(alignment: .topLeading) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: layout.image.width, height: layout.image.height)
                    .offset(x: layout.image.minX, y: layout.image.minY)
                    .accessibilityHidden(true)
                ForEach(shown, id: \.control) { state in
                    if let leader = layout.leader(for: state.control) {
                        LeaderLine(leader: leader, isActive: isActive(state.control))
                    }
                }
                ForEach(shown, id: \.control) { state in
                    if let frame = layout.callouts[state.control] {
                        let alignment: HorizontalAlignment = frame.midX < proxy.size.width / 2 ? .trailing : .leading
                        callout(state, alignment: alignment)
                            .frame(width: frame.width, alignment: Alignment(horizontal: alignment, vertical: .center))
                            .position(x: frame.midX, y: frame.midY)
                    }
                }
            }
        }
        .frame(minHeight: 360)
    }

    // MARK: Callouts

    private func callout(_ state: ControlState, alignment: HorizontalAlignment) -> some View {
        Button { editing = state.control } label: {
            VStack(alignment: alignment, spacing: 1) {
                Text(state.control.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                summaryView(state, alignment: alignment)
                    .foregroundStyle(state.hasAppOverride || buttons.app == nil ? .primary : .secondary)
                if state.hasAppOverride, let app = buttons.app {
                    Label("Only in \(AppInfo.name(app))", systemImage: "app.badge")
                        .font(.caption2)
                        .foregroundStyle(.tint)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            // A black tag, as Options+ labels its buttons: it reads the same
            // over the pale and the graphite renders, in light and dark mode.
            .environment(\.colorScheme, .dark)
            .background(.black, in: .rect(cornerRadius: 6, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(isActive(state.control) ? AnyShapeStyle(.tint) : AnyShapeStyle(.white.opacity(0.14)),
                                  lineWidth: isActive(state.control) ? 1.5 : 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .onHover { inside in
            if inside {
                hovered = state.control
            } else if hovered == state.control {
                hovered = nil
            }
        }
        .popover(isPresented: Binding {
            editing == state.control
        } set: { shown in
            if !shown, editing == state.control { editing = nil }
        }, arrowEdge: alignment == .trailing ? .trailing : .leading) {
            ActionInspector(control: state.control)
                .environment(buttons)
        }
        .accessibilityLabel("\(state.control.label): \(summary(state).map(\.spoken).joined(separator: ", "))")
        .accessibilityHint("Choose what it does")
    }

    /// Used when no render is available.
    private func calloutList(_ states: [ControlState]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 12)], spacing: 12) {
            ForEach(states, id: \.control) { state in
                callout(state, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(padding: 4)
            }
        }
    }

    /// Hovered, or open in the inspector.
    private func isActive(_ control: MouseControl) -> Bool {
        control == hovered || control == editing
    }

    /// A callout's height: a line per direction for gestures and the thumb
    /// wheel, and one more for the app note.
    private func calloutHeight(_ state: ControlState) -> CGFloat {
        let parts = summary(state)
        let body: CGFloat = parts.contains { $0.symbol != nil } ? 30 + 17 * CGFloat(parts.count) : 50
        return body + (state.hasAppOverride && buttons.app != nil ? 15 : 0)
    }

    /// What the button does, in the profile shown, shown with arrows.
    /// Directions go one to a line with their arrow in front, so a wrap
    /// never strands an arrow beside the wrong action; anything else is one
    /// run of text.
    @ViewBuilder
    private func summaryView(_ state: ControlState, alignment: HorizontalAlignment) -> some View {
        let parts = summary(state)
        if parts.contains(where: { $0.symbol != nil }) {
            VStack(alignment: alignment, spacing: 1) {
                // Each part's spoken text names its direction, so it's unique.
                ForEach(parts, id: \.spoken) { part in
                    Group {
                        if let symbol = part.symbol {
                            Text("\(Image(systemName: symbol)) \(part.text)")
                        } else {
                            Text(part.text)
                        }
                    }
                    .lineLimit(1)
                }
            }
        } else {
            Text(parts.map(\.text).joined(separator: ", "))
                .lineLimit(2)
                .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
        }
    }

    /// What the button does, in the profile shown.
    private func summary(_ state: ControlState) -> [SummaryPart] {
        if buttons.app != nil, state.hasAppOverride {
            if state.control == .thumbWheel {
                return [.up(state.appOverride?.label ?? "Same as All Apps"),
                        .down(state.appOverrideDown?.label ?? "Same as All Apps")]
            }
            return [.plain(state.appOverride?.label ?? "")]
        }
        switch state.binding {
        case .single(let action): return [.plain(action.label)]
        case .tapAndHold(let tap, let hold): return [.plain(tap.label), .plain("Hold: \(hold.label)")]
        case .gesture(let directions):
            return Direction.listed.compactMap { direction in
                directions.first { $0.direction == direction }.map { SummaryPart(direction, $0.action.label) }
            }
        case .wheelHold(let click): return [.plain(click.label), .plain("Hold to scroll sideways")]
        case .thumbWheel(let up, let down): return [.up(up.label), .down(down.label)]
        }
    }
}

/// One piece of a callout's summary: an action, perhaps after the symbol of
/// the direction that runs it. VoiceOver reads the direction as a word.
private struct SummaryPart {
    let symbol: String?
    let text: String
    let spoken: String

    static func plain(_ text: String) -> Self { Self(symbol: nil, text: text, spoken: text) }
    static func up(_ text: String) -> Self { Self(symbol: "arrow.up", text: text, spoken: "Turn up: \(text)") }
    static func down(_ text: String) -> Self { Self(symbol: "arrow.down", text: text, spoken: "Turn down: \(text)") }

    init(symbol: String?, text: String, spoken: String) {
        self.symbol = symbol
        self.text = text
        self.spoken = spoken
    }

    init(_ direction: Direction, _ text: String) {
        let symbol = switch direction {
        case .click: "circle.circle"
        case .up: "arrow.up"
        case .down: "arrow.down"
        case .left: "arrow.left"
        case .right: "arrow.right"
        }
        self.init(symbol: symbol, text: text, spoken: "\(direction.label): \(text)")
    }
}

extension ControlState {
    /// The app profile shown sets its own action for this control.
    var hasAppOverride: Bool { appOverride != nil || appOverrideDown != nil }
}

/// The line from a callout to its button: level out of the callout, then
/// straight to the button. A shape, so it moves with them as the stage changes
/// size.
private struct Leader: Shape {
    var from: CGPoint
    var to: CGPoint
    /// How far it runs level, and which way.
    let bend: CGFloat

    var animatableData: AnimatablePair<CGPoint.AnimatableData, CGPoint.AnimatableData> {
        get { AnimatablePair(from.animatableData, to.animatableData) }
        set {
            from.animatableData = newValue.first
            to.animatableData = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: from)
            path.addLine(to: CGPoint(x: from.x + bend, y: from.y))
            path.addLine(to: to)
        }
    }
}

/// A leader and the dot on its button, with a dark halo under a light line, so
/// they read on both the pale and the graphite renders.
private struct LeaderLine: View {
    let leader: Leader
    let isActive: Bool

    var body: some View {
        ZStack {
            leader.stroke(.black.opacity(0.45), lineWidth: isActive ? 3.5 : 3)
            leader.stroke(isActive ? Color.accentColor : .white.opacity(0.85), lineWidth: isActive ? 1.5 : 1)
            Circle()
                .fill(isActive ? Color.accentColor : .white)
                .stroke(.black.opacity(0.55), lineWidth: 1.5)
                .frame(width: 8, height: 8)
                .position(leader.to)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Places the render in the middle and the callouts in a column either side,
/// each beside its button's height, pushed apart so none overlap.
private struct Layout {
    let image: CGRect
    private(set) var callouts: [MouseControl: CGRect] = [:]
    private var points: [MouseControl: CGPoint] = [:]

    private var heights: [MouseControl: CGFloat]

    private static let gap: CGFloat = 16
    /// How much of the stage's height the mouse may take.
    private static let heightShare: CGFloat = 0.78
    /// Space between stacked callouts.
    private static let spacing: CGFloat = 6

    /// `heights` holds every control shown and its callout's height.
    init(size: CGSize, aspect: Double, markers: [MouseControl: ControlMarker],
         heights: [MouseControl: CGFloat], calloutWidth: CGFloat) {
        self.heights = heights
        let controls = Array(heights.keys)
        let maxWidth = max(size.width - 2 * (calloutWidth + Self.gap), 120)
        // Short of the stage's height, to stand clear of the toolbar above
        // and the bottom bar below.
        let height = min(size.height * Self.heightShare, maxWidth / aspect)
        let width = height * aspect
        image = CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2,
                       width: width, height: height)
        for control in controls {
            guard let marker = markers[control] else { continue }
            points[control] = CGPoint(x: image.minX + marker.x * image.width,
                                      y: image.minY + marker.y * image.height)
        }
        // Buttons on the render's left half label on the left, and so on.
        let left = controls.filter { (markers[$0]?.x ?? 0) < 0.5 }
        let right = controls.filter { (markers[$0]?.x ?? 0) >= 0.5 }
        place(left, x: max(0, image.minX - Self.gap - calloutWidth), width: calloutWidth, height: size.height)
        place(right, x: min(size.width - calloutWidth, image.maxX + Self.gap), width: calloutWidth, height: size.height)
    }

    private mutating func place(_ controls: [MouseControl], x: CGFloat, width: CGFloat, height: CGFloat) {
        let sorted = controls.sorted { (points[$0]?.y ?? 0) < (points[$1]?.y ?? 0) }
        let sizes = sorted.map { heights[$0] ?? 46 }
        var ys = zip(sorted, sizes).map { (points[$0]?.y ?? 0) - $1 / 2 }
        // Push down past the one above, then back up to fit the bottom.
        for index in ys.indices.dropFirst() {
            ys[index] = max(ys[index], ys[index - 1] + sizes[index - 1] + Self.spacing)
        }
        if let last = ys.indices.last, ys[last] + sizes[last] > height {
            ys[last] = height - sizes[last]
            for index in ys.indices.dropLast().reversed() {
                ys[index] = min(ys[index], ys[index + 1] - sizes[index] - Self.spacing)
            }
        }
        for (index, control) in sorted.enumerated() {
            callouts[control] = CGRect(x: x, y: max(0, ys[index]), width: width, height: sizes[index])
        }
    }

    func leader(for control: MouseControl) -> Leader? {
        guard let frame = callouts[control], let point = points[control] else { return nil }
        let onLeft = frame.midX < point.x
        let from = CGPoint(x: onLeft ? frame.maxX : frame.minX, y: frame.midY)
        return Leader(from: from, to: point, bend: onLeft ? 10 : -10)
    }
}

/// What one button does, and the controls to change it.
struct ActionInspector: View {
    @Environment(ButtonsModel.self) private var buttons
    let control: MouseControl

    var body: some View {
        if let state = buttons.panel?.controls.first(where: { $0.control == control }) {
            VStack(alignment: .leading, spacing: 12) {
                Text(control.label).font(.headline)
                if let app = buttons.app {
                    appRows(state, app: app)
                } else {
                    allAppsRows(state)
                }
                HStack {
                    if buttons.isWorking { ProgressView().controlSize(.mini) }
                    Spacer()
                    if buttons.app != nil {
                        Button("Same as All Apps") { buttons.reset(control) }
                            .disabled(!state.hasAppOverride)
                    } else {
                        Button("Reset to Default") { buttons.reset(control) }
                            .disabled(state.isDefault)
                    }
                }
                .controlSize(.small)
            }
            .padding(16)
            .frame(width: 340)
        }
    }

    @ViewBuilder private func allAppsRows(_ state: ControlState) -> some View {
        switch state.binding {
        case .thumbWheel(let up, let down):
            reverseToggle(state)
            row("Turn up", ActionPicker(current: up) { buttons.set(control, .thumbUp, to: $0) })
            row("Turn down", ActionPicker(current: down) { buttons.set(control, .thumbDown, to: $0) })
        case .gesture(let directions):
            gestureToggle(on: true)
            ForEach(Direction.listed, id: \.self) { direction in
                if let entry = directions.first(where: { $0.direction == direction }) {
                    row(direction.label, ActionPicker(current: entry.action) {
                        buttons.set(control, .direction(direction: direction), to: $0)
                    })
                }
            }
        case .single(let action):
            if state.canGesture { gestureToggle(on: false) }
            row("Press", ActionPicker(current: action) { buttons.set(control, .tap, to: $0) })
            if state.canHold {
                row("Hold", ActionPicker(current: nil, noneLabel: "Nothing") {
                    buttons.set(control, .hold, to: $0)
                })
            }
        case .tapAndHold(let tap, let hold):
            if state.canGesture { gestureToggle(on: false) }
            row("Press", ActionPicker(current: tap) { buttons.set(control, .tap, to: $0) })
            row("Hold", ActionPicker(current: hold, noneLabel: "Nothing") {
                buttons.set(control, .hold, to: $0)
            })
        case .wheelHold(let click):
            row("Press", ActionPicker(current: click) { buttons.set(control, .tap, to: $0) })
            Text("Holding it scrolls sideways with the wheel. Turn that off in the Scrolling panel.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func appRows(_ state: ControlState, app: String) -> some View {
        Text("In \(AppInfo.name(app)) only. Holds and gestures follow All Apps.")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        if control == .thumbWheel {
            reverseToggle(state)
            row("Turn up", overridePicker(current: state.appOverride, slot: .thumbUp))
            row("Turn down", overridePicker(current: state.appOverrideDown, slot: .thumbDown))
        } else {
            row("Press", overridePicker(current: state.appOverride, slot: .tap))
        }
    }

    /// An app override's picker: unset follows All Apps, cleared with the
    /// inspector's own button rather than a "Do Nothing" item.
    private func overridePicker(current: ActionChoice?, slot: BindingSlot) -> ActionPicker {
        ActionPicker(current: current, noneLabel: "Same as All Apps", offersNone: false) {
            buttons.set(control, slot, to: $0)
        }
    }

    /// Flips the thumb wheel's sideways scroll by swapping its two actions;
    /// nothing is sent to the mouse. Off when it does something else.
    private func reverseToggle(_ state: ControlState) -> some View {
        Toggle("Reverse direction", isOn: Binding {
            state.thumbWheelReversed == true
        } set: { buttons.setThumbWheelReversed($0) })
        .toggleStyle(.switch)
        .controlSize(.small)
        .disabled(state.thumbWheelReversed == nil)
        .help(state.thumbWheelReversed == nil
              ? "Set the wheel to Scroll Left and Scroll Right to reverse it."
              : "Swap which way turning the wheel scrolls.")
    }

    private func gestureToggle(on: Bool) -> some View {
        Toggle("Hold and swipe for gestures", isOn: Binding {
            on
        } set: { buttons.setGestures(control, on: $0) })
        .toggleStyle(.switch)
        .controlSize(.small)
    }

    private func row(_ title: String, _ picker: ActionPicker) -> some View {
        var picker = picker
        picker.name = "\(control.label), \(title)"
        return HStack {
            Text(title)
            Spacer(minLength: 12)
            picker
        }
    }
}

/// A menu of every action: a submenu per category, as upstream groups them,
/// plus a custom shortcut recorded from the keyboard.
struct ActionPicker: View {
    @Environment(ButtonsModel.self) private var buttons
    let current: ActionChoice?
    var noneLabel = "Do Nothing"
    /// Whether "Do Nothing" is offered; app overrides clear with their own button.
    var offersNone = true
    let pick: (ActionChoice) -> Void
    /// What VoiceOver calls the menu, before its current action.
    var name = ""

    @State private var recording = false

    var body: some View {
        Menu {
            if offersNone, let none = buttons.catalog.first(where: \.isNothing) {
                Button(none.label) { pick(none) }
                Divider()
            }
            ForEach(groups, id: \.name) { group in
                Menu(group.name) {
                    ForEach(group.actions, id: \.id) { action in
                        Button(action.label) { pick(action) }
                    }
                }
            }
            Divider()
            Button("Custom Shortcut…") { recording = true }
        } label: {
            Text(current?.label ?? noneLabel)
                .lineLimit(1)
        }
        .fixedSize()
        .accessibilityLabel("\(name), \(current?.label ?? noneLabel)")
        .popover(isPresented: $recording, arrowEdge: .bottom) {
            ActionShortcutRecorder(cancel: { recording = false }) { keys in
                guard let action = buttons.shortcut(keys) else { return false }
                recording = false
                pick(action)
                return true
            }
        }
    }

    /// The categories in catalog order, without "Do Nothing", which leads the menu.
    private var groups: [(name: String, actions: [ActionChoice])] {
        var order: [String] = []
        var byName: [String: [ActionChoice]] = [:]
        for action in buttons.catalog where !action.isNothing {
            if byName[action.category] == nil { order.append(action.category) }
            byName[action.category, default: []].append(action)
        }
        return order.map { ($0, byName[$0] ?? []) }
    }
}

extension ActionChoice {
    var isNothing: Bool { label == "Do Nothing" }
}

/// Which profile the button map shows and edits: all apps, or one app's. One
/// glass capsule under the stage, whose menu holds every app, so it's the same
/// size however many there are.
struct AppProfileBar: View {
    @Environment(ButtonsModel.self) private var buttons
    /// The apps' scroll settings, on the mouse that has them.
    let appScroll: AppScrollModel?
    @State private var confirmingRemoval = false
    /// The app the confirmation is about.
    @State private var removing: String?

    /// Every app with its own buttons or scrolling.
    private var apps: [String] {
        let withButtons = buttons.apps
        let onlyScrolling = (appScroll?.profiles.keys.sorted() ?? []).filter { !withButtons.contains($0) }
        return withButtons + onlyScrolling
    }

    /// What an app can have of its own here, for the menu's items.
    private var settings: String { appScroll == nil ? "buttons" : "buttons and scrolling" }

    var body: some View {
        VStack(spacing: 8) {
            if let app = buttons.app {
                Text("Dimmed buttons do what they do in All Apps. Click one to change it in \(AppInfo.name(app)) only.")
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            menu
        }
    }

    private var menu: some View {
        Menu {
            profileItem(nil) { allAppsLabel }
            if !apps.isEmpty { Divider() }
            ForEach(apps, id: \.self) { id in
                profileItem(id) { appLabel(id) }
            }
            Divider()
            Button("Add App…", systemImage: "plus", action: chooseApp)
            if let app = buttons.app {
                Button("Remove \(AppInfo.name(app))'s \(settings)…", systemImage: "minus") {
                    removing = app
                    confirmingRemoval = true
                }
            }
        } label: {
            Group {
                if let app = buttons.app { appLabel(app) } else { allAppsLabel }
            }
            .lineLimit(1)
        }
        // macOS leaves the icons out of menus otherwise.
        .labelStyle(.titleAndIcon)
        .menuStyle(.button)
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .help("Choose whose \(settings) to change")
        .accessibilityLabel("Profile, \(buttons.app.map(title) ?? "All Apps")")
        .confirmationDialog("Remove \(removing.map(AppInfo.name) ?? "the app")'s \(settings)?",
                            isPresented: $confirmingRemoval, presenting: removing) { app in
            Button("Remove", role: .destructive) {
                appScroll?.remove(app)
                buttons.removeApp(app)
            }
        } message: { _ in
            Text("The app goes back to the All Apps settings.")
        }
    }

    /// A profile in the menu, ticked while it's the one shown.
    private func profileItem(_ app: String?, @ViewBuilder label: () -> some View) -> some View {
        Toggle(isOn: Binding { buttons.app == app } set: { _ in buttons.show(app: app) }, label: label)
    }

    private var allAppsLabel: some View {
        Label("All Apps", systemImage: "square.grid.2x2")
    }

    /// The app's name, marked if it has scroll settings.
    private func title(_ id: String) -> String {
        AppInfo.name(id) + (appScroll?.profiles[id] == nil ? "" : " (scrolling)")
    }

    private func appLabel(_ id: String) -> some View {
        Label {
            Text(title(id))
        } icon: {
            if let icon = AppInfo.icon(id) {
                Image(nsImage: icon)
            } else {
                Image(systemName: "app")
            }
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(filePath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.message = "Choose an app to give its own \(settings)."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        buttons.addApp(at: url)
    }
}
