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
        let mouse = mouse
        run(isWrite: false) { try $0.pointerPanel(mouse: mouse) }
    }

    func dismissProblem() { problem = nil }

    func setDpi(_ dpi: UInt16) {
        let mouse = mouse
        run { try $0.setDpi(mouse: mouse, dpi: dpi) }
    }

    func setDpiPresets(_ presets: [UInt16]) {
        let mouse = mouse
        run { try $0.setDpiPresets(mouse: mouse, presets: presets) }
    }

    func setPointerSpeed(_ position: Float) {
        let mouse = mouse
        run { try $0.setPointerSpeed(mouse: mouse, position: position) }
    }

    func setReportRate(_ hertz: UInt16) {
        let mouse = mouse
        run { try $0.setReportRate(mouse: mouse, hertz: hertz) }
    }

    func setSmartShift(_ setting: SmartShiftSetting) {
        let mouse = mouse
        run { try $0.setSmartshift(mouse: mouse, setting: setting) }
    }

    func setPressForce(_ force: UInt16) {
        let mouse = mouse
        run { try $0.setPressForce(mouse: mouse, force: force) }
    }

    func setScrollInverted(_ inverted: Bool) {
        let mouse = mouse
        run { try $0.setScrollInverted(mouse: mouse, inverted: inverted) }
    }

    func setHighResolutionScroll(_ high: Bool) {
        let mouse = mouse
        run { try $0.setHighResolutionScroll(mouse: mouse, high: high) }
    }

    func setSmoothScroll(_ smooth: Bool) {
        let mouse = mouse
        run { try $0.setSmoothScroll(mouse: mouse, smooth: smooth) }
    }

    func setWheelHold(_ button: HoldButton, on: Bool) {
        let mouse = mouse
        run { try $0.setWheelHold(mouse: mouse, button: button, on: on) }
    }

    /// Run a bridge call that returns the updated panel.
    private func run(isWrite: Bool = true, _ call: @escaping @Sendable (Bridge) throws -> PointerPanel) {
        calls += 1
        isWorking = true
        let bridge = bridge
        queue.async {
            let result = Result { try call(bridge) }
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
