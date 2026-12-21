import Foundation
import Observation

/// The Brio's camera panel state, read from and written through the bridge.
///
/// Every bridge call blocks on USB and file I/O, so they run on one serial
/// queue: off the main actor, and in the order they were made, so a slider's
/// last live value can't land after the value it was let go at.
@MainActor
@Observable
final class CameraModel {
    /// `nil` until the first read finishes (or while no Brio is connected).
    private(set) var panel: CameraPanel?
    /// The last failure, shown until the next change succeeds or is dismissed.
    private(set) var problem: String?
    /// A read or write is in progress.
    private(set) var isWorking = false
    /// Called with each panel the camera reports.
    @ObservationIgnored var onPanel: ((CameraPanel) -> Void)?

    @ObservationIgnored private let bridge: Bridge
    @ObservationIgnored private let queue = DispatchQueue(label: "mxbar.camera", qos: .userInitiated)
    @ObservationIgnored private var pendingDrags: [Control: Int32] = [:]
    @ObservationIgnored private var dragInFlight = false
    @ObservationIgnored private var calls = 0

    init(bridge: Bridge) {
        self.bridge = bridge
    }

    /// Re-read the panel from the camera.
    func refresh() {
        run { try $0.cameraPanel() }
    }

    /// The Brio went away: forget what it reported.
    func clear() {
        panel = nil
        problem = nil
        pendingDrags = [:]
    }

    func dismissProblem() { problem = nil }

    /// A slider or framing gesture moved: set the camera live without saving.
    /// Only the newest value per control is sent, batched, at most every
    /// `dragInterval`.
    func drag(_ control: Control, to value: Int32) {
        pendingDrags[control] = value
        if !dragInFlight { sendNextDrag() }
    }

    /// A slider was let go, or a discrete control changed: set and save.
    func commit(_ control: Control, _ value: Int32) {
        pendingDrags[control] = nil
        run { try $0.commitControl(control: control, value: value) }
    }

    func setAuto(_ auto: Auto, on: Bool) {
        run { try $0.setAuto(mode: auto, on: on) }
    }

    func setFov(_ fov: Fov) {
        run { try $0.setFov(fov: fov) }
    }

    func applyProfile(_ id: String) {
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

    func setPreviewMode(_ mode: PreviewMode) {
        let bridge = bridge
        queue.async {
            let result = Result { try bridge.setPreviewMode(mode: mode) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if case .failure(let error) = result { self.problem = describe(error) }
                }
            }
        }
    }

    /// The shortest gap between live writes. Each write seizes the camera's
    /// USB device, which makes the stream stutter, so a drag sends its newest
    /// values about 10 times a second rather than on every mouse move: fewer
    /// hiccups, at the cost of coarser steps.
    private static let dragInterval: TimeInterval = 0.1

    private func sendNextDrag() {
        guard !pendingDrags.isEmpty else {
            dragInFlight = false
            return
        }
        let values = pendingDrags.map { ControlValue(control: $0.key, value: $0.value) }
        pendingDrags = [:]
        dragInFlight = true
        let bridge = bridge
        queue.async {
            // A live value that doesn't land is corrected by the commit.
            try? bridge.previewControls(values: values)
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.dragInterval) {
                MainActor.assumeIsolated { self.sendNextDrag() }
            }
        }
    }

    /// Run a bridge call that returns the updated panel.
    private func run(_ call: @escaping @Sendable (Bridge) throws -> CameraPanel) {
        calls += 1
        isWorking = true
        let bridge = bridge
        queue.async {
            let result = Result { try call(bridge) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.finish(result) }
            }
        }
    }

    private func finish(_ result: Result<CameraPanel, any Error>) {
        calls -= 1
        isWorking = calls > 0
        switch result {
        case .success(let panel):
            self.panel = panel
            problem = nil
            onPanel?(panel)
        case .failure(let error):
            problem = describe(error)
        }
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
        }
    }
}
