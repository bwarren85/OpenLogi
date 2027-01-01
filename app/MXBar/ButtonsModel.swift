import AppKit
import Foundation
import ImageIO
import Observation

/// One mouse's button mappings, its render, and the app profile being edited.
///
/// Like `PointerModel`, bridge calls wait on the agent, so they run on one
/// serial queue in the order they were made.
@MainActor
@Observable
final class ButtonsModel {
    let mouse: MouseId
    /// Which profile is shown, its buttons, and which replies may change
    /// them: see `ButtonsState`.
    private var state = ButtonsState()
    /// The buttons of the profile `app` names, once a read made since it was
    /// chosen has answered.
    var shownPanel: BindingsPanel? { state.shownPanel }
    private(set) var art: MouseArt?
    /// `art`'s render, decoded.
    private(set) var artImage: NSImage?
    /// No render could be fetched or found in the cache.
    private(set) var artUnavailable = false
    private(set) var catalog: [ActionChoice] = []
    /// The last failure, shown until the next change succeeds or is dismissed.
    var problem: String? { state.problem.message }
    var isWorking: Bool { state.isWorking }
    /// The app profile shown, by bundle id; `nil` for all apps.
    var app: String? { state.app }
    /// Apps added here that have no override yet. A profile only exists in
    /// the config once it overrides something, so these live here until then.
    private(set) var addedApps: [String] = []

    /// `nil` for a stand-in, whose calls go nowhere.
    @ObservationIgnored private let bridge: Bridge?
    @ObservationIgnored private let queue: DispatchQueue
    /// Told when a change to a button has been made, whichever profile is
    /// shown by then: see `HoldToScrollLink`.
    @ObservationIgnored var onChanged: (() -> Void)?
    @ObservationIgnored private var loadingArt = false
    #if DEBUG
    /// A stand-in's profiles, in place of the agent's.
    @ObservationIgnored private var standInPanels: [BindingsPanel] = []
    #endif
    /// A read was asked for, so `seen` may retry it.
    @ObservationIgnored private var wanted = false
    @ObservationIgnored private var retry = PanelRetry()

    init(bridge: Bridge?, mouse: MouseId) {
        self.bridge = bridge
        self.mouse = mouse
        queue = DispatchQueue(label: "mxbar.buttons.\(mouse)", qos: .userInitiated)
    }

    /// Every app with a profile, saved or just added, in a stable order.
    var apps: [String] {
        let saved = state.panel?.apps ?? []
        return saved + addedApps.filter { !saved.contains($0) }
    }

    /// The agent reported this mouse: read it again if it just woke, or if a
    /// read left no panel (see `PanelRetry`).
    func seen(_ mouse: Mouse?) {
        // The profile shown's buttons, not the one before's: those are still
        // here after a failed read of another app's.
        let read = retry.shouldRead(
            hasIdentity: mouse?.hasIdentity == true, hasPanel: shownPanel != nil, isReading: isWorking)
        if mouse == nil { state.mouseGone() }
        if wanted, read { refresh() }
    }

    func refresh() {
        wanted = true
        guard let bridge else { return showStandIn() }
        if catalog.isEmpty { catalog = bridge.actionCatalog() }
        loadArt()
        let app = app
        run(isWrite: false) { try $0.bindingsPanel(mouse: $1, app: app) }
    }

    func dismissProblem() { state.dismissProblem() }

    func show(app: String?) {
        guard state.show(app: app) else { return }
        refresh()
    }

    /// Start a profile for the app at `url`, or show it if it has one.
    func addApp(at url: URL) {
        guard let id = Bundle(url: url)?.bundleIdentifier else {
            state.refuse("That app has no bundle identifier, so it can't have its own buttons.")
            return
        }
        if !apps.contains(id) { addedApps.append(id) }
        show(app: id)
    }

    func removeApp(_ id: String) {
        addedApps.removeAll { $0 == id }
        if app == id { _ = state.show(app: nil) }
        let app = app
        run { bridge, mouse in
            _ = try bridge.removeAppProfile(mouse: mouse, app: id)
            return try bridge.bindingsPanel(mouse: mouse, app: app)
        }
    }

    func set(_ control: MouseControl, _ slot: BindingSlot, to action: ActionChoice) {
        let app = app
        run { try $0.setBindingAction(mouse: $1, app: app, control: control, slot: slot, action: action.id) }
    }

    func setGestures(_ control: MouseControl, on: Bool) {
        let app = app
        run { bridge, mouse in
            _ = try bridge.setGestureMode(mouse: mouse, control: control, on: on)
            return try bridge.bindingsPanel(mouse: mouse, app: app)
        }
    }

    /// Swap which way the thumb wheel scrolls, in the profile shown.
    func setThumbWheelReversed(_ reversed: Bool) {
        let app = app
        run { try $0.setThumbWheelReversed(mouse: $1, app: app, reversed: reversed) }
    }

    func reset(_ control: MouseControl) {
        let app = app
        run { try $0.resetControl(mouse: $1, app: app, control: control) }
    }

    /// The action a recorded shortcut runs, if the agent can send it.
    func shortcut(_ keys: String) -> ActionChoice? {
        bridge?.shortcutAction(keys: keys)
    }

    private func loadArt() {
        guard let bridge, art == nil, !loadingArt else { return }
        loadingArt = true
        let mouse = mouse
        let cache = DeviceImages.cache.path
        queue.async {
            let art = try? bridge.mouseArt(mouse: mouse, cacheDir: cache)
            let image = art.flatMap { decodeImage(atPath: $0.imagePath) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.loadingArt = false
                    guard let art, let image else {
                        self.artUnavailable = true
                        return
                    }
                    self.art = art
                    self.artImage = image
                    self.artUnavailable = false
                }
            }
        }
    }

    private func run(
        isWrite: Bool = true, _ call: @escaping @Sendable (Bridge, MouseId) throws -> BindingsPanel
    ) {
        guard let bridge else { return }
        let ticket = state.begin(isWrite: isWrite)
        let mouse = mouse
        queue.async {
            let result = Result { try call(bridge, mouse) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.finish(ticket, result) }
            }
        }
    }

    private func finish(_ ticket: ButtonsState.Ticket, _ result: Result<BindingsPanel, Error>) {
        let reply: ButtonsState.Reply = switch result {
        case .success(let panel): .panel(panel)
        case .failure(let error): .failed((error as? BindingError)?.message ?? error.localizedDescription)
        }
        // Whether or not it worked: a change that failed may have been saved.
        if ticket.isWrite { onChanged?() }
        if state.finish(ticket, reply) { refresh() }
    }
}

#if DEBUG
extension ButtonsModel {
    /// A mouse whose profiles are `panels` and which takes no changes, for
    /// looking at its views without one. `art` is its render, `nil` for one
    /// that couldn't be fetched; `isWorking` leaves it reading for good.
    static func standIn(panels: [BindingsPanel], app: String? = nil, art: (MouseArt, NSImage)?,
                        catalog: [ActionChoice] = [], isWorking: Bool = false) -> ButtonsModel {
        let buttons = ButtonsModel(bridge: nil, mouse: .master)
        buttons.standInPanels = panels
        _ = buttons.state.show(app: app)
        buttons.catalog = catalog
        buttons.art = art?.0
        buttons.artImage = art?.1
        buttons.artUnavailable = art == nil
        buttons.showStandIn()
        // Left reading for good.
        if isWorking { _ = buttons.state.begin(isWrite: false) }
        return buttons
    }
}
#endif

private extension ButtonsModel {
    /// The stand-in's profile for the app shown, as a read would bring it.
    func showStandIn() {
        #if DEBUG
        // As a read would: answered at once, or not at all.
        guard let panel = standInPanels.first(where: { $0.app == app }) else { return }
        _ = state.finish(state.begin(isWrite: false), .panel(panel))
        #endif
    }
}

/// The picture in the file at `path`, decoded now rather than when first drawn.
private func decodeImage(atPath path: String) -> NSImage? {
    let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
    guard let source = CGImageSourceCreateWithURL(URL(filePath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, options) else { return nil }
    return NSImage(cgImage: image, size: .zero)
}

extension BindingError {
    /// What to tell the user. (The generated `errorDescription` prints the
    /// raw case.)
    var message: String {
        switch self {
        case .NotFound: "The agent doesn't list this mouse."
        case .NoIdentity: "The mouse hasn't reported an identity to save its buttons under yet."
        case .UnknownAction: "That action isn't available."
        // Not that they "stay": an app's own press replaces the whole
        // button there. The editor doesn't offer these, so this is only
        // seen if the bridge is asked some other way.
        case .OnlyTapInApps: "In an app a button can only be given a press. Holds and swipes are set in All Apps."
        case .NoSuchSlot: "This button can't do that."
        case .Config(let message): "Couldn't save the button setting: \(message)"
        }
    }
}

/// An app's name and icon, from its bundle id.
@MainActor
enum AppInfo {
    // Views ask on every redraw. An app that isn't found isn't cached, so it
    // shows up once installed.
    private static var names: [String: String] = [:]
    private static var icons: [String: NSImage] = [:]

    static func name(_ id: String) -> String {
        if let name = names[id] { return name }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        names[id] = name
        return name
    }

    static func icon(_ id: String) -> NSImage? {
        if let icon = icons[id] { return icon }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        // A menu item draws it at its own size, whatever the view's frame.
        icon.size = NSSize(width: 16, height: 16)
        icons[id] = icon
        return icon
    }
}
