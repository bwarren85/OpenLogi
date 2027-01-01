#if DEBUG
import AppKit
import SwiftUI

/// Every state of a mouse's page that takes a click, an app or a sleeping
/// mouse to reach, without the agent or a mouse. `PanelGallery` puts them in
/// its window with the menu bar panel's and the camera inspector's.
///
/// The mouse drawn here is a grey shape with made-up button positions: the
/// real page shows the mouse's own render, which only the agent's cache has.
enum MouseExample: String, CaseIterable {
    case map = "Q Map, All Apps"
    case mapOwn = "Q Map, Safari changes two buttons"
    case mapNoneOwn = "Q Map, Mail changes none"
    case mapLongName = "Q Map, an app with a long name"
    case mapInLight = "Q Map, light appearance"
    case mapReading = "Q Map, reading the buttons"
    case mapUnread = "Q Map, buttons not read"
    case mapNoRender = "Q Map, no render"
    case mapNarrow = "Q Map, narrow, settings tucked away"
    case mapCovered = "Q Map, narrow, settings opened over it"
    case editor = "Q Editor, All Apps"
    case editorOwn = "Q Editor, Safari's own press"
    case editorInherited = "Q Editor, Safari, a button with swipes"
    case editorWheel = "Q Editor, Safari, thumb wheel"
    case settings = "R Settings, All Apps"
    case settingsApp = "R Settings, Safari open"
    case settingsOpen = "R Settings, everything open"
    case settingsAsleep = "R Settings, mouse asleep"
    case settingsNoPanel = "R Settings, a mouse with a wheel and no panel"
    case settingsReading = "R Settings, being read"
    case settingsInLight = "R Settings, light appearance"

    @MainActor @ViewBuilder var view: some View {
        switch self {
        case .map: MousePageStandIn(buttons: MouseStandIn.buttons())
        case .mapOwn: MousePageStandIn(buttons: MouseStandIn.buttons(app: MouseStandIn.safari))
        case .mapNoneOwn: MousePageStandIn(buttons: MouseStandIn.buttons(app: MouseStandIn.mail))
        case .mapLongName: MousePageStandIn(buttons: MouseStandIn.buttons(app: MouseStandIn.longName))
        case .mapInLight: MousePageStandIn(buttons: MouseStandIn.buttons(app: MouseStandIn.safari), scheme: .light)
        case .mapReading: MousePageStandIn(buttons: .standIn(panels: [], art: MouseStandIn.art, isWorking: true))
        case .mapUnread: MousePageStandIn(buttons: .standIn(panels: [], art: MouseStandIn.art))
        case .mapNoRender: MousePageStandIn(buttons: .standIn(panels: MouseStandIn.panels, art: nil))
        case .mapNarrow:
            MousePageStandIn(buttons: MouseStandIn.buttons(app: MouseStandIn.safari), size: MouseStandIn.narrow)
        case .mapCovered:
            MousePageStandIn(buttons: MouseStandIn.buttons(app: MouseStandIn.safari), size: MouseStandIn.narrow,
                             opensSettings: true)
        case .editor: EditorStandIn(control: .back, buttons: MouseStandIn.buttons())
        case .editorOwn: EditorStandIn(control: .back, buttons: MouseStandIn.buttons(app: MouseStandIn.safari))
        case .editorInherited:
            EditorStandIn(control: .gestureButton, buttons: MouseStandIn.buttons(app: MouseStandIn.safari))
        case .editorWheel:
            EditorStandIn(control: .thumbWheel, buttons: MouseStandIn.buttons(app: MouseStandIn.safari))
        case .settings: MouseSettingsStandIn()
        case .settingsApp: MouseSettingsStandIn(buttons: MouseStandIn.buttons(app: MouseStandIn.safari))
        case .settingsOpen:
            MouseSettingsStandIn(buttons: MouseStandIn.buttons(app: MouseStandIn.safari), isOpen: true, height: 1040)
        case .settingsAsleep:
            MouseSettingsStandIn(pointer: .standIn(panel: .standIn(online: false)), isOpen: true, height: 780)
        case .settingsNoPanel: MouseSettingsStandIn(pointer: .standIn(panel: .standIn(hasPanel: false)))
        case .settingsReading: MouseSettingsStandIn(pointer: .standIn(panel: nil, isWorking: true))
        case .settingsInLight:
            MouseSettingsStandIn(buttons: MouseStandIn.buttons(app: MouseStandIn.safari), isOpen: true,
                                 scheme: .light, height: 1040)
        }
    }
}

/// The mouse's page as `MousePanelView` builds it, with no agent behind it.
private struct MousePageStandIn: View {
    let buttons: ButtonsModel
    var scheme = ColorScheme.dark
    var size = CGSize(width: 1180, height: 680)
    /// Opened over a narrow page for the moment, as the toolbar's button does.
    var opensSettings = false

    @State private var pointer = PointerModel.standIn(panel: .standIn())
    @State private var appScroll = AppScrollModel.standIn()
    @State private var narrow = NarrowPanels()

    var body: some View {
        StageScaffold(tucksPanelsWhenNarrow: true, deviceNotices: [], dismiss: { _ in }) {
        } stage: {
            MouseStage(appScroll: appScroll)
        } bottomBar: {
        } panels: {
            MouseSettings(appScroll: appScroll)
        }
        .frame(width: size.width, height: size.height)
        .background(.windowBackground)
        .environment(buttons)
        .environment(pointer)
        .environment(narrow)
        .environment(LoginItems())
        .defaultAppStorage(.mousePreview(isOpen: false))
        .environment(\.colorScheme, scheme)
        .preferredColorScheme(scheme)
        // After the page has reported its width, which closes them.
        .task { narrow.set(isOpen: opensSettings) }
    }
}

/// A button's editor, as its popover shows it.
private struct EditorStandIn: View {
    let control: MouseControl
    let buttons: ButtonsModel

    var body: some View {
        ActionInspector(control: control)
            .background(.regularMaterial, in: .rect(cornerRadius: 12, style: .continuous))
            .environment(buttons)
            .preferredColorScheme(.dark)
    }
}

/// The mouse's settings as its page's inspector shows them, beside no mouse.
private struct MouseSettingsStandIn: View {
    var buttons = MouseStandIn.buttons()
    var pointer = PointerModel.standIn(panel: .standIn())
    /// Every group open.
    var isOpen = false
    var scheme = ColorScheme.dark
    var height: CGFloat = 560

    @State private var appScroll = AppScrollModel.standIn()

    var body: some View {
        InspectorColumn(section: 0) { } content: {
            MouseSettings(appScroll: appScroll)
        }
        .frame(width: Design.panelColumnWidth, height: height)
        .padding(.horizontal, 16)
        .background { StillLight() }
        .background(.windowBackground)
        .environment(buttons)
        .environment(pointer)
        .defaultAppStorage(.mousePreview(isOpen: isOpen))
        .environment(\.colorScheme, scheme)
        .preferredColorScheme(scheme)
    }
}

// MARK: What the stand-ins report

/// A mouse's buttons, apps and picture, made up.
@MainActor
private enum MouseStandIn {
    static let safari = "com.apple.Safari"
    static let mail = "com.apple.mail"
    /// Not installed, so it shows as its identifier: a name too long for the
    /// menu above the map.
    static let longName = "com.example.standing-desk-reminder-and-posture-coach"
    /// The smallest the main window goes, less its toolbar.
    static let narrow = CGSize(width: 760, height: 540)

    /// The mouse with `app`'s buttons on show.
    static func buttons(app: String? = nil) -> ButtonsModel {
        .standIn(panels: panels, app: app, art: art, catalog: catalog)
    }

    static func action(_ label: String, in category: String = "System") -> ActionChoice {
        ActionChoice(id: label.lowercased(), label: label, category: category)
    }

    static let catalog = [
        action("Middle Click", in: "Mouse"), action("Browser Back", in: "Navigation"),
        action("Browser Forward", in: "Navigation"), action("Mission Control"), action("App Exposé"),
        action("Show Desktop"), action("Launchpad"), action("Previous Desktop"), action("Next Desktop"),
        action("Scroll Left", in: "Scrolling"), action("Scroll Right", in: "Scrolling"),
        action("Zoom In", in: "Scrolling"), action("Zoom Out", in: "Scrolling"), action("New Tab", in: "Browser"),
        action("Toggle SmartShift", in: "Mouse"),
    ]

    /// All Apps, then Safari with a press and the thumb wheel of its own,
    /// then two apps that change nothing.
    static let panels: [BindingsPanel] = {
        let apps = [safari, mail, longName]
        let own: [MouseControl: (ActionChoice?, ActionChoice?)] = [
            .back: (action("New Tab"), nil),
            .thumbWheel: (action("Zoom In"), action("Zoom Out")),
        ]
        return [BindingsPanel(mouse: .master, app: nil, controls: controls(own: [:]), apps: apps),
                BindingsPanel(mouse: .master, app: safari, controls: controls(own: own), apps: apps),
                BindingsPanel(mouse: .master, app: mail, controls: controls(own: [:]), apps: apps),
                BindingsPanel(mouse: .master, app: longName, controls: controls(own: [:]), apps: apps)]
    }()

    private static func controls(own: [MouseControl: (ActionChoice?, ActionChoice?)]) -> [ControlState] {
        let bindings: [(MouseControl, ControlBinding)] = [
            (.middle, .single(action: action("Middle Click"))),
            (.back, .tapAndHold(tap: action("Browser Back"), hold: action("Show Desktop"))),
            (.forward, .single(action: action("Browser Forward"))),
            (.modeShift, .single(action: action("Toggle SmartShift"))),
            (.thumbWheel, .thumbWheel(up: action("Scroll Left"), down: action("Scroll Right"))),
            (.gestureButton, .gesture(directions: [
                DirectionAction(direction: .click, action: action("Mission Control")),
                DirectionAction(direction: .up, action: action("Mission Control")),
                DirectionAction(direction: .down, action: action("App Exposé")),
                DirectionAction(direction: .left, action: action("Previous Desktop")),
                DirectionAction(direction: .right, action: action("Next Desktop")),
            ])),
            (.hapticPanel, .single(action: action("Mission Control"))),
        ]
        return bindings.map { control, binding in
            ControlState(control: control, binding: binding, appOverride: own[control]?.0,
                         appOverrideDown: own[control]?.1, canHold: control != .thumbWheel,
                         canGesture: control == .gestureButton, isDefault: control != .back,
                         thumbWheelReversed: control == .thumbWheel ? false : nil)
        }
    }

    /// A pale shape the size of a render, and where its buttons might be.
    static let art: (MouseArt, NSImage) = {
        let size = CGSize(width: 560, height: 800)
        let image = NSImage(size: size, flipped: true) { bounds in
            NSColor(white: 0.82, alpha: 1).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 90, dy: 40), xRadius: 180, yRadius: 220).fill()
            return true
        }
        let markers: [(MouseControl, Double, Double)] = [
            (.middle, 0.56, 0.22), (.modeShift, 0.60, 0.40), (.thumbWheel, 0.44, 0.58),
            (.gestureButton, 0.30, 0.40), (.forward, 0.33, 0.50), (.hapticPanel, 0.24, 0.55), (.back, 0.36, 0.62),
        ]
        let art = MouseArt(imagePath: "", aspect: size.width / size.height,
                           markers: markers.map { ControlMarker(control: $0.0, x: $0.1, y: $0.2) })
        return (art, image)
    }()
}

private extension PointerPanel {
    /// What an MX Master 4 reports, near enough. Without `hasPanel` it's a
    /// mouse with a wheel and nothing else on its side.
    static func standIn(online: Bool = true, hasPanel: Bool = true) -> PointerPanel {
        PointerPanel(
            online: online,
            dpi: DpiSetting(current: 1600, min: 400, max: 8000, step: 50, presets: [800, 1600, 2400]),
            pointerSpeed: nil,
            reportRate: ReportRateSetting(current: 125, supported: [125, 250, 500]),
            smartshift: SmartShiftSetting(ratchet: true, smart: true, threshold: 16, thresholdMin: 1,
                                          thresholdMax: 50, thresholdDefault: 10, torque: 60),
            force: hasPanel ? ForceSetting(current: 3, min: 1, max: 5, default: 3) : nil,
            scroll: ScrollSetting(inverted: false, highResolution: true, smooth: true, speed: 50),
            thumbWheelSpeed: hasPanel ? 100 : nil,
            wheelHold: hasPanel ? nil : WheelHoldSetting(back: true, forward: false))
    }
}

/// Takes what an app's scrolling asks for and does nothing with it.
private final class NoScroll: ScrollDriver {
    func normalScroll() async throws -> NormalScroll { NormalScroll(sensitivity: nil, smooth: nil, wheel: nil) }
    func applyScroll(_ app: AppScroll, over normal: NormalScroll) async throws {}
    func restoreScrollNow(_ normal: NormalScroll) -> Bool { true }
}

private extension AppScrollModel {
    /// Safari with a speed and a wheel of its own, kept nowhere.
    static func standIn() -> AppScrollModel {
        let model = AppScrollModel(driver: NoScroll(), store: .emptied("preview.mouse.scroll"))
        model.set(AppScroll(speed: 65, smooth: nil, wheel: .freeSpin), for: MouseStandIn.safari)
        return model
    }
}

private extension UserDefaults {
    /// A store of this name with nothing in it, whatever an earlier look left.
    static func emptied(_ name: String) -> UserDefaults {
        guard let store = UserDefaults(suiteName: name) else { return .standard }
        store.removePersistentDomain(forName: name)
        return store
    }

    /// The page's remembered choices for one state: panels shown, and the
    /// settings' groups all open or all closed.
    static func mousePreview(isOpen: Bool) -> UserDefaults {
        let store = emptied("preview.mouse.\(isOpen)")
        store.set(false, forKey: PanelsToggle.key)
        for key in ["mouse.showsScrolling", "mouse.showsWheel", "mouse.showsAdvanced"] {
            store.set(isOpen, forKey: key)
        }
        return store
    }
}
#endif
