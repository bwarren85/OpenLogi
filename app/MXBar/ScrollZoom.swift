import AppKit

/// Scroll-wheel zoom over the preview. SwiftUI has no scroll-wheel gesture on
/// the Mac, so a local event monitor takes wheel events while the pointer is
/// over the preview, and saves the zoom once the wheel rests.
@MainActor
final class ScrollZoom {
    var hovering = false
    /// The zoom last sent while scrolling, until it's saved.
    private(set) var zoom: Int32?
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
            guard let self, self.hovering, event.scrollingDeltaY != 0 else { return event }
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
        hovering = false
        if !saving { save = nil }
        finish()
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
