import Foundation
import Synchronization

/// A bridge with no Rust behind it, for running the app's models as they are:
/// nothing connects, and no device is touched. It answers only what's
/// overridden here; anything else would need the real one.
final class FakeBridge: Bridge, @unchecked Sendable {
    /// What was asked of it, in order.
    enum Call: Equatable {
        case cameraPanel, commit(Control, Int32), preview([ControlValue]), setAuto, rename
        case pointerPanel, setWheelHold, bindingsPanel, resetControl
    }

    private struct State {
        var calls: [Call] = []
        var wheelHold: WheelHoldSetting?
        var failsWrites = false
    }

    private let state: Mutex<State>
    private let doors = Mutex<[Door]>([])

    /// Where a call waits inside the bridge until it's let through.
    final class Door: Sendable {
        fileprivate let call: Call
        fileprivate let arrived = Mutex(false)
        fileprivate let semaphore = DispatchSemaphore(value: 0)
        fileprivate init(_ call: Call) { self.call = call }

        var hasArrived: Bool { arrived.withLock { $0 } }
        func open() { semaphore.signal() }
    }

    init(wheelHold: WheelHoldSetting? = nil) {
        state = Mutex(State(wheelHold: wheelHold))
        super.init(noHandle: NoHandle())
    }

    required init(unsafeFromHandle handle: UInt64) { fatalError("The fake has no handle.") }

    var calls: [Call] { state.withLock { $0.calls } }
    var writes: [Call] { calls.filter { if case .commit = $0 { true } else { false } } }

    func count(_ call: Call) -> Int { calls.count { $0 == call } }
    func failWrites() { state.withLock { $0.failsWrites = true } }

    /// The next `call` waits inside the bridge, after reading what it reads,
    /// until the door is opened (or ten seconds, so a failing test ends).
    func hold(_ call: Call) -> Door {
        let door = Door(call)
        doors.withLock { $0.append(door) }
        return door
    }

    private func did(_ call: Call) {
        state.withLock { $0.calls.append(call) }
        let door = doors.withLock { doors in
            doors.firstIndex { $0.call == call }.map { doors.remove(at: $0) }
        }
        guard let door else { return }
        door.arrived.withLock { $0 = true }
        _ = door.semaphore.wait(timeout: .now() + 10)
    }

    // MARK: Camera

    /// Zoomed in, so pan and tilt have somewhere to go.
    static let camera = CameraPanel(
        controls: [
            ControlInfo(control: .zoom, min: 100, max: 400, default: 100, current: 200, choices: []),
            ControlInfo(control: .pan, min: -36000, max: 36000, default: 0, current: 0, choices: []),
            ControlInfo(control: .tilt, min: -36000, max: 36000, default: 0, current: 0, choices: []),
        ],
        autos: [], fov: .wide, profiles: [], activeProfile: nil, previewMode: nil, slowLink: nil)

    override func cameraPanel() throws -> CameraPanel {
        did(.cameraPanel)
        return Self.camera
    }

    override func commitControl(control: Control, value: Int32) throws -> CameraPanel {
        did(.commit(control, value))
        return Self.camera
    }

    override func previewControls(values: [ControlValue]) throws { did(.preview(values)) }

    override func setAuto(mode: Auto, on: Bool) throws -> CameraPanel {
        did(.setAuto)
        return Self.camera
    }

    override func renameProfile(from: String, to: String) throws -> CameraPanel {
        did(.rename)
        return Self.camera
    }

    // MARK: A mouse whose Back button can hold to scroll

    /// As the real one does: the saved settings are read first, and the
    /// answer waits for the mouse.
    override func pointerPanel(mouse: MouseId) throws -> PointerPanel {
        let hold = state.withLock { $0.wheelHold }
        did(.pointerPanel)
        return Self.pointer(hold)
    }

    override func setWheelHold(mouse: MouseId, button: HoldButton, on: Bool) throws -> PointerPanel {
        did(.setWheelHold)
        if state.withLock({ $0.failsWrites }) { throw PointerError.Config(message: "No") }
        return Self.pointer(state.withLock { state in
            state.wheelHold?.back = on
            return state.wheelHold
        })
    }

    override func actionCatalog() -> [ActionChoice] { [] }

    override func mouseArt(mouse: MouseId, cacheDir: String) throws -> MouseArt { throw ArtUnavailable() }
    private struct ArtUnavailable: Error {}

    override func bindingsPanel(mouse: MouseId, app: String?) throws -> BindingsPanel {
        did(.bindingsPanel)
        return BindingsPanel(mouse: mouse, app: app, controls: [], apps: [])
    }

    /// Putting Back back to its default takes hold-to-scroll off it. One that
    /// fails has already saved.
    override func resetControl(mouse: MouseId, app: String?, control: MouseControl) throws -> BindingsPanel {
        did(.resetControl)
        let fails = state.withLock { state in
            state.wheelHold?.back = false
            return state.failsWrites
        }
        if fails { throw BindingError.Config(message: "No") }
        return BindingsPanel(mouse: mouse, app: app, controls: [], apps: [])
    }

    static func pointer(_ hold: WheelHoldSetting?) -> PointerPanel {
        PointerPanel(online: true, dpi: nil, pointerSpeed: nil, reportRate: nil, smartshift: nil, force: nil,
                     scroll: ScrollSetting(inverted: false, highResolution: nil, smooth: false, speed: 50),
                     thumbWheelSpeed: nil, wheelHold: hold)
    }
}

/// Wait for what the models do on their queues, two seconds at most.
@MainActor
func eventually(_ isTrue: () -> Bool) async -> Bool {
    for _ in 0..<400 {
        if isTrue() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return isTrue()
}
