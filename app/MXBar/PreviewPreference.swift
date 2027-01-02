/// What the preview opens at when it next starts.
enum PreviewOpening: Equatable {
    /// What's saved for this camera isn't known yet, and is on its way.
    case awaited
    /// This resolution, or the usual one if there's none.
    case at(PreviewMode?)
}

/// The resolution the preview opens at: the owner's latest pick while it's
/// being saved, and otherwise what's saved for the camera.
///
/// What's saved is only good for the camera that said so. It's kept under
/// the camera's capture id, so a Brio back from the KVM opens at once, and
/// one under another id is waited for. The id goes with the USB port, not
/// the camera, so it's never more than a reason not to wait: the settings
/// are read either way.
///
/// Calls answer in the order they're made, so anything read before a pick
/// answers while the pick is still being saved.
struct PreviewPreference {
    /// A resolution that was picked, and the camera it was picked for.
    struct Pick: Equatable {
        fileprivate let count: Int
        fileprivate let camera: String?
        fileprivate let mode: PreviewMode
    }

    /// The camera there is, or the last there was.
    private var camera: String?
    /// What's saved for `camera`. `nil` until it has said, which isn't the
    /// same as having none saved.
    private var saved: PreviewMode??
    /// The latest pick, until the call that saves it has answered.
    private var latest: Pick?
    /// The camera has gone, or another came, since `latest` was made. It may
    /// have been saved all the same.
    private var isAbandoned = false
    /// An answer that settles what's saved is on its way.
    private var isAwaited = true
    private var picks = 0

    var opening: PreviewOpening {
        if let latest, !isAbandoned { return .at(latest.mode) }
        return isAwaited ? .awaited : .at(saved ?? nil)
    }

    /// The agent reported another camera by its capture id, or that there's
    /// none.
    mutating func connectionChanged(to id: String?) {
        if let id, id != camera {
            camera = id
            saved = nil
            latest = nil
        }
        isAbandoned = true
        isAwaited = saved == nil || latest != nil
    }

    /// The camera there is said what's saved for it.
    mutating func read(_ mode: PreviewMode?) {
        saved = .some(mode)
        isAwaited = false
    }

    /// The camera there is couldn't be read, or is taking too long. Until it
    /// says, the preview opens as if nothing were saved.
    mutating func stopWaiting() { isAwaited = false }

    /// A resolution was picked and is on its way to be saved.
    mutating func picked(_ mode: PreviewMode) -> Pick {
        picks += 1
        let pick = Pick(count: picks, camera: camera, mode: mode)
        latest = pick
        isAbandoned = false
        return pick
    }

    /// The call that saves `pick` answered: it was saved, or it failed or was
    /// never made. Saved counts even if the camera has gone since, but only
    /// for that camera.
    mutating func answered(_ pick: Pick, isSaved: Bool) {
        if isSaved, pick.camera == camera { saved = .some(pick.mode) }
        guard pick == latest else { return }
        latest = nil
        if saved != nil { isAwaited = false }
    }
}

/// What the next start of the preview should do.
struct PreviewRequest {
    private(set) var opening = PreviewOpening.awaited
    /// The opening was just picked, so the next start sets it even if another
    /// app is using the camera.
    private var wasPicked = false
    /// A start is held until the opening is known.
    private var isHeld = false

    /// What to open at is known, or has changed. A preview that's running
    /// stays as it is. Returns whether a start was held for this, and is to
    /// be made now.
    mutating func open(_ opening: PreviewOpening) -> Bool {
        self.opening = opening
        return isHeld && opening != .awaited
    }

    /// `mode` was picked. It may change another app's picture only in the
    /// start that follows at once, so not if nothing `isShowing`.
    mutating func pick(_ mode: PreviewMode, isShowing: Bool) {
        opening = .at(mode)
        wasPicked = isShowing
    }

    /// The preview is starting. Returns whether its resolution was picked
    /// for this start: a later one, Try Again's included, mustn't change
    /// another app's format.
    mutating func takePick() -> Bool {
        defer { wasPicked = false }
        return wasPicked
    }

    /// The camera is there to start. Returns the resolution to start at, or
    /// `nil` to hold the start until `open` says to make it.
    mutating func start() -> PreviewMode?? {
        guard case .at(let mode) = opening else {
            isHeld = true
            return nil
        }
        isHeld = false
        return .some(mode)
    }

    /// The preview stopped, and a start that was held with it.
    mutating func stopped() { isHeld = false }
}
