import Foundation
import Observation
import Synchronization

/// One mouse's pointer and scrolling settings, read from and written through
/// the bridge.
///
/// Every bridge call waits on the agent (and the mouse, over Bolt or
/// Bluetooth), so calls run on one serial queue: off the main actor, and in
/// the order they were made.
@MainActor
@Observable
final class PointerModel {
    let mouse: MouseId
    /// `nil` until the first read finishes.
    private(set) var panel: PointerPanel?
    /// The last failure, shown until the next change succeeds or is dismissed.
    var problem: String? { problemState.message }
    private var problemState = ProblemState()
    /// A read or write is in progress.
    private(set) var isWorking = false

    /// `nil` for a stand-in, whose calls go nowhere.
    @ObservationIgnored private let bridge: Bridge?
    @ObservationIgnored private let queue: DispatchQueue
    @ObservationIgnored private var calls = 0
    /// What the last refresh was for, so a repeated mice update with nothing
    /// new doesn't re-read the mouse.
    @ObservationIgnored private var lastSeen: (online: Bool, revision: UInt64)?
    /// Told when a change made here is also a change to one of the mouse's
    /// buttons: see `HoldToScrollLink`.
    @ObservationIgnored var onButtonsChanged: (() -> Void)?
    @ObservationIgnored private var holdToScroll = HoldToScrollLink()

    init(bridge: Bridge?, mouse: MouseId) {
        self.bridge = bridge
        self.mouse = mouse
        queue = DispatchQueue(label: "mxbar.pointer.\(mouse)", qos: .userInitiated)
    }

    /// The agent reported this mouse: re-read when it came online or changed
    /// a setting itself.
    func seen(_ mouse: Mouse?) {
        guard let mouse else {
            lastSeen = nil
            panel = nil
            return
        }
        let now = (online: mouse.online, revision: mouse.settingsRevision)
        // Nothing new, unless what's on show is known to be out of date and
        // nothing is out that would put it right.
        let isStale = holdToScroll.isBehind && calls == 0
        if let lastSeen, lastSeen == now, panel != nil, !isStale { return }
        lastSeen = now
        refresh()
    }

    func refresh() {
        run(isWrite: false) { try $0.pointerPanel(mouse: $1) }
    }

    /// One of the mouse's buttons was changed on the map, which may have been
    /// the one that held the scroll.
    func buttonsChanged() {
        if holdToScroll.buttonChanged(panel: panel, calls: calls) { refresh() }
    }

    func dismissProblem() { problemState.dismiss() }

    func setDpi(_ dpi: UInt16) {
        run { try $0.setDpi(mouse: $1, dpi: dpi) }
    }

    func setDpiPresets(_ presets: [UInt16]) {
        run { try $0.setDpiPresets(mouse: $1, presets: presets) }
    }

    func setPointerSpeed(_ position: Float) {
        run { try $0.setPointerSpeed(mouse: $1, position: position) }
    }

    func setReportRate(_ hertz: UInt16) {
        run { try $0.setReportRate(mouse: $1, hertz: hertz) }
    }

    func setSmartShift(_ setting: SmartShiftSetting) {
        run { try $0.setSmartshift(mouse: $1, setting: setting) }
    }

    func setPressForce(_ force: UInt16) {
        run { try $0.setPressForce(mouse: $1, force: force) }
    }

    func setScrollInverted(_ inverted: Bool) {
        run { try $0.setScrollInverted(mouse: $1, inverted: inverted) }
    }

    func setHighResolutionScroll(_ high: Bool) {
        run { try $0.setHighResolutionScroll(mouse: $1, high: high) }
    }

    func setSmoothScroll(_ smooth: Bool) {
        run { try $0.setSmoothScroll(mouse: $1, smooth: smooth) }
    }

    func setScrollSpeed(_ position: Float) {
        run { try $0.setScrollSpeed(mouse: $1, position: position) }
    }

    func setThumbWheelSpeed(_ position: Float) {
        run { try $0.setThumbWheelSpeed(mouse: $1, position: position) }
    }

    /// Also changes what the button does, which the button map shows.
    func setWheelHold(_ button: HoldButton, on: Bool) {
        run(changesButtons: true) { try $0.setWheelHold(mouse: $1, button: button, on: on) }
    }

    /// Run a bridge call for this mouse that returns the updated panel.
    private func run(
        isWrite: Bool = true, changesButtons: Bool = false,
        _ call: @escaping @Sendable (Bridge, MouseId) throws -> PointerPanel
    ) {
        guard let bridge else { return }
        calls += 1
        isWorking = true
        let mouse = mouse
        queue.async {
            let result = Result { try call(bridge, mouse) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.finish(result, isWrite: isWrite, changesButtons: changesButtons)
                }
            }
        }
    }

    private func finish(_ result: Result<PointerPanel, Error>, isWrite: Bool, changesButtons: Bool) {
        calls -= 1
        isWorking = calls > 0
        // Whether or not it worked: a change that failed may have been saved.
        if HoldToScrollLink.rereadsButtons(isWrite: isWrite, changesButtons: changesButtons) {
            onButtonsChanged?()
        }
        switch result {
        case .success(let panel):
            self.panel = panel
            problemState.succeeded(isWrite: isWrite)
            if holdToScroll.settingsAnswered(panel: panel) { refresh() }
        case .failure(let error):
            let message = (error as? PointerError)?.message ?? error.localizedDescription
            problemState.failed(message, isWrite: isWrite)
            _ = holdToScroll.settingsAnswered(panel: nil)
            // A write that failed may still have changed something, and a
            // value the mouse changed is shown by reading it again.
            if isWrite, calls == 0 { refresh() }
        }
    }
}

extension PointerModel: ScrollDriver {
    func normalScroll() async throws -> NormalScroll {
        try await background { try $0.normalScroll(mouse: $1) }
    }

    func applyScroll(_ app: AppScroll, over normal: NormalScroll) async throws {
        do {
            panel = try await background { try $0.applyAppScroll(mouse: $1, app: app, normal: normal) }
            // Nothing the user asked for, so it leaves a failed change showing.
            problemState.succeeded(isWrite: false)
        } catch let error as PointerError {
            // A mouse that's away or asleep is retried when it returns; the
            // user only needs to know about the rest.
            switch error {
            case .Asleep, .NotFound, .NotConnected: break
            // Not a user's change either, so a later success clears it.
            case .Device, .Config: problemState.failed(error.message, isWrite: false)
            }
            throw error
        }
    }

    func restoreScrollNow(_ normal: NormalScroll) -> Bool {
        guard let bridge else { return false }
        let mouse = mouse
        let done = DispatchSemaphore(value: 0)
        let restored = Mutex(false)
        queue.async {
            let worked = (try? bridge.applyAppScroll(mouse: mouse, app: .none, normal: normal)) != nil
            restored.withLock { $0 = worked }
            done.signal()
        }
        // Quitting shouldn't hang on an agent that doesn't answer.
        guard done.wait(timeout: .now() + 2) == .success else { return false }
        return restored.withLock { $0 }
    }

    /// Run a bridge call in turn with the others and wait for its answer.
    private func background<T: Sendable>(
        _ call: @escaping @Sendable (Bridge, MouseId) throws -> T
    ) async throws -> T {
        guard let bridge else { throw PointerError.NotConnected }
        let mouse = mouse
        return try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result { try call(bridge, mouse) }) }
        }
    }
}

#if DEBUG
extension PointerModel {
    /// A mouse that reports `panel` and takes no changes, for looking at its
    /// views without one.
    static func standIn(panel: PointerPanel?, isWorking: Bool = false) -> PointerModel {
        let pointer = PointerModel(bridge: nil, mouse: .master)
        pointer.panel = panel
        pointer.isWorking = isWorking
        return pointer
    }
}
#endif

extension PointerError {
    /// What to tell the user. (The generated `errorDescription` prints the
    /// raw case.)
    var message: String {
        switch self {
        case .NotConnected: "Emmex isn't connected to Emmex Agent."
        case .NotFound: "The agent doesn't list this mouse."
        case .Asleep: "The mouse is asleep or out of range. Move it to wake it, then try again."
        case .Device(let message): "The mouse didn't take the change: \(message)"
        case .Config(let message): "Couldn't save the setting: \(message)"
        }
    }
}
