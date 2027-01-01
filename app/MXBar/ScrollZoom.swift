import AppKit

/// Scroll-wheel zoom over the preview. SwiftUI has no scroll-wheel gesture on
/// the Mac, so a local event monitor takes wheel events while the pointer is
/// over the preview, and saves the zoom once the wheel rests. The monitor sees
/// every event in the app, so those over a panel covering the preview are left
/// to scroll the panel.
@MainActor
final class ScrollZoom {
    /// Where the pointer is on the preview, covered or not.
    var pointer: CGPoint?
    /// The part of the preview no panel covers.
    var clearPart = CGRect.zero
    /// Whether the wheel zooms. Worked out for each event, as panels come and
    /// go under a pointer that stays still.
    var isOverPicture: Bool { pointer.map(clearPart.contains) ?? false }
    /// The zoom last sent while scrolling, until it's saved.
    private(set) var zoom: Int32?
    /// The camera's `zoomChange` that `zoom` was.
    private var change: Int?
    private var monitor: Any?
    private var commit: Task<Void, Never>?
    /// Saves `zoom`, while that's still to be done.
    private var save: (() -> Void)?
    private let rest: Duration

    /// `rest` is how long the wheel stays still before the zoom is saved.
    init(rest: Duration = .milliseconds(400)) { self.rest = rest }

    func start(_ handle: @escaping (NSEvent) -> Void) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, self.isOverPicture, event.scrollingDeltaY != 0 else { return event }
            handle(event)
            return nil
        }
    }

    /// Stop zooming. A zoom still waiting for the wheel to rest is saved now,
    /// or dropped without `saving`, when there's no camera to save it to.
    /// Where the pointer was is forgotten, as it may move while stopped.
    func stop(saving: Bool = true) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        pointer = nil
        if !saving { save = nil }
        finish()
    }

    /// The wheel zoomed `camera` by `factor`: live now, and saved once the
    /// wheel rests. Anything that sets the zoom in the meantime (a pinch, the
    /// slider, a reset, a profile) has the last word: this zoom is then never
    /// saved, and the next turn of the wheel starts from the camera's own.
    func zoom(_ camera: CameraModel, by factor: Double) {
        guard let info = camera.panel?.adjustable(.zoom) else { return }
        let waiting = change == camera.zoomChange ? zoom : nil
        let next = Int32(min(Double(info.max), max(Double(info.min), (Double(waiting ?? info.current) * factor).rounded())))
        let connection = camera.connection
        camera.drag(.zoom, to: next, on: connection)
        let change = camera.zoomChange
        self.change = change
        zoomed(to: next) {
            guard change == camera.zoomChange else { return }
            camera.commit(.zoom, $0, on: connection)
        }
    }

    /// The wheel zoomed to `zoom`, for `save` to save once it rests.
    func zoomed(to zoom: Int32, save: @escaping @MainActor (Int32) -> Void) {
        self.zoom = zoom
        self.save = { save(zoom) }
        commit?.cancel()
        commit = Task { [weak self, rest] in
            try? await Task.sleep(for: rest)
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    /// Save the zoom, if one is waiting, and forget it: a slider or a profile
    /// may have changed it by the next scroll.
    private func finish() {
        commit?.cancel()
        commit = nil
        zoom = nil
        let save = save
        self.save = nil
        save?()
    }
}
