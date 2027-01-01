import Foundation

/// Whether another process is streaming from the camera, as far as
/// CoreMediaIO can say.
enum CameraUse: Equatable, Sendable {
    case free
    case inUse
    /// CoreMediaIO doesn't list the camera yet, or wouldn't say. It lists a
    /// camera a moment after the bridge reports it, which on a KVM is every
    /// time it comes back.
    case unknown
}

extension CameraUse {
    /// How many times a camera that can't be read is asked about.
    static let tries = 8
    /// Between those: two seconds in all, before the preview starts anyway.
    static let retryPause: TimeInterval = 0.25
    /// Before "in use" is believed: this process's own session can still be
    /// winding down when the next one starts.
    static let confirmPause: TimeInterval = 0.3

    /// Asks `probe` until it knows, a bounded number of times, and says what
    /// it settled on. `unknown` is never rounded to `free`.
    ///
    /// Runs where the probe may wait (the preview's queue), never on the main
    /// thread. `isCurrent` turning false ends it early: the start it was for
    /// has been replaced.
    static func settled(tries: Int = CameraUse.tries, probe: () -> CameraUse,
                        pause: (TimeInterval) -> Void, isCurrent: () -> Bool = { true }) -> CameraUse {
        for attempt in 0..<tries {
            guard isCurrent() else { return .unknown }
            switch probe() {
            case .free:
                return .free
            case .inUse:
                pause(confirmPause)
                // Unreadable now, it was in use a moment ago.
                return probe() == .free ? .free : .inUse
            case .unknown:
                if attempt < tries - 1 { pause(retryPause) }
            }
        }
        return .unknown
    }

    /// Whether a preview starting now may choose the camera's format. Only a
    /// camera known to be free, or a resolution the user has just picked:
    /// never on launch, on reconnect or on a guess.
    func setsFormat(picked: Bool) -> Bool {
        self == .free || picked
    }

    /// Whether a preview may start at all. A session started without the
    /// camera's configuration lock resets the camera to the session's own
    /// format, so without the lock it only starts on a camera known to be
    /// free: nobody else's picture can change.
    func mayStart(locked: Bool) -> Bool {
        locked || self == .free
    }

    /// Why a preview that didn't choose the format left it alone.
    enum KeptFormat: Equatable, Sendable {
        /// Another app is streaming at it.
        case forOtherApp
        /// There was no telling whether one is.
        case unsure
    }

    func keptFormat(picked: Bool) -> KeptFormat? {
        guard !setsFormat(picked: picked) else { return nil }
        return self == .unknown ? .unsure : .forOtherApp
    }
}
