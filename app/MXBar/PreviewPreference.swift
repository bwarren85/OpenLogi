/// The resolution the preview opens at: the owner's latest pick while it's
/// being saved, and otherwise what's saved for the camera.
///
/// Everything the camera reports carries the saved resolution, but a report
/// asked for before a pick is older than the pick, however late it arrives.
struct PreviewPreference {
    /// A pick, or the camera's connection, as it was when a call was made.
    struct Moment: Equatable { fileprivate let count: Int }

    private(set) var now = Moment(count: 0)
    /// What was last known to be saved. `nil` until the camera has said.
    private var saved: PreviewMode??

    /// A resolution was picked and is on its way to be saved.
    mutating func picked() -> Moment {
        now = Moment(count: now.count + 1)
        return now
    }

    /// The camera said what's saved, asked at `moment`. Returns what the
    /// preview should open at from now on, if that's for this to say.
    mutating func read(_ mode: PreviewMode?, asked moment: Moment) -> PreviewMode?? {
        saved = .some(mode)
        return moment == now ? saved : nil
    }

    /// The pick made at `moment` was saved.
    mutating func wasSaved(_ mode: PreviewMode) { saved = .some(mode) }

    /// The pick made at `moment` wasn't saved. Returns what to go back to,
    /// unless another has been made since, or nothing is known.
    func failed(_ moment: Moment) -> PreviewMode?? { moment == now ? saved : nil }

    /// The camera went, or another came. A pick still on its way was for the
    /// one before, and is dropped. Returns what to go back to, if known.
    mutating func connectionChanged() -> PreviewMode?? {
        _ = picked()
        return saved
    }
}

/// What the next start of the preview should do.
struct PreviewRequest {
    /// The resolution to open at.
    var mode: PreviewMode?
    /// `mode` was just picked, so the next start sets it even if another app
    /// is using the camera.
    private var wasPicked = false

    /// `mode` was picked. It may change another app's picture only in the
    /// start that follows at once, so not if nothing `isShowing`.
    mutating func pick(_ mode: PreviewMode, isShowing: Bool) {
        self.mode = mode
        wasPicked = isShowing
    }

    /// The preview is starting. Returns whether its resolution was picked
    /// for this start: a later one, Try Again's included, mustn't change
    /// another app's format.
    mutating func takePick() -> Bool {
        defer { wasPicked = false }
        return wasPicked
    }
}
