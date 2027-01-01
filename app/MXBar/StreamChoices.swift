/// What the Format menus offer, and what the line under them says, from the
/// modes the camera has and the one it's streaming at.
struct StreamChoices {
    let modes: [PreviewMode]
    /// `nil` while nothing is streaming to the preview.
    let active: PreviewMode?
    /// The preview is starting: a pick made now would replace the one being
    /// applied.
    var isStarting = false

    /// The short list of sizes the camera offers, plus the one it's streaming
    /// at if another app chose something else.
    var sizes: [FrameSize] {
        var sizes = FrameSize.offered.filter { size in modes.contains(where: size.matches) }
        if let active, !sizes.contains(where: { $0.matches(active) }) {
            sizes.append(FrameSize(width: active.width, height: active.height))
        }
        return sizes
    }

    /// The short list of rates the current size offers, plus the active one.
    /// None without a current size.
    var rates: [UInt32] {
        guard let active else { return [] }
        var rates = FrameSize.rates.filter { fps in
            modes.contains { $0.width == active.width && $0.height == active.height && $0.fps == fps }
        }
        if !rates.contains(active.fps) { rates.append(active.fps) }
        return rates.sorted()
    }

    /// A size can be picked without a preview running, which starts one.
    /// Not when the camera's own modes are all ones that aren't offered.
    var canPickSize: Bool { !isStarting && !sizes.isEmpty }
    var canPickRate: Bool { !isStarting && !modes.isEmpty && !rates.isEmpty }

    /// The mode for a picked size: at the current rate if the size has it,
    /// else the fastest listed rate it does have.
    func mode(for size: FrameSize) -> PreviewMode? {
        let offered = modes.filter(size.matches)
        let fps = active.map(\.fps).flatMap { fps in offered.first { $0.fps == fps }?.fps }
            ?? FrameSize.rates.reversed().first { fps in offered.contains { $0.fps == fps } }
            ?? offered.first?.fps
        return fps.map { PreviewMode(width: size.width, height: size.height, fps: $0) }
    }

    /// Who else the resolution affects. `hasFailed` is a preview that isn't
    /// running because it couldn't start, or was refused.
    func note(hasFailed: Bool, sharesCamera: Bool, keptFormat: CameraUse.KeptFormat?) -> String {
        if hasFailed {
            guard canPickSize else { return "The preview isn’t running, so there are no resolutions to pick from." }
            return "The preview isn’t running. Picking a resolution saves it and tries again. If the preview then starts, any other app using the camera changes to it too."
        }
        return switch keptFormat {
        case .forOtherApp:
            "Another app is using the camera, so the preview kept its resolution. Picking one here changes it in that app too."
        case .unsure:
            "Emmex couldn’t tell whether another app is using the camera, so the preview kept its resolution. Picking one here sets it."
        case nil where sharesCamera:
            "This resolution also applies to the other app using the camera."
        case nil:
            "Apps that open the camera while the preview is showing get this resolution too."
        }
    }
}

/// A frame size in the resolution picker.
struct FrameSize: Hashable {
    let width: UInt32
    let height: UInt32

    /// The sizes worth offering; the camera has many smaller ones.
    static let offered = [
        FrameSize(width: 3840, height: 2160),
        FrameSize(width: 2560, height: 1440),
        FrameSize(width: 1920, height: 1080),
        FrameSize(width: 1280, height: 720),
    ]
    /// The frame rates worth offering.
    static let rates: [UInt32] = [24, 30, 60]

    func matches(_ mode: PreviewMode) -> Bool { mode.width == width && mode.height == height }

    var label: String {
        switch (width, height) {
        case (3840, 2160): "4K (3840 × 2160)"
        case (2560, 1440): "1440p (2560 × 1440)"
        case (1920, 1080): "1080p (1920 × 1080)"
        case (1280, 720): "720p (1280 × 720)"
        default: "\(width) × \(height)"
        }
    }
}
