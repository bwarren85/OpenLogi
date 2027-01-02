import Foundation
import Synchronization

/// A bridge with no Rust behind it, for running the app's models as they are:
/// nothing connects, and no device is touched. It answers only what's
/// overridden here; anything else would need the real one.
final class FakeBridge: Bridge, @unchecked Sendable {
    /// What was asked of it, in order.
    enum Call: Equatable {
        case cameraPanel, commit(Control, Int32), preview([ControlValue]), setAuto
        case applyProfile, rename, delete, setPreviewMode(PreviewMode)
        case pointerPanel, setWheelHold, bindingsPanel, resetControl
    }

    private struct State {
        var calls: [Call] = []
        var wheelHold: WheelHoldSetting?
        var failsWrites = false
        var failingReads = 0
        var failingPanelReads = 0
        /// The serial of the camera that's plugged in.
        var camera: String? = "one"
        /// What's saved for each camera, by its serial.
        var saved: [String: CameraConfig] = [:]
        /// What each camera is set to.
        var live: [String: [Control: Int32]] = [:]
    }

    /// What's saved for one camera.
    struct CameraConfig: Equatable {
        var controls: [Control: Int32] = [:]
        var profiles: [String: [Control: Int32]] = [:]
        var previewMode: PreviewMode?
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
    func failWrites(_ fails: Bool = true) { state.withLock { $0.failsWrites = fails } }
    /// The next `count` reads of the mouse's settings fail.
    func failReads(_ count: Int) { state.withLock { $0.failingReads = count } }

    /// The next `count` reads of the camera fail, as they answer.
    func failPanelReads(_ count: Int) { state.withLock { $0.failingPanelReads = count } }

    /// Plug in the camera with this serial, or none.
    func plug(_ serial: String?) { state.withLock { $0.camera = serial } }
    func saved(for serial: String) -> CameraConfig { state.withLock { $0.saved[serial] ?? CameraConfig() } }
    func save(_ config: CameraConfig, for serial: String) { state.withLock { $0.saved[serial] = config } }
    func live(_ control: Control, on serial: String) -> Int32? { state.withLock { $0.live[serial]?[control] } }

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

    // As the real one does: a call is for whichever camera is plugged in as
    // it starts, and what it saves is saved under that camera's serial.

    /// The camera a call is for.
    private func connected() throws -> String {
        guard let serial = state.withLock({ $0.camera }) else { throw CameraError.NotConnected }
        return serial
    }

    /// Zoomed in until it's told otherwise, so pan and tilt have somewhere
    /// to go.
    private func panel(_ serial: String) -> CameraPanel {
        let (saved, live) = state.withLock { ($0.saved[serial] ?? CameraConfig(), $0.live[serial] ?? [:]) }
        return CameraPanel(
            controls: [
                ControlInfo(control: .zoom, min: 100, max: 400, default: 100, current: live[.zoom] ?? 200, choices: []),
                ControlInfo(control: .pan, min: -36000, max: 36000, default: 0, current: live[.pan] ?? 0, choices: []),
                ControlInfo(control: .tilt, min: -36000, max: 36000, default: 0, current: live[.tilt] ?? 0, choices: []),
            ],
            autos: [], fov: .wide, profiles: saved.profiles.keys.sorted().map { Profile(id: $0, builtin: false) },
            activeProfile: nil, previewMode: saved.previewMode, slowLink: nil)
    }

    /// A change to what's saved for the camera that's there.
    private func change(_ call: Call, _ body: (inout CameraConfig, inout [Control: Int32]) throws -> Void) throws -> CameraPanel {
        let serial = try connected()
        did(call)
        try state.withLock { state in
            if state.failsWrites { throw CameraError.Config(message: "No") }
            try body(&state.saved[serial, default: CameraConfig()], &state.live[serial, default: [:]])
        }
        return panel(serial)
    }

    override func cameraPanel() throws -> CameraPanel {
        let panel = panel(try connected())
        did(.cameraPanel)
        let fails = state.withLock { state in
            defer { state.failingPanelReads = max(0, state.failingPanelReads - 1) }
            return state.failingPanelReads > 0
        }
        if fails { throw CameraError.Camera(message: "No") }
        return panel
    }

    override func commitControl(control: Control, value: Int32) throws -> CameraPanel {
        try change(.commit(control, value)) { saved, live in
            live[control] = value
            saved.controls[control] = value
        }
    }

    override func previewControls(values: [ControlValue]) throws {
        let serial = try connected()
        did(.preview(values))
        state.withLock { state in
            for value in values { state.live[serial, default: [:]][value.control] = value.value }
        }
    }

    override func setAuto(mode: Auto, on: Bool) throws -> CameraPanel {
        try change(.setAuto) { _, _ in }
    }

    override func applyProfile(id: String) throws -> CameraPanel {
        try change(.applyProfile) { saved, live in
            guard let profile = saved.profiles[id] else { throw CameraError.UnknownProfile(name: id) }
            live.merge(profile) { $1 }
            saved.controls.merge(profile) { $1 }
        }
    }

    override func renameProfile(from: String, to: String) throws -> CameraPanel {
        try change(.rename) { saved, _ in
            guard let profile = saved.profiles.removeValue(forKey: from) else {
                throw CameraError.UnknownProfile(name: from)
            }
            saved.profiles[to] = profile
        }
    }

    override func deleteProfile(name: String) throws -> CameraPanel {
        try change(.delete) { saved, _ in saved.profiles[name] = nil }
    }

    override func setPreviewMode(mode: PreviewMode) throws {
        _ = try change(.setPreviewMode(mode)) { saved, _ in saved.previewMode = mode }
    }

    // MARK: A mouse whose Back button can hold to scroll

    /// As the real one does: the saved settings are read first, and the
    /// answer waits for the mouse.
    override func pointerPanel(mouse: MouseId) throws -> PointerPanel {
        let hold = state.withLock { $0.wheelHold }
        did(.pointerPanel)
        let fails = state.withLock { state in
            defer { state.failingReads = max(0, state.failingReads - 1) }
            return state.failingReads > 0
        }
        if fails { throw PointerError.Device(message: "No") }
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
