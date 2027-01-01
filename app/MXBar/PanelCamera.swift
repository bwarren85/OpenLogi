/// What the top of the menu bar panel has to show.
enum PanelCamera: Equatable {
    /// The first scan for the camera hasn't finished.
    case searching
    case notConnected
    /// The preview is explaining why there's no picture, so nothing is drawn
    /// over or under it.
    case message
    /// A picture, or one about to start, with what the row under it says.
    case picture(PictureStatus)

    enum PictureStatus: Equatable {
        /// The camera is starting. What shows is the loading picture or the
        /// placeholder, so nothing here says it's streaming.
        case starting
        /// Streaming to MXBar.
        case live
        /// Streaming, and another app had the camera when the preview started.
        case shared
        /// Running, but not counted as streaming yet. Nothing is said.
        case quiet
    }

    /// Where the live preview is, as far as the panel cares.
    enum Preview: Equatable {
        /// Saying why there's no picture: no access, no camera, or a failure.
        case explaining
        /// Idle or starting.
        case waiting
        case running
    }

    /// - Parameters:
    ///   - isFound: Whether the last scan found the camera; `nil` until the
    ///     first one finishes.
    ///   - sharesCamera: As of the preview's start, the only time MXBar can
    ///     tell its own use of the camera from another app's.
    ///   - isStreaming: The camera counts as streaming, to any app. The count
    ///     can trail the preview saying it's running.
    init(isFound: Bool?, preview: Preview, sharesCamera: Bool, isStreaming: Bool) {
        guard let isFound else {
            self = .searching
            return
        }
        guard isFound else {
            self = .notConnected
            return
        }
        self = switch preview {
        case .explaining: .message
        case .waiting: .picture(.starting)
        case .running where sharesCamera: .picture(.shared)
        case .running: .picture(isStreaming ? .live : .quiet)
        }
    }
}

extension PanelCamera.PictureStatus {
    /// The words for it; `nil` when there's nothing to say.
    var label: String? {
        switch self {
        case .starting: "Starting camera…"
        case .live: "Live"
        case .shared: "In use by another app"
        case .quiet: nil
        }
    }

    /// Whether the red dot goes with it: only while the camera is streaming,
    /// never for the loading picture alone.
    var marksStream: Bool { self == .live || self == .shared }
}
