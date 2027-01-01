import Foundation

/// What starting a preview asks of the camera and the capture session, in
/// the order `PreviewStart` asks it.
protocol PreviewHardware {
    /// Whether another process is streaming from the camera, asked once.
    func use() -> CameraUse
    /// Take the camera's configuration lock. `false` if it can't be had.
    func lock() -> Bool
    func unlock()
    /// Put the camera in the session, with its configuration left open, and
    /// find the format to choose, so that `setFormat` only has to set it.
    /// `false` if it can't be added, with nothing left open.
    func open() -> Bool
    /// Set the saved format. It takes effect as the configuration closes.
    func setFormat()
    /// Close the configuration, leaving the session stopped.
    func close()
    /// Close the configuration and run. `false` if the session didn't.
    func run() -> Bool
}

/// Starts a preview without changing another app's picture.
///
/// Another app can begin streaming at any moment, and the configuration lock
/// doesn't stop it: the lock is over the camera's settings, not its stream.
/// So whether the camera is free is asked twice, before anything is touched
/// and again with the lock held, right before the format is chosen. What's
/// left is the time from that second answer, through the format and its frame
/// durations being set, to the configuration closing, which is when they're
/// applied. Nothing in AVFoundation or CoreMediaIO can hold that shut.
struct PreviewStart: Equatable {
    enum Ending: Equatable {
        /// Running, with the lock held for as long as it does.
        case running
        /// Left alone, and why.
        case refused(String)
        case notAdded, notStarted
        /// Stopped or started again while this was under way.
        case superseded
    }

    let ending: Ending
    /// Another app was streaming when the format was settled.
    var sharesCamera = false
    /// Why the camera's format was left alone, if it was and the preview runs.
    var keptFormat: CameraUse.KeptFormat?

    /// How many times the lock is asked for: a camera that has just come back
    /// can refuse it for a moment.
    static let lockTries = 3

    /// Runs on the preview's queue: `pause` waits. Every ending but `running`
    /// has given the lock back.
    static func run(picked: Bool, on camera: some PreviewHardware, pause: (TimeInterval) -> Void,
                    isCurrent: () -> Bool) -> PreviewStart {
        let first = CameraUse.settled(probe: camera.use, pause: pause, isCurrent: isCurrent)
        guard isCurrent() else { return PreviewStart(ending: .superseded) }
        // Without the lock the session would reset the camera's format, and
        // no answer to "is it free?" lasts as long as a session takes to
        // start. Whoever holds the lock may be about to stream, too.
        guard takeLock(of: camera, pause: pause, isCurrent: isCurrent) else {
            guard isCurrent() else { return PreviewStart(ending: .superseded) }
            let use = first.followed(by: camera.use())
            return PreviewStart(ending: .refused(use.refusal), sharesCamera: use == .inUse)
        }
        guard isCurrent() else {
            camera.unlock()
            return PreviewStart(ending: .superseded)
        }
        guard camera.open() else {
            camera.unlock()
            return PreviewStart(ending: .notAdded)
        }
        // The last look, with nothing but the format itself after it.
        let use = first.followed(by: camera.use())
        guard isCurrent() else {
            camera.close()
            camera.unlock()
            return PreviewStart(ending: .superseded)
        }
        if use.setsFormat(picked: picked) { camera.setFormat() }
        guard camera.run() else {
            camera.unlock()
            return PreviewStart(ending: .notStarted)
        }
        return PreviewStart(ending: .running, sharesCamera: use == .inUse,
                            keptFormat: use.keptFormat(picked: picked))
    }

    private static func takeLock(of camera: some PreviewHardware, pause: (TimeInterval) -> Void,
                                 isCurrent: () -> Bool) -> Bool {
        for attempt in 0..<lockTries {
            guard isCurrent() else { return false }
            if camera.lock() { return true }
            if attempt < lockTries - 1 { pause(CameraUse.retryPause) }
        }
        return false
    }
}
