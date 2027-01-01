import Foundation

/// What a callout on the button map says a control does, in the profile
/// shown: all apps', or one app's.
struct ControlSummary: Equatable {
    /// One action, perhaps after the symbol of the direction that runs it.
    /// VoiceOver reads the direction as a word.
    struct Part: Equatable {
        let symbol: String?
        let text: String
        let spoken: String
        /// A gesture button's press, among its swipes.
        var isPress = false

        static func plain(_ text: String) -> Self { Self(symbol: nil, text: text, spoken: text) }
        static func up(_ text: String) -> Self { Self(symbol: "arrow.up", text: text, spoken: "Turn up: \(text)") }
        static func down(_ text: String) -> Self {
            Self(symbol: "arrow.down", text: text, spoken: "Turn down: \(text)")
        }

        static func swipe(_ direction: Direction, _ text: String) -> Self {
            let symbol = switch direction {
            case .click: "circle.circle"
            case .up: "arrow.up"
            case .down: "arrow.down"
            case .left: "arrow.left"
            case .right: "arrow.right"
            }
            return Self(symbol: symbol, text: text, spoken: "\(direction.label): \(text)",
                        isPress: direction == .click)
        }
    }

    let parts: [Part]
    /// The app shown sets its own action for this control.
    let isAppsOwn: Bool

    /// Directions go one to a line, each after its arrow.
    var hasDirections: Bool { parts.contains { $0.symbol != nil } }

    var spoken: String { parts.map(\.spoken).joined(separator: ", ") }

    /// `inApp` while an app's profile is the one shown.
    init(_ state: ControlState, inApp: Bool) {
        isAppsOwn = inApp && state.hasAppOverride
        if isAppsOwn {
            parts = if case .thumbWheel(let up, let down) = state.binding {
                // An app's wheel is saved as a pair (the bridge's rule:
                // `thumb_wheel.rs`), so both turns arrive set. A turn that
                // didn't would do what All Apps' does.
                [.up((state.appOverride ?? up).label), .down((state.appOverrideDown ?? down).label)]
            } else {
                [.plain(state.appOverride?.label ?? "")]
            }
            return
        }
        parts = switch state.binding {
        case .single(let action): [.plain(action.label)]
        case .tapAndHold(let tap, let hold): [.plain(tap.label), .plain("Hold: \(hold.label)")]
        case .gesture(let directions): Self.swipes(directions)
        case .wheelHold(let click): [.plain(click.label), .plain("Hold to scroll sideways")]
        case .thumbWheel(let up, let down): [.up(up.label), .down(down.label)]
        }
    }

    /// A shorter label, for a column of callouts too tall for the map: the
    /// first action, and how many more there are. Only a gesture button's
    /// label is long enough to need one. Everything is still in the
    /// callout's help, for VoiceOver and in the editor.
    struct Compact: Equatable {
        let lead: Part
        let more: String
    }

    var compact: Compact? {
        guard hasDirections, parts.count > 2, let lead = parts.first else { return nil }
        let rest = parts.count - 1
        // After the press they're all swipes; without one the first is too.
        let what = lead.isPress ? "swipes" : "more"
        return Compact(lead: lead, more: "and \(rest) \(what)")
    }

    /// A part for each direction, in the order they're listed.
    private static func swipes(_ directions: [DirectionAction]) -> [Part] {
        Direction.listed.compactMap { direction in
            directions.first { $0.direction == direction }.map { .swipe(direction, $0.action.label) }
        }
    }
}

extension ControlSummary {
    /// What a control does as in all apps while an app's profile is shown.
    /// An app's own press replaces the whole button in that app (the agent's
    /// rule: `Config::effective_bindings`), so once it has one nothing of All
    /// Apps is left there, its hold and swipes included. The thumb wheel is
    /// the same: an app's wheel is saved with both its turns (the bridge's
    /// rule: `thumb_wheel.rs`), so once it has one, neither turn follows.
    static func followingAllApps(_ state: ControlState) -> [Part] {
        guard !state.hasAppOverride else { return [] }
        return switch state.binding {
        case .single(let action): [.plain("Press: \(action.label)")]
        case .tapAndHold(let tap, let hold): [.plain("Press: \(tap.label)"), .plain("Hold: \(hold.label)")]
        case .gesture(let directions): swipes(directions)
        case .wheelHold(let click): [.plain("Press: \(click.label)"), .plain("Hold to scroll sideways")]
        case .thumbWheel(let up, let down): [.up(up.label), .down(down.label)]
        }
    }
}

extension ControlState {
    /// What the button does in all apps besides its press, which an app's
    /// own press takes away in that app. `nil` for a button with a press
    /// alone, and for the thumb wheel.
    var beyondItsPress: String? {
        switch binding {
        case .single, .thumbWheel: nil
        case .tapAndHold: "hold"
        case .gesture: "swipes"
        case .wheelHold: "hold to scroll sideways"
        }
    }

    /// In an app's editor: what choosing a press there costs, or has cost.
    /// Nothing to say of a button that only has a press. For the thumb
    /// wheel, that choosing one turn fixes the other too.
    func overrideNote(app name: String) -> String? {
        if control == .thumbWheel {
            return hasAppOverride
                ? "\(name) has its own wheel. Its turns no longer follow All Apps."
                : "A turn chosen here gives \(name) its own wheel: both turns are saved for it."
        }
        guard let lost = beyondItsPress else { return nil }
        return appOverride == nil
            ? "A press chosen here replaces the whole button in \(name): its \(lost) won’t work there."
            : "In \(name) this button only does the press above. Its \(lost) from All Apps won’t work there."
    }
}

/// An app's name, short enough for the menu above the map.
enum EditingName {
    /// Longer than this is cut, with the whole name in help and for
    /// VoiceOver. A menu button takes the width of its title, whatever room
    /// it's given.
    static let longest = 28

    static func short(_ name: String) -> String {
        name.count > longest ? name.prefix(longest - 1).trimmingCharacters(in: .whitespaces) + "…" : name
    }
}

extension BindingsPanel {
    /// This, if it holds `app`'s buttons (all apps' for `nil`). Choosing
    /// another profile names it before its buttons arrive, and until they do
    /// the ones here belong to the profile before: not to be shown, or
    /// changed, under the new one's name.
    func showing(_ app: String?) -> BindingsPanel? {
        self.app == app ? self : nil
    }

    /// The line under the map: how to change a button, or which ones the app
    /// shown has a setting of its own for. It says whose the setting is, not
    /// that it differs: an app can be given the very action All Apps has.
    /// `app` is that app's name, short enough to quote.
    func hint(app name: String?, hasPicture: Bool) -> String {
        guard let name else {
            return hasPicture
                ? "Click a button on the mouse, or its label, to change what it does."
                : "Click a button to change what it does."
        }
        return controls.contains(where: \.hasAppOverride)
            ? "Buttons marked “\(name) only” have their own setting in \(name)."
            : "Every button does what it does in All Apps. Click one to change it for \(name)."
    }
}

extension ControlState {
    /// The app profile shown sets its own action for this control.
    var hasAppOverride: Bool { appOverride != nil || appOverrideDown != nil }
}

extension MouseControl {
    var label: String {
        switch self {
        case .middle: "Middle button"
        case .back: "Back"
        case .forward: "Forward"
        case .modeShift: "Button behind the wheel"
        case .thumbWheel: "Thumb wheel"
        case .gestureButton: "Gesture button"
        case .hapticPanel: "Haptic panel"
        }
    }

    /// The title of its editor: the control, and the app whose profile is
    /// being changed, so it's never in doubt which one an action goes to.
    func editorTitle(app name: String?) -> String {
        name.map { "\(label) · \($0)" } ?? label
    }
}

extension Direction {
    /// The directions in the order the callouts and inspector list them.
    static let listed: [Direction] = [.click, .up, .down, .left, .right]

    var label: String {
        switch self {
        case .up: "Swipe up"
        case .down: "Swipe down"
        case .left: "Swipe left"
        case .right: "Swipe right"
        case .click: "Press"
        }
    }
}
