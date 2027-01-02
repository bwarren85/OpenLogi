import AVFoundation
import AppKit
import Observation
import SwiftUI
import Synchronization

/// The Brio's live preview: one capture session, shared by every preview on
/// screen (the camera page and the floating panel), running while at least
/// one of them is visible.
///
/// The camera's format is only ever chosen while no other app is using the
/// camera, and that has to be known: a camera CoreMediaIO can't yet answer
/// for is treated as in use (see `CameraUse`). On macOS a session resets the
/// device to its preset's format when it starts unless this process holds
/// the device's configuration lock, so the lock is held for as long as the
/// preview runs: with a chosen mode when the camera was free, and with the
/// format untouched when it wasn't, or when there was no telling. Without the
/// lock no preview starts (see `PreviewStart`).
@MainActor
@Observable
final class CameraPreview {
    enum Status: Equatable {
        /// No preview is on screen.
        case idle
        /// macOS hasn't asked for Camera access yet.
        case needsAccess
        /// Camera access was refused or is restricted.
        case denied
        case starting
        case running
        /// The Brio isn't connected.
        case unavailable
        case failed(String)
    }

    private(set) var status: Status = .idle
    /// Every frame size and rate the camera offers on its current USB link.
    private(set) var modes: [PreviewMode] = []
    /// What the camera is streaming at.
    private(set) var activeMode: PreviewMode?
    /// Another app was using the camera when the preview started.
    private(set) var sharesCamera = false
    /// Why the preview left the camera's format alone, if it did. It only
    /// changes another app's when a resolution is picked, never on its own.
    private(set) var keptFormat: CameraUse.KeptFormat?
    /// The picture that stands in while the camera starts: see
    /// `LoadingPicture`. `nil` until the owner takes one.
    private(set) var loadingPicture: CGImage?
    /// A loading picture is being taken.
    private(set) var isTakingLoadingPicture = false

    var mirrored: Bool {
        didSet { UserDefaults.standard.set(mirrored, forKey: Keys.mirrored) }
    }
    var showsGrid: Bool {
        didSet { UserDefaults.standard.set(showsGrid, forKey: Keys.grid) }
    }

    /// Only touched on `sessionQueue`, apart from handing it to preview
    /// layers, which AVFoundation allows from the main thread.
    @ObservationIgnored nonisolated(unsafe) let session = AVCaptureSession()
    @ObservationIgnored private let sessionQueue = DispatchQueue(label: "mxbar.preview")
    /// Hands a frame, untouched, to `tap`. Its connection is off except
    /// while a loading picture is being taken, so the camera's frames
    /// aren't taken the whole time it runs. Only touched on
    /// `sessionQueue` once made.
    @ObservationIgnored nonisolated(unsafe) private let frames = AVCaptureVideoDataOutput()
    @ObservationIgnored private let tap = FrameTap()
    /// The device whose configuration lock the running session holds. Only
    /// touched on `sessionQueue`.
    @ObservationIgnored nonisolated(unsafe) private var lockedDevice: AVCaptureDevice?

    @ObservationIgnored private var viewers = 0
    @ObservationIgnored private var uniqueID: String?
    @ObservationIgnored private var request = PreviewRequest()
    /// Counts starts and stops, so only the latest start's result is taken.
    @ObservationIgnored private var generation = 0 {
        didSet { latest.withLock { $0 = generation } }
    }
    /// `generation`, for the session queue: a start that's waiting on
    /// CoreMediaIO gives up once it's no longer the latest.
    @ObservationIgnored private let latest = Mutex(0)

    private enum Keys {
        static let mirrored = "preview.mirrored"
        static let grid = "preview.grid"
    }

    init() {
        let defaults = UserDefaults.standard
        mirrored = defaults.object(forKey: Keys.mirrored) as? Bool ?? true
        showsGrid = defaults.bool(forKey: Keys.grid)
        // As the camera sends them: nothing is converted for this output.
        frames.videoSettings = [:]
        frames.alwaysDiscardsLateVideoFrames = true
        frames.setSampleBufferDelegate(tap, queue: DispatchQueue(label: "mxbar.preview.frames"))
        loadingPicture = LoadingPicture.saved()
        // Camera access is allowed in System Settings, outside MXBar; look
        // again when the user comes back.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.startIfAccessWasMissing() }
        }
    }

    /// A preview came on screen.
    func attach() {
        viewers += 1
        if viewers == 1 { start() }
    }

    /// A preview left the screen.
    func detach() {
        viewers = max(0, viewers - 1)
        if viewers == 0 { stop(then: .idle) }
    }

    /// The Brio appeared (with its capture id) or went away (`nil`).
    func setCamera(_ uniqueID: String?) {
        guard uniqueID != self.uniqueID else { return }
        self.uniqueID = uniqueID
        restartIfShowing()
    }

    /// What to open at the next time the preview starts. One that's running
    /// is left alone; one that was waiting for this starts.
    func setOpening(_ opening: PreviewOpening) {
        if request.open(opening) { start() }
    }

    /// Switch to `mode` now. The preview restarts and sets it, which also
    /// changes the picture in any other app using the camera.
    func choose(_ mode: PreviewMode) {
        guard mode != activeMode else { return setOpening(.at(mode)) }
        request.pick(mode, isShowing: viewers > 0)
        restartIfShowing()
    }

    /// Takes a new loading picture from the camera, starting it for the
    /// moment if nothing is showing it.
    func takeLoadingPicture() {
        guard !isTakingLoadingPicture else { return }
        isTakingLoadingPicture = true
        attach()
        Task {
            // The camera's start, then a moment for its exposure to settle.
            for _ in 0..<50 where status == .starting || status == .idle {
                try? await Task.sleep(for: .milliseconds(100))
            }
            if status == .running {
                try? await Task.sleep(for: .seconds(1.5))
                if let picture = await frameNow() { loadingPicture = picture }
            }
            isTakingLoadingPicture = false
            detach()
        }
    }

    func removeLoadingPicture() {
        LoadingPicture.remove()
        loadingPicture = nil
    }

    /// One frame from the running camera, blurred and saved.
    private func frameNow() async -> CGImage? {
        nonisolated(unsafe) let session = session
        nonisolated(unsafe) let frames = frames
        let tap = tap
        return await withCheckedContinuation { continuation in
            sessionQueue.async {
                guard session.isRunning, let connection = frames.connection(with: .video) else {
                    return continuation.resume(returning: nil)
                }
                // Switching it on makes the camera's stream start over, so
                // the first frame can be a second away.
                connection.isEnabled = true
                let frame = tap.nextFrame(within: 4)
                connection.isEnabled = false
                continuation.resume(returning: frame.flatMap(LoadingPicture.make))
            }
        }
    }

    func requestAccess() {
        AVCaptureDevice.requestAccess(for: .video) { _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.restartIfShowing() }
            }
        }
    }

    /// Try again after a start that failed: the other app may have let go.
    /// Not a pick, so it chooses no format a start on its own wouldn't.
    func retry() { restartIfShowing() }

    private func startIfAccessWasMissing() {
        guard viewers > 0, status == .denied || status == .needsAccess else { return }
        start()
    }

    private func restartIfShowing() {
        guard viewers > 0 else { return }
        stop(then: .starting)
        start()
    }

    private func start() {
        // A pick applies to this start only. If it can't run, a later
        // automatic one mustn't change another app's format.
        let picked = request.takePick()
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            status = .needsAccess
            return
        default:
            status = .denied
            return
        }
        guard let uniqueID else {
            status = .unavailable
            return
        }
        status = .starting
        // Held until what's saved for this camera is known: `setOpening`.
        guard let preferred = request.start() else { return }
        generation += 1
        let generation = generation
        sessionQueue.async { [weak self] in
            guard let self else { return }
            let outcome = self.run(uniqueID: uniqueID, preferred: preferred, picked: picked,
                                   generation: generation)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.started(outcome, generation: generation) }
            }
        }
    }

    private func stop(then next: Status) {
        generation += 1
        request.stopped()
        status = next
        // The session is only ever touched on `sessionQueue`, which is
        // where this closure runs.
        nonisolated(unsafe) let session = session
        sessionQueue.async { [weak self] in
            session.stopRunning()
            session.beginConfiguration()
            session.inputs.forEach(session.removeInput)
            session.commitConfiguration()
            self?.releaseLock()
        }
    }

    nonisolated private func releaseLock() {
        lockedDevice?.unlockForConfiguration()
        lockedDevice = nil
    }

    private struct Outcome: Sendable {
        var failure: Status?
        var modes: [PreviewMode] = []
        var active: PreviewMode?
        var sharesCamera = false
        var keptFormat: CameraUse.KeptFormat?
    }

    /// Take the result of the start numbered `generation`.
    private func started(_ outcome: Outcome, generation: Int) {
        // A stop or restart since this start was queued wins.
        guard generation == self.generation, viewers > 0 else { return }
        modes = outcome.modes
        activeMode = outcome.active
        sharesCamera = outcome.sharesCamera
        keptFormat = outcome.keptFormat
        status = outcome.failure ?? .running
    }

    /// Build and start the session. Runs on `sessionQueue`.
    nonisolated private func run(uniqueID: String, preferred: PreviewMode?, picked: Bool,
                                 generation: Int) -> Outcome {
        guard let device = AVCaptureDevice(uniqueID: uniqueID) else {
            return Outcome(failure: .unavailable)
        }
        let input: AVCaptureDeviceInput
        do {
            input = try AVCaptureDeviceInput(device: device)
        } catch {
            return Outcome(failure: .failed(error.localizedDescription))
        }
        // Asked before this session starts, so any use is another app's.
        // (`isInUseByAnotherApplication` stays false while FaceTime streams.)
        let modes = PreviewFormats.offered(by: device)
        let camera = SessionCamera(device: device, input: input, session: session, frames: frames,
                                   mode: PreviewFormats.resolve(preferred, among: modes))
        let start = PreviewStart.run(picked: picked, on: camera,
                                     pause: { Thread.sleep(forTimeInterval: $0) },
                                     isCurrent: { self.latest.withLock { $0 } == generation })
        // Whatever became of it, the resolutions stay on show.
        var outcome = Outcome(modes: modes, sharesCamera: start.sharesCamera, keptFormat: start.keptFormat)
        switch start.ending {
        case .running:
            // Held until the preview stops; see the type's documentation.
            lockedDevice = device
            outcome.active = PreviewFormats.active(on: device)
        case .refused(let why): outcome.failure = .failed(why)
        case .notAdded: outcome.failure = .failed("The camera couldn't be added to the preview.")
        case .notStarted: outcome.failure = .failed("The camera didn't start. Another app may be using it.")
        // Never shown: a later start or stop has the say.
        case .superseded: outcome.failure = .idle
        }
        return outcome
    }
}

/// The real camera and session behind `PreviewStart`, used on the session's
/// queue.
private final class SessionCamera: PreviewHardware {
    let device: AVCaptureDevice
    let input: AVCaptureDeviceInput
    let session: AVCaptureSession
    let frames: AVCaptureVideoDataOutput
    /// The size and rate to choose, if it comes to that.
    private let mode: PreviewMode?
    /// The same as the device has it, found as the session opens.
    private var choice: PreviewFormats.Choice?

    init(device: AVCaptureDevice, input: AVCaptureDeviceInput, session: AVCaptureSession,
         frames: AVCaptureVideoDataOutput, mode: PreviewMode?) {
        (self.device, self.input, self.session, self.frames, self.mode) = (device, input, session, frames, mode)
    }

    func use() -> CameraUse { CameraActivity.use(uniqueID: device.uniqueID) }

    func lock() -> Bool { (try? device.lockForConfiguration()) != nil }

    func unlock() { device.unlockForConfiguration() }

    func open() -> Bool {
        session.beginConfiguration()
        guard session.canAddInput(input) else {
            session.commitConfiguration()
            return false
        }
        session.addInput(input)
        if !session.outputs.contains(frames), session.canAddOutput(frames) { session.addOutput(frames) }
        frames.connection(with: .video)?.isEnabled = false
        // Going through the formats takes a while, so it's done here: the
        // last look at who has the camera comes after this.
        choice = mode.flatMap { PreviewFormats.choice(of: $0, on: device) }
        return true
    }

    func setFormat() {
        if let choice { PreviewFormats.apply(choice, to: device) }
    }

    func close() { session.commitConfiguration() }

    func run() -> Bool {
        session.commitConfiguration()
        session.startRunning()
        return session.isRunning
    }
}

/// Reading and choosing the camera's frame sizes and rates.
enum PreviewFormats {
    /// The mode a preview opens at when none was picked.
    static let fallback = PreviewMode(width: 1280, height: 720, fps: 30)

    /// Every distinct size and whole frame rate the device offers, largest
    /// and fastest first.
    nonisolated static func offered(by device: AVCaptureDevice) -> [PreviewMode] {
        var modes = Set<PreviewMode>()
        for format in device.formats {
            let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            for range in format.videoSupportedFrameRateRanges {
                let fps = UInt32(range.maxFrameRate.rounded())
                guard size.width > 0, size.height > 0, fps > 0 else { continue }
                modes.insert(PreviewMode(width: UInt32(size.width), height: UInt32(size.height), fps: fps))
            }
        }
        return modes.sorted {
            ($0.width, $0.height, $0.fps) > ($1.width, $1.height, $1.fps)
        }
    }

    /// `preferred` if the camera offers it, else 720p at 30 fps, else the
    /// first mode offered.
    nonisolated static func resolve(_ preferred: PreviewMode?, among modes: [PreviewMode]) -> PreviewMode? {
        if let preferred, modes.contains(preferred) { return preferred }
        if modes.contains(fallback) { return fallback }
        return modes.first
    }

    /// One of a device's own formats, and the frame duration to run it at.
    /// The duration is one the format itself reports, so it can't fall
    /// outside the format's range (which AVFoundation answers with an
    /// exception, not an error).
    struct Choice {
        fileprivate let format: AVCaptureDevice.Format
        fileprivate let duration: CMTime
    }

    /// The device's format for `mode`. Only reads, so it needs no lock.
    nonisolated static func choice(of mode: PreviewMode, on device: AVCaptureDevice) -> Choice? {
        let candidates = device.formats.compactMap { format -> (AVCaptureDevice.Format, AVFrameRateRange)? in
            let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            guard UInt32(size.width) == mode.width, UInt32(size.height) == mode.height else { return nil }
            guard let range = format.videoSupportedFrameRateRanges
                .first(where: { UInt32($0.maxFrameRate.rounded()) == mode.fps }) else { return nil }
            return (format, range)
        }
        // Prefer the camera's uncompressed 4:2:0 output, the cheapest to draw.
        let chosen = candidates.first {
            CMFormatDescriptionGetMediaSubType($0.0.formatDescription)
                == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        } ?? candidates.first
        return chosen.map { Choice(format: $0.0, duration: $0.1.minFrameDuration) }
    }

    /// Set `choice` on the device it came from, which this process has locked
    /// for configuration.
    nonisolated static func apply(_ choice: Choice, to device: AVCaptureDevice) {
        device.activeFormat = choice.format
        device.activeVideoMinFrameDuration = choice.duration
        device.activeVideoMaxFrameDuration = choice.duration
    }

    /// The size and rate the device is streaming at.
    nonisolated static func active(on device: AVCaptureDevice) -> PreviewMode? {
        let size = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        let duration = device.activeVideoMinFrameDuration
        guard size.width > 0, size.height > 0, duration.isValid, duration.seconds > 0 else { return nil }
        return PreviewMode(width: UInt32(size.width), height: UInt32(size.height),
                           fps: UInt32((1 / duration.seconds).rounded()))
    }
}

#if DEBUG
extension CameraPreview {
    /// A preview that says it's running at `active` and never opens a camera,
    /// for looking at the camera's views without one.
    static func standIn(modes: [PreviewMode], active: PreviewMode?, sharesCamera: Bool = false,
                        keptFormat: CameraUse.KeptFormat? = nil) -> CameraPreview {
        let preview = CameraPreview()
        preview.modes = modes
        preview.activeMode = active
        preview.sharesCamera = sharesCamera
        preview.keptFormat = keptFormat
        preview.status = modes.isEmpty ? .idle : .running
        return preview
    }
}
#endif
