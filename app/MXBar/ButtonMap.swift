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
        VStack(alignment: .leading, spacing: 12) {
            if let art = buttons.art, let image = NSImage(contentsOfFile: art.imagePath) {
                picture(art: art, image: image)
            } else if buttons.artUnavailable {
                calloutList(panel.controls.filter { !$0.isPrimaryClick })
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 200)
            }
            primaryClicks
        }
    }

    // MARK: Picture

    private func picture(art: MouseArt, image: NSImage) -> some View {
        let markers = Dictionary(art.markers.map { ($0.control, $0) }, uniquingKeysWith: { a, _ in a })
        let shown = panel.controls.filter { markers[$0.control] != nil }
        return GeometryReader { proxy in
            let layout = Layout(size: proxy.size, aspect: art.aspect, markers: markers,
                                controls: shown.map(\.control), calloutWidth: Self.calloutWidth)
            ZStack(alignment: .topLeading) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: layout.image.width, height: layout.image.height)
                    .offset(x: layout.image.minX, y: layout.image.minY)
                    .accessibilityHidden(true)
                Canvas { context, _ in
                    for state in shown {
                        guard let line = layout.leader(for: state.control) else { continue }
                        let active = state.control == hovered || state.control == editing
                        var path = Path()
                        path.move(to: line.from)
                        path.addLine(to: line.elbow)
                        path.addLine(to: line.to)
                        context.stroke(path, with: active ? .color(.accentColor) : .style(.tertiary),
                                       lineWidth: active ? 1.5 : 1)
                        let dot = CGRect(x: line.to.x - 3.5, y: line.to.y - 3.5, width: 7, height: 7)
                        context.fill(Path(ellipseIn: dot), with: active ? .color(.accentColor) : .style(.secondary))
                    }
                }
                .allowsHitTesting(false)
                ForEach(shown, id: \.control) { state in
                    if let frame = layout.callouts[state.control] {
                        callout(state, alignment: frame.midX < proxy.size.width / 2 ? .trailing : .leading)
                            .frame(width: frame.width, alignment: frame.midX < proxy.size.width / 2 ? .trailing : .leading)
                            .position(x: frame.midX, y: frame.midY)
                    }
                }
            }
        }
        .frame(minHeight: 360, idealHeight: 460, maxHeight: 560)
    }

    // MARK: Callouts

    private func callout(_ state: ControlState, alignment: HorizontalAlignment) -> some View {
        Button { editing = state.control } label: {
            VStack(alignment: alignment, spacing: 1) {
                Text(state.control.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(summary(state))
                    .lineLimit(2)
                    .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
                    .foregroundStyle(isOverridden(state) || buttons.app == nil ? .primary : .secondary)
                if isOverridden(state), let app = buttons.app {
                    Label("Only in \(AppInfo.name(app))", systemImage: "app.badge")
                        .font(.caption2)
                        .foregroundStyle(.tint)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(state.control == hovered || state.control == editing
                        ? AnyShapeStyle(.fill.tertiary) : AnyShapeStyle(.clear),
                        in: .rect(cornerRadius: 8, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 ? state.control : (hovered == state.control ? nil : hovered) }
        .popover(isPresented: Binding {
            editing == state.control
        } set: { shown in
            if !shown, editing == state.control { editing = nil }
        }, arrowEdge: alignment == .trailing ? .trailing : .leading) {
            ActionInspector(control: state.control)
                .environment(buttons)
        }
        .accessibilityLabel("\(state.control.label): \(summary(state))")
        .accessibilityHint("Choose what it does")
    }

    /// Left and right click sit outside the picture, as in Options+.
    private var primaryClicks: some View {
        HStack(spacing: 12) {
            ForEach(panel.controls.filter(\.isPrimaryClick), id: \.control) { state in
                callout(state, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(padding: 4)
            }
        }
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

    private func isOverridden(_ state: ControlState) -> Bool {
        state.appOverride != nil || state.appOverrideDown != nil
    }

    /// What the button does, in the profile shown.
    private func summary(_ state: ControlState) -> String {
        if buttons.app != nil, state.appOverride != nil || state.appOverrideDown != nil {
            if state.control == .thumbWheel {
                let up = state.appOverride?.label ?? "Same as all apps"
                let down = state.appOverrideDown?.label ?? "Same as all apps"
                return "\(up) / \(down)"
            }
            return state.appOverride?.label ?? ""
        }
        switch state.binding {
        case .single(let action): return action.label
        case .tapAndHold(let tap, let hold): return "\(tap.label), hold: \(hold.label)"
        case .gesture(let directions):
            let up = directions.first { $0.direction == .up }?.action.label ?? ""
            return "Gestures (up: \(up)…)"
        case .wheelHold(let click): return "\(click.label), hold to scroll sideways"
        case .thumbWheel(let up, let down): return "\(up.label) / \(down.label)"
        }
    }
}

extension ControlState {
    var isPrimaryClick: Bool { control == .left || control == .right }
}

/// Places the render in the middle and the callouts in a column either side,
/// each beside its button's height, pushed apart so none overlap.
private struct Layout {
    struct Leader {
        let from: CGPoint
        let elbow: CGPoint
        let to: CGPoint
    }

    let image: CGRect
    private(set) var callouts: [MouseControl: CGRect] = [:]
    private var points: [MouseControl: CGPoint] = [:]

    private static let calloutHeight: CGFloat = 46
    private static let gap: CGFloat = 16

    init(size: CGSize, aspect: Double, markers: [MouseControl: ControlMarker],
         controls: [MouseControl], calloutWidth: CGFloat) {
        let maxWidth = max(size.width - 2 * (calloutWidth + Self.gap), 120)
        let height = min(size.height, maxWidth / aspect)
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
        var ys = sorted.map { (points[$0]?.y ?? 0) - Self.calloutHeight / 2 }
        // Push down past the one above, then back up to fit the bottom.
        for index in ys.indices.dropFirst() {
            ys[index] = max(ys[index], ys[index - 1] + Self.calloutHeight + 6)
        }
        if let last = ys.last, last + Self.calloutHeight > height {
            ys[ys.count - 1] = height - Self.calloutHeight
            for index in ys.indices.dropLast().reversed() {
                ys[index] = min(ys[index], ys[index + 1] - Self.calloutHeight - 6)
            }
        }
        for (control, y) in zip(sorted, ys) {
            callouts[control] = CGRect(x: x, y: max(0, y), width: width, height: Self.calloutHeight)
        }
    }

    func leader(for control: MouseControl) -> Leader? {
        guard let frame = callouts[control], let point = points[control] else { return nil }
        let onLeft = frame.midX < point.x
        let from = CGPoint(x: onLeft ? frame.maxX : frame.minX, y: frame.midY)
        let elbow = CGPoint(x: from.x + (onLeft ? 10 : -10), y: frame.midY)
        return Leader(from: from, elbow: elbow, to: point)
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
                            .disabled(state.appOverride == nil && state.appOverrideDown == nil)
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
            row("Turn up", ActionPicker(current: up) { buttons.set(control, .thumbUp, to: $0) })
            row("Turn down", ActionPicker(current: down) { buttons.set(control, .thumbDown, to: $0) })
        case .gesture(let directions):
            gestureToggle(on: true, state)
            ForEach([Direction.click, .up, .down, .left, .right], id: \.self) { direction in
                if let entry = directions.first(where: { $0.direction == direction }) {
                    row(direction.label, ActionPicker(current: entry.action) {
                        buttons.set(control, .direction(direction: direction), to: $0)
                    })
                }
            }
        case .single(let action):
            if state.canGesture { gestureToggle(on: false, state) }
            row("Press", ActionPicker(current: action) { buttons.set(control, .tap, to: $0) })
            if state.canHold {
                row("Hold", ActionPicker(current: nil, noneLabel: "Nothing") {
                    buttons.set(control, .hold, to: $0)
                })
            }
        case .tapAndHold(let tap, let hold):
            if state.canGesture { gestureToggle(on: false, state) }
            row("Press", ActionPicker(current: tap) { buttons.set(control, .tap, to: $0) })
            row("Hold", ActionPicker(current: hold, noneLabel: "Nothing") {
                buttons.set(control, .hold, to: $0)
            })
        case .wheelHold(let click):
            row("Press", ActionPicker(current: click) { buttons.set(control, .tap, to: $0) })
            Text("Holding it scrolls sideways with the wheel. Turn that off under Horizontal scrolling.")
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
            row("Turn up", ActionPicker(current: state.appOverride, noneLabel: "Same as All Apps", offersNone: false) {
                buttons.set(control, .thumbUp, to: $0)
            })
            row("Turn down", ActionPicker(current: state.appOverrideDown, noneLabel: "Same as All Apps", offersNone: false) {
                buttons.set(control, .thumbDown, to: $0)
            })
        } else {
            row("Press", ActionPicker(current: state.appOverride, noneLabel: "Same as All Apps", offersNone: false) {
                buttons.set(control, .tap, to: $0)
            })
        }
    }

    private func gestureToggle(on: Bool, _ state: ControlState) -> some View {
        Toggle("Hold and swipe for gestures", isOn: Binding {
            on
        } set: { buttons.setGestures(control, on: $0) })
        .toggleStyle(.switch)
        .controlSize(.small)
    }

    private func row(_ title: String, _ picker: ActionPicker) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 12)
            picker
        }
    }
}

/// A menu of every action, grouped as upstream groups them, plus a custom
/// shortcut recorded from the keyboard.
struct ActionPicker: View {
    @Environment(ButtonsModel.self) private var buttons
    let current: ActionChoice?
    var noneLabel = "Do Nothing"
    /// Whether "Do Nothing" is offered; app overrides clear with their own button.
    var offersNone = true
    let pick: (ActionChoice) -> Void

    @State private var recording = false

    var body: some View {
        Menu {
            ForEach(groups, id: \.name) { group in
                Section(group.name) {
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
        .popover(isPresented: $recording, arrowEdge: .bottom) {
            ActionShortcutRecorder { keys in
                recording = false
                if let keys, let action = buttons.shortcut(keys) { pick(action) }
            }
        }
    }

    private var groups: [(name: String, actions: [ActionChoice])] {
        var order: [String] = []
        var byName: [String: [ActionChoice]] = [:]
        for action in buttons.catalog where offersNone || action.label != "Do Nothing" {
            if byName[action.category] == nil { order.append(action.category) }
            byName[action.category, default: []].append(action)
        }
        return order.map { ($0, byName[$0] ?? []) }
    }
}

/// Waits for one key press with modifiers and reports it as "Cmd+Shift+K".
/// Escape cancels.
struct ActionShortcutRecorder: View {
    let done: (String?) -> Void
    @State private var monitor: Any?

    var body: some View {
        VStack(spacing: 8) {
            Text("Press the shortcut").font(.headline)
            Text("Esc cancels").font(.callout).foregroundStyle(.secondary)
        }
        .padding(20)
        .onAppear {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                if event.keyCode == 53 { done(nil) } else if let keys = Self.keys(for: event) { done(keys) }
                return nil
            }
        }
        .onDisappear {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }

    private static let named: [UInt16: String] = [
        36: "Return", 48: "Tab", 49: "Space", 51: "Backspace", 117: "Delete",
        123: "Left", 124: "Right", 125: "Down", 126: "Up",
        115: "Home", 119: "End", 116: "PageUp", 121: "PageDown",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]

    static func keys(for event: NSEvent) -> String? {
        let key: String
        if let name = named[event.keyCode] {
            key = name
        } else if let character = event.charactersIgnoringModifiers?.lowercased(), character.count == 1 {
            key = character
        } else {
            return nil
        }
        let flags = event.modifierFlags
        var parts: [String] = []
        if flags.contains(.control) { parts.append("Ctrl") }
        if flags.contains(.option) { parts.append("Option") }
        if flags.contains(.shift) { parts.append("Shift") }
        if flags.contains(.command) { parts.append("Cmd") }
        return (parts + [key]).joined(separator: "+")
    }
}

/// Which profile the button map shows and edits: all apps, or one app's.
struct AppProfileBar: View {
    @Environment(ButtonsModel.self) private var buttons
    @State private var confirmingRemoval = false

    var body: some View {
        HStack(spacing: 8) {
            Picker("Profile", selection: Binding {
                buttons.app
            } set: { buttons.show(app: $0) }) {
                Label("All Apps", systemImage: "square.grid.2x2").tag(String?.none)
                if !buttons.apps.isEmpty { Divider() }
                ForEach(buttons.apps, id: \.self) { id in
                    appLabel(id).tag(String?.some(id))
                }
            }
            .labelsHidden()
            .fixedSize()
            Button("Add App…", systemImage: "plus", action: chooseApp)
                .labelStyle(.iconOnly)
                .help("Give an app its own buttons")
            if let app = buttons.app {
                Button("Remove", systemImage: "minus") { confirmingRemoval = true }
                    .labelStyle(.iconOnly)
                    .help("Remove \(AppInfo.name(app))'s buttons")
                    .confirmationDialog("Remove \(AppInfo.name(app))'s buttons?",
                                        isPresented: $confirmingRemoval) {
                        Button("Remove", role: .destructive) { buttons.removeApp(app) }
                    } message: {
                        Text("Its buttons go back to doing what they do in all apps.")
                    }
            }
            Spacer()
        }
        .controlSize(.small)
    }

    private func appLabel(_ id: String) -> some View {
        Label {
            Text(AppInfo.name(id))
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
        panel.message = "Choose an app to give its own buttons."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        buttons.addApp(at: url)
    }
}
