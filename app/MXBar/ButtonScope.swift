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
            return Self(symbol: symbol, text: text, spoken: "\(direction.label): \(text)")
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
            parts = if state.control == .thumbWheel {
                [.up(state.appOverride?.label ?? "Same as All Apps"),
                 .down(state.appOverrideDown?.label ?? "Same as All Apps")]
            } else {
                [.plain(state.appOverride?.label ?? "")]
            }
            return
        }
        parts = switch state.binding {
        case .single(let action): [.plain(action.label)]
        case .tapAndHold(let tap, let hold): [.plain(tap.label), .plain("Hold: \(hold.label)")]
        case .gesture(let directions):
            Direction.listed.compactMap { direction in
                directions.first { $0.direction == direction }.map { .swipe(direction, $0.action.label) }
            }
        case .wheelHold(let click): [.plain(click.label), .plain("Hold to scroll sideways")]
        case .thumbWheel(let up, let down): [.up(up.label), .down(down.label)]
        }
    }
}

extension ControlSummary {
    /// What a control still does as in all apps while an app's profile is
    /// shown: the press, or a turn of the thumb wheel, until the app sets
    /// its own, and always its hold and its swipes, which an app can't set.
    static func followingAllApps(_ state: ControlState) -> [Part] {
        let press: (ActionChoice) -> [Part] = { state.appOverride == nil ? [.plain("Press: \($0.label)")] : [] }
        return switch state.binding {
        case .single(let action): press(action)
        case .tapAndHold(let tap, let hold): press(tap) + [.plain("Hold: \(hold.label)")]
        case .gesture(let directions):
            Direction.listed.compactMap { direction in
                guard direction != .click || state.appOverride == nil else { return nil }
                return directions.first { $0.direction == direction }.map { .swipe(direction, $0.action.label) }
            }
        case .wheelHold(let click): press(click) + [.plain("Hold to scroll sideways")]
        case .thumbWheel(let up, let down):
            (state.appOverride == nil ? [.up(up.label)] : []) + (state.appOverrideDown == nil ? [.down(down.label)] : [])
        }
    }
}

extension MouseControl {
    /// The title of its editor: the control, and the app whose profile is
    /// being changed, so it's never in doubt which one an action goes to.
    func editorTitle(app name: String?) -> String {
        name.map { "\(label) · \($0)" } ?? label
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
}

extension BindingsPanel {
    /// The line under the map: how to change a button, or which ones the app
    /// shown changes. `app` is that app's name, short enough to quote.
    func hint(app name: String?, hasPicture: Bool) -> String {
        guard let name else {
            return hasPicture
                ? "Click a button on the mouse, or its label, to change what it does."
                : "Click a button to change what it does."
        }
        return controls.contains(where: \.hasAppOverride)
            ? "Buttons marked “\(name) only” differ from All Apps."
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
