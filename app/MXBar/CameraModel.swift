import Foundation
import Observation
import Synchronization

/// The Brio's camera panel state, read from and written through the bridge.
///
/// Every bridge call blocks on USB and file I/O, so they run on one serial
/// queue: off the main actor, and in the order they were made, so a slider's
/// last live value can't land after the value it was let go at.
@MainActor
@Observable
final class CameraModel {
    /// `nil` until the first read finishes (or while no Brio is connected).
    var panel: CameraPanel? { state.panel }
    /// The last failure, shown until the next change succeeds or is dismissed.
    var problem: String? { state.problem }
    /// A read or write is in progress.
    var isWorking: Bool { state.isWorking }
    /// What's known of the camera, and which replies may change it: only
    /// those to calls made on the connection it has now.
    private var state = CameraSettingsState()
    /// The connection to the camera as it is now, for a gesture or a slider
    /// to keep: what it sets later is for that camera and no other.
    var connection: CameraSettingsState.Ticket { state.ticket }
    /// The same, for the queue: a call that waited there while the camera was
    /// replaced isn't made.
    @ObservationIgnored private let live = Mutex(CameraSettingsState().ticket)
    /// Told what the preview should open at, whenever that may have changed.
    @ObservationIgnored var onPreviewOpening: ((PreviewOpening) -> Void)?
    @ObservationIgnored private var preference = PreviewPreference() {
        didSet { onPreviewOpening?(preference.opening) }
    }
    /// How long the preview waits for a camera to say what's saved for it.
    /// It's then opened at the usual resolution.
    @ObservationIgnored private let patience: Duration
    /// Counts what has set the zoom, or is about to: see `ScrollZoom`.
    @ObservationIgnored private(set) var zoomChange = 0

    /// Calls made without a bridge, which go nowhere.
    private(set) var ignoredCalls = 0

    /// `nil` in a stand-in, for looking at the camera's views without one.
    @ObservationIgnored private let bridge: Bridge?
    @ObservationIgnored private let queue = DispatchQueue(label: "mxbar.camera", qos: .userInitiated)
    /// Where each moving control is headed, and the value it's gliding
    /// through on the way.
    @ObservationIgnored private var targets: [Control: Int32] = [:]
    @ObservationIgnored private var gliding: [Control: Double] = [:]
    @ObservationIgnored private var glideTimer: Timer?
    @ObservationIgnored private var glideWriteInFlight = false

    init(bridge: Bridge?, patience: Duration = .seconds(2)) {
        self.bridge = bridge
        self.patience = patience
    }

    /// Re-read the panel from the camera.
    func refresh() {
        run { try $0.cameraPanel() }
    }

    /// The agent reported the Brio by its capture id, or that there's none.
    /// A camera that went away, or another one in its place, takes with it
    /// what it reported and what calls still out to it have to say. One
    /// that's there is read: the bridge has already written its saved
    /// settings to a Brio that just appeared.
    func seen(_ id: String?) {
        if state.seen(id) {
            let now = state.ticket
            live.withLock { $0 = now }
            stopGlide()
            preference.connectionChanged(to: id)
            if id != nil, preference.opening == .awaited { limitWait(now) }
        }
        if id != nil { refresh() }
    }

    /// Settings that are slow to come mustn't keep the preview from starting.
    private func limitWait(_ ticket: CameraSettingsState.Ticket) {
        Task { [weak self, patience] in
            try? await Task.sleep(for: patience)
            guard let self, ticket == self.state.ticket else { return }
            self.preference.stopWaiting()
        }
    }

    func dismissProblem() { state.dismissProblem() }

    /// A slider or framing gesture moved: set the camera live without saving.
    /// The camera doesn't jump to `value`; it glides there in small, even
    /// steps, one per frame (see `glide()`). Nothing moves if `connection`,
    /// the one it began on, has ended.
    func drag(_ control: Control, to value: Int32, on connection: CameraSettingsState.Ticket) {
        guard connection == self.connection else { return }
        if control == .zoom { zoomChange += 1 }
        if gliding[control] == nil {
            let current = panel?.controls.first { $0.control == control }?.current ?? value
            gliding[control] = Double(current)
        }
        targets[control] = value
        startGlide()
    }

    /// A slider or gesture begun on `connection` was let go: set and save, if
    /// that's still the camera's.
    func commit(_ control: Control, _ value: Int32, on connection: CameraSettingsState.Ticket) {
        guard connection == self.connection else { return }
        commit(control, value)
    }

    /// A discrete control changed: set and save.
    func commit(_ control: Control, _ value: Int32) {
        if control == .zoom { zoomChange += 1 }
        targets[control] = nil
        gliding[control] = nil
        if targets.isEmpty { stopGlide() }
        run { try $0.commitControl(control: control, value: value) }
    }

    /// Put zoom, pan and tilt back to the camera's defaults and save them.
    func resetFraming() {
        for control in [Control.zoom, .pan, .tilt] {
            guard let info = panel?.adjustable(control) else { continue }
            commit(control, info.default)
        }
    }

    func setAuto(_ auto: Auto, on: Bool) {
        run { try $0.setAuto(mode: auto, on: on) }
    }

    func setFov(_ fov: Fov) {
        run { try $0.setFov(fov: fov) }
    }

    /// A profile sets everything, so what was on its way to the camera by
    /// hand stops where it is.
    func applyProfile(_ id: String) {
        stopGlide()
        zoomChange += 1
        run { try $0.applyProfile(id: id) }
    }

    func saveProfile(named name: String) {
        run { try $0.saveProfile(name: name) }
    }

    func renameProfile(_ from: String, to: String) {
        run { try $0.renameProfile(from: from, to: to) }
    }

    func deleteProfile(_ name: String) {
        run { try $0.deleteProfile(name: name) }
    }

    /// Save the resolution just picked for the preview.
    func setPreviewMode(_ mode: PreviewMode) {
        guard let bridge else { return ignore() }
        let ticket = state.ticket
        let pick = preference.picked(mode)
        queue.async {
            let result = self.isLive(ticket) ? Result { try bridge.setPreviewMode(mode: mode) } : nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.finish(pick, ticket, result) }
            }
        }
    }

    private func finish(_ pick: PreviewPreference.Pick, _ ticket: CameraSettingsState.Ticket,
                        _ result: Result<Void, any Error>?) {
        let isSaved = if case .success = result { true } else { false }
        preference.answered(pick, isSaved: isSaved)
        guard ticket == state.ticket, let result else { return }
        switch result {
        case .success:
            state.succeeded(ticket)
        case .failure(let error):
            state.failed(ticket, describe(error))
        }
    }

    /// The glide's tick, and so the most live writes a second: one per
    /// frame at 30 fps. Each write seizes the camera's USB device; at 60 a
    /// second during zoom changes the Brio dropped off USB once.
    private static let glideTick: TimeInterval = 1.0 / 30
    /// How much of the remaining distance each tick covers. Mouse moves come
    /// in uneven bursts; sending them as they come makes the picture and its
    /// settings visibly step. Covering a share of the gap per frame turns
    /// them into small, even changes.
    private static let glideShare = 0.5

    private func startGlide() {
        guard glideTimer == nil else { return }
        let timer = Timer(timeInterval: Self.glideTick, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.glide() }
        }
        // `.common` keeps it ticking while a slider is being dragged.
        RunLoop.main.add(timer, forMode: .common)
        glideTimer = timer
    }

    private func stopGlide() {
        glideTimer?.invalidate()
        glideTimer = nil
        targets = [:]
        gliding = [:]
    }

    /// One tick: move each control a share of the way to its target, and send
    /// the ones whose value changed in one batch. Returns whether one was
    /// sent, for the tests, which take their own ticks.
    @discardableResult
    func glide() -> Bool {
        // A write still on its way: skip this tick rather than queue up.
        guard !glideWriteInFlight else { return false }
        var values: [ControlValue] = []
        for (control, target) in targets {
            guard let shown = gliding[control] else { continue }
            let gap = Double(target) - shown
            // Pan and tilt only move in whole degrees, so gliding them adds
            // lag and nothing else: they go straight to their target.
            let share = control == .pan || control == .tilt ? 1 : Self.glideShare
            let next = abs(gap) < 1 ? Double(target) : shown + gap * share
            gliding[control] = next
            if next.rounded() != shown.rounded() {
                values.append(ControlValue(control: control, value: Int32(next.rounded())))
            }
        }
        guard !values.isEmpty else {
            // Everything has arrived: rest until the next move.
            glideTimer?.invalidate()
            glideTimer = nil
            return false
        }
        guard let bridge else {
            ignore()
            return false
        }
        glideWriteInFlight = true
        let batch = values
        let ticket = state.ticket
        queue.async {
            // A live value that doesn't land is corrected by the commit.
            if self.isLive(ticket) { try? bridge.previewControls(values: batch) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.glideWriteInFlight = false }
            }
        }
        return true
    }

    /// The camera is still on the connection `ticket` is for.
    nonisolated private func isLive(_ ticket: CameraSettingsState.Ticket) -> Bool {
        live.withLock { $0 } == ticket
    }

    /// Run a bridge call that returns the updated panel. It's dropped if the
    /// camera has been replaced by the time its turn comes: the bridge looks
    /// for the camera as it runs the call, and the saved profiles are kept
    /// per camera, so even a change to those alone would be made to whichever
    /// one is there. Nothing is said of it: what it would have changed is on
    /// show as it was when the camera is back. One already in the bridge
    /// can't be called back, and nor can one made in the moment between the
    /// bridge taking up another camera and telling the app of it.
    private func run(_ call: @escaping @Sendable (Bridge) throws -> CameraPanel) {
        guard let bridge else { return ignore() }
        let ticket = state.begin()
        queue.async {
            let result = self.isLive(ticket) ? Result { try call(bridge) } : nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.finish(ticket, result) }
            }
        }
    }

    private func ignore() { ignoredCalls += 1 }

    private func finish(_ ticket: CameraSettingsState.Ticket, _ result: Result<CameraPanel, any Error>?) {
        let reply: CameraSettingsState.Reply = switch result {
        case .success(let panel): .panel(panel)
        case .failure(let error): .failed(describe(error))
        case nil: .dropped
        }
        let panel = state.finish(ticket, reply)
        // A camera that has since left has nothing to say of this one.
        guard ticket == state.ticket else { return }
        if let panel { preference.read(panel.previewMode) } else { preference.stopWaiting() }
    }
}

private func describe(_ error: any Error) -> String {
    (error as? CameraError)?.message ?? error.localizedDescription
}

extension CameraError {
    /// What to tell the user. (The generated `errorDescription` prints the
    /// raw case.)
    var message: String {
        switch self {
        case .NotConnected: "The MX Brio isn't connected."
        case .Camera(let message): "The camera didn't take the change: \(message)"
        case .Config(let message): "Couldn't save the camera settings: \(message)"
        case .EmptyName: "A profile needs a name."
        case .ReservedName: "That name belongs to a built-in profile."
        case .UnknownProfile(let name): "There's no saved profile called “\(name)”."
        case .InvalidPreviewMode: "That preview mode isn't valid."
        case .NameTaken(let name): "There's already a profile called “\(name)”."
        }
    }
}

#if DEBUG
extension CameraModel {
    /// A camera that reports `panel` and takes no changes, for looking at its
    /// views without one.
    static func standIn(panel: CameraPanel?, isWorking: Bool = false) -> CameraModel {
        let camera = CameraModel(bridge: nil)
        camera.state = CameraSettingsState(panel: panel, isWorking: isWorking)
        return camera
    }
}
#endif
