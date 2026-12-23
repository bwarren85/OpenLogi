import CoreMediaIO
import Foundation
import Observation
import os

/// Whether the Brio is streaming right now, to MXBar or any other app, kept
/// up to date by CoreMediaIO.
@MainActor
@Observable
final class CameraLive {
    private static let log = Logger(subsystem: "com.bwarren85.mxbar", category: "CameraLive")
    private(set) var isStreaming = false {
        didSet { if isStreaming != oldValue { onStreamingChanged?(isStreaming) } }
    }
    /// Told when streaming starts or stops. The Brio going away is a stop.
    @ObservationIgnored var onStreamingChanged: ((Bool) -> Void)?

    @ObservationIgnored private var device: CMIOObjectID?
    @ObservationIgnored private var listener: CMIOObjectPropertyListenerBlock?
    @ObservationIgnored private var uniqueID: String?
    @ObservationIgnored private var retry: Task<Void, Never>?

    /// Follow the camera with this capture id, or stop following (`nil`).
    func watch(_ uniqueID: String?) {
        guard uniqueID != self.uniqueID else { return }
        self.uniqueID = uniqueID
        stop()
        guard let uniqueID else { return }
        attach(uniqueID, triesLeft: 5)
    }

    /// CoreMediaIO can list the camera a moment after the bridge reports it,
    /// so a miss is retried for a few seconds.
    private func attach(_ uniqueID: String, triesLeft: Int) {
        guard let device = CameraActivity.deviceID(forUID: uniqueID) else {
            guard triesLeft > 0 else {
                Self.log.error("Gave up looking for the camera, so the light won't follow it")
                return
            }
            retry = Task { [weak self] in
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, self.uniqueID == uniqueID else { return }
                self.attach(uniqueID, triesLeft: triesLeft - 1)
            }
            return
        }
        let block: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.read() }
        }
        var address = CameraActivity.runningSomewhereAddress
        guard CMIOObjectAddPropertyListenerBlock(device, &address, .main, block) == kCMIOHardwareNoError
        else {
            Self.log.error("Couldn't watch the camera, so the light won't follow it")
            return
        }
        Self.log.notice("Watching the camera")
        self.device = device
        listener = block
        read()
    }

    private func read() {
        guard let device else { return }
        isStreaming = CameraActivity.isRunningSomewhere(device)
    }

    private func stop() {
        retry?.cancel()
        retry = nil
        if let device, let listener {
            var address = CameraActivity.runningSomewhereAddress
            CMIOObjectRemovePropertyListenerBlock(device, &address, .main, listener)
        }
        device = nil
        listener = nil
        isStreaming = false
    }
}
