import AppKit
import SwiftUI

/// The mouse's render with a callout for each button showing what it does.
/// Clicking a callout, or the button's dot on the render, opens the action
/// inspector for that button.
///
/// The render and the button positions come from the bridge's local cache of
/// upstream's asset mirrors; when there is none, the callouts show as a list.
struct ButtonMap: View {
    @Environment(ButtonsModel.self) private var buttons
    let panel: BindingsPanel

    @Environment(\.widthUnderPanels) private var covered
    @State private var editing: MouseControl?
    @State private var hovered: MouseControl?
    /// The callout the keyboard is on.
    @FocusState private var focused: MouseControl?

    /// The callouts' column width either side of the render.
    private static let calloutWidth: CGFloat = 170

    var body: some View {
        Group {
            if let art = buttons.art, let image = buttons.artImage {
                picture(art: art, image: image)
            } else if buttons.artUnavailable {
                calloutList(panel.controls)
            } else {
                ProgressView()
                    .accessibilityLabel("Loading the mouse’s picture")
            }
        }
        // An editor left open would be changing the profile before's button.
        .onChange(of: buttons.app) { editing = nil }
    }

    // MARK: Picture

    private func picture(art: MouseArt, image: NSImage) -> some View {
        let markers = Dictionary(art.markers.map { ($0.control, $0) }, uniquingKeysWith: { a, _ in a })
        let shown = panel.controls.filter { markers[$0.control] != nil }
        return GeometryReader { proxy in
            let layout = ButtonMapLayout(size: proxy.size, aspect: art.aspect, markers: markers,
                                         heights: Dictionary(uniqueKeysWithValues: shown.map {
                                             ($0.control, calloutHeight($0))
                                         }),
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
                        LeaderLine(leader: LeaderShape(leader), isActive: isActive(state.control))
                    }
                }
                ForEach(shown, id: \.control) { state in
                    if let frame = layout.callouts[state.control] {
                        let alignment: HorizontalAlignment = frame.midX < proxy.size.width / 2 ? .trailing : .leading
                        let isCovered = layout.isCalloutCovered(state.control, by: covered)
                        callout(state, alignment: alignment)
                            .frame(width: frame.width, alignment: Alignment(horizontal: alignment, vertical: .center))
                            .position(x: frame.midX, y: frame.midY)
                            // Under panels floating over the map it can't be
                            // seen, so the keyboard and VoiceOver skip it.
                            .disabled(isCovered)
                            .accessibilityHidden(isCovered)
                    }
                }
                // Over the callouts' lines and under nothing, so a click on
                // the button itself is a click on its callout.
                ForEach(shown, id: \.control) { state in
                    if let point = layout.points[state.control], !layout.isDotCovered(state.control, by: covered) {
                        dotTarget(state.control, radius: layout.targetRadius(for: state.control))
                            .position(point)
                    }
                }
            }
        }
        .frame(minHeight: 360)
    }

    // MARK: Callouts

    /// The button's dot, to click: for the pointer only. The callout is the
    /// one button for the keyboard and VoiceOver, so neither meets each
    /// control twice.
    private func dotTarget(_ control: MouseControl, radius: CGFloat) -> some View {
        Color.clear
            .frame(width: radius * 2, height: radius * 2)
            .contentShape(.circle)
            .onTapGesture { editing = control }
            .pointerStyle(.link)
            .onHover { hover(control, $0) }
            .accessibilityHidden(true)
    }

    private func hover(_ control: MouseControl, _ isInside: Bool) {
        if isInside {
            hovered = control
        } else if hovered == control {
            hovered = nil
        }
    }

    private func callout(_ state: ControlState, alignment: HorizontalAlignment) -> some View {
        Button { editing = state.control } label: {
            VStack(alignment: alignment, spacing: 1) {
                Text(state.control.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                // At full strength whoever set it: what the app leaves alone
                // is still what the button does there.
                summaryView(summary(state), alignment: alignment)
                if state.hasAppOverride, let app = buttons.app {
                    // The app's own, in words.
                    Text("\(EditingName.short(AppInfo.name(app))) only")
                        .font(.caption2)
                        .foregroundStyle(.tint)
                        .lineLimit(1)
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
        .onHover { hover(state.control, $0) }
        .focused($focused, equals: state.control)
        .popover(isPresented: Binding {
            editing == state.control
        } set: { shown in
            guard !shown, editing == state.control else { return }
            editing = nil
            // Back where the keyboard was, on the button the editor was for.
            focused = state.control
        }, arrowEdge: alignment == .trailing ? .trailing : .leading) {
            ActionInspector(control: state.control)
                .environment(buttons)
        }
        .accessibilityLabel("\(state.control.label): \(summary(state).spoken)\(ownNote(state))")
        .accessibilityHint("Choose what it does")
    }

    /// Said after an action the app shown sets itself.
    private func ownNote(_ state: ControlState) -> String {
        guard state.hasAppOverride, let app = buttons.app else { return "" }
        return ", \(AppInfo.name(app)) only"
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

    /// Under the pointer (its callout or its dot), under the keyboard, or
    /// open in the inspector: its callout, line and dot light up together.
    private func isActive(_ control: MouseControl) -> Bool {
        control == hovered || control == focused || control == editing
    }

    /// A callout's height: a line per direction for gestures and the thumb
    /// wheel, and one more for the app note.
    private func calloutHeight(_ state: ControlState) -> CGFloat {
        let summary = summary(state)
        let body: CGFloat = summary.hasDirections ? 30 + 17 * CGFloat(summary.parts.count) : 50
        return body + (summary.isAppsOwn ? 15 : 0)
    }

    /// What the button does, in the profile shown, shown with arrows.
    /// Directions go one to a line with their arrow in front, so a wrap
    /// never strands an arrow beside the wrong action; anything else is one
    /// run of text.
    @ViewBuilder
    private func summaryView(_ summary: ControlSummary, alignment: HorizontalAlignment) -> some View {
        if summary.hasDirections {
            VStack(alignment: alignment, spacing: 1) {
                // Each part's spoken text names its direction, so it's unique.
                ForEach(summary.parts, id: \.spoken) { part in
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
            Text(summary.parts.map(\.text).joined(separator: ", "))
                .lineLimit(2)
                .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
        }
    }

    /// What the button does, in the profile shown.
    private func summary(_ state: ControlState) -> ControlSummary {
        ControlSummary(state, inApp: buttons.app != nil)
    }
}

/// The line from a callout to its button. A shape, so it moves with them as
/// the stage changes size.
private struct LeaderShape: Shape {
    var from: CGPoint
    var to: CGPoint
    /// How far it runs level, and which way.
    let bend: CGFloat

    init(_ leader: ButtonMapLayout.Leader) {
        from = leader.from
        to = leader.to
        bend = leader.bend
    }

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
    let leader: LeaderShape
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

/// What one button does, and the controls to change it.
struct ActionInspector: View {
    @Environment(ButtonsModel.self) private var buttons
    let control: MouseControl

    var body: some View {
        if let state = buttons.shownPanel?.controls.first(where: { $0.control == control }) {
            VStack(alignment: .leading, spacing: 12) {
                Text(control.editorTitle(app: buttons.app.map(AppInfo.name)))
                    .font(.headline)
                    .lineLimit(2)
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
        if control == .thumbWheel {
            reverseToggle(state)
            row("Turn up", overridePicker(current: state.appOverride, slot: .thumbUp))
            row("Turn down", overridePicker(current: state.appOverrideDown, slot: .thumbDown))
        } else {
            row("Press", overridePicker(current: state.appOverride, slot: .tap))
        }
        let rest = ControlSummary.followingAllApps(state)
        if !rest.isEmpty {
            // What the app doesn't change, or can't: said, not left to be
            // worked out.
            VStack(alignment: .leading, spacing: 2) {
                Text("As in All Apps")
                    .fontWeight(.medium)
                ForEach(rest, id: \.spoken) { part in
                    if let symbol = part.symbol {
                        Text("\(Image(systemName: symbol)) \(part.text)")
                    } else {
                        Text(part.text)
                    }
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("As in All Apps: \(rest.map(\.spoken).joined(separator: ", "))")
        }
        if control != .thumbWheel {
            // The thumb wheel has nothing an app can't set.
            Text("An app can change the press. Holds and swipes are set in All Apps.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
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
        Toggle(isOn: Binding {
            state.thumbWheelReversed == true
        } set: { buttons.setThumbWheelReversed($0) }) {
            switchTitle("Reverse direction")
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .disabled(state.thumbWheelReversed == nil)
        .help(state.thumbWheelReversed == nil
              ? "Set the wheel to Scroll Left and Scroll Right to reverse it."
              : "Swap which way turning the wheel scrolls.")
    }

    private func gestureToggle(on: Bool) -> some View {
        Toggle(isOn: Binding {
            on
        } set: { buttons.setGestures(control, on: $0) }) {
            switchTitle("Hold and swipe for gestures")
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }

    /// A switch's title, with the switch at the trailing edge under the
    /// rows' menus.
    private func switchTitle(_ title: String) -> some View {
        Text(title).frame(maxWidth: .infinity, alignment: .leading)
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

/// Which profile the button map shows and edits: all apps, or one app's. A
/// menu above the map, which holds every app, so it's the same size however
/// many there are. Choosing one only changes what's edited here: what the
/// mouse does follows the app in front.
struct EditingMenu: View {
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
                if let app = buttons.app { appLabel(app, isShort: true) } else { allAppsLabel }
            }
            .lineLimit(1)
        }
        // macOS leaves the icons out of menus otherwise.
        .labelStyle(.titleAndIcon)
        .menuStyle(.button)
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .fixedSize()
        .help("Editing \(shown). Choose whose \(settings) to change.")
        .accessibilityLabel("Editing, \(shown)")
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

    /// The profile shown, in words.
    private var shown: String { buttons.app.map(AppInfo.name) ?? "All Apps" }

    private var allAppsLabel: some View {
        Label("All Apps", systemImage: "square.grid.2x2")
    }

    /// The app's name in the menu, marked if it has scroll settings.
    private func title(_ id: String) -> String {
        AppInfo.name(id) + (appScroll?.profiles[id] == nil ? "" : " (scrolling)")
    }

    /// `isShort` on the button, whose width is its title's: the name alone,
    /// cut to fit. Its scrolling is in the settings beside the map.
    private func appLabel(_ id: String, isShort: Bool = false) -> some View {
        Label {
            Text(isShort ? EditingName.short(AppInfo.name(id)) : title(id))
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
