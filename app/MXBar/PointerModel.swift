import Foundation
import Observation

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
    private(set) var problem: String?
    /// A read or write is in progress.
    private(set) var isWorking = false

    @ObservationIgnored private let bridge: Bridge
    @ObservationIgnored private let queue: DispatchQueue
    @ObservationIgnored private var calls = 0
    /// What the last refresh was for, so a repeated mice update with nothing
    /// new doesn't re-read the mouse.
    @ObservationIgnored private var lastSeen: (online: Bool, revision: UInt64)?

    init(bridge: Bridge, mouse: MouseId) {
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
        if let lastSeen, lastSeen == now, panel != nil { return }
        lastSeen = now
        refresh()
    }

    func refresh() {
        run(isWrite: false) { try $0.pointerPanel(mouse: $1) }
    }

    func dismissProblem() { problem = nil }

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

    func setWheelHold(_ button: HoldButton, on: Bool) {
        run { try $0.setWheelHold(mouse: $1, button: button, on: on) }
    }

    /// Run a bridge call for this mouse that returns the updated panel.
    private func run(
        isWrite: Bool = true, _ call: @escaping @Sendable (Bridge, MouseId) throws -> PointerPanel
    ) {
        calls += 1
        isWorking = true
        let bridge = bridge
        let mouse = mouse
        queue.async {
            let result = Result { try call(bridge, mouse) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.finish(result, isWrite: isWrite) }
            }
        }
    }

    private func finish(_ result: Result<PointerPanel, Error>, isWrite: Bool) {
        calls -= 1
        isWorking = calls > 0
        switch result {
        case .success(let panel):
            self.panel = panel
            problem = nil
        case .failure(let error):
            problem = (error as? PointerError)?.message ?? error.localizedDescription
            // A write that failed may still have changed something, and a
            // value the mouse changed is shown by reading it again.
            if isWrite, calls == 0 { refresh() }
        }
    }
}

extension PointerError {
    /// What to tell the user. (The generated `errorDescription` prints the
    /// raw case.)
    var message: String {
        switch self {
        case .NotConnected: "MXBar isn't connected to the OpenLogi agent."
        case .NotFound: "The agent doesn't list this mouse."
        case .Asleep: "The mouse is asleep or out of range. Move it to wake it, then try again."
        case .Device(let message): "The mouse didn't take the change: \(message)"
        case .Config(let message): "Couldn't save the setting: \(message)"
        }
    }
}
