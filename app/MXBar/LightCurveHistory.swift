import Foundation
import Observation

/// One kind of change to the light's curve, and the point it was to.
enum LightCurveEdit: Equatable {
    case movePoint(Int), changeBrightness(Int), changeTemperature(Int)
    case addPoint, deletePoint, reset, keep, undoKeep

    /// After "Undo" in the Edit menu.
    var title: String {
        switch self {
        case .movePoint: "Move Point"
        case .changeBrightness: "Change Brightness"
        case .changeTemperature: "Change Temperature"
        case .addPoint: "Add Point"
        case .deletePoint: "Delete Point"
        case .reset: "Reset Curve"
        case .keep: "Keep Light"
        case .undoKeep: "Restore Curve"
        }
    }
}

/// Puts the curve's changes in the window's undo manager: a drag is one step,
/// and so is a run of the same step from the keyboard.
@MainActor
@Observable
final class LightCurveHistory {
    /// Steps of the same kind closer together than this are one run.
    nonisolated static let runGap: TimeInterval = 1

    /// How many of the curve's changes can be undone.
    private var undoable = 0
    var canUndo: Bool { undoable > 0 }

    /// Sets the curve, and returns the one it replaced.
    @ObservationIgnored var swap: (LightCurve) -> LightCurve = { $0 }
    /// The window's, which goes when the window does.
    @ObservationIgnored private weak var manager: UndoManager?
    /// The curve before the drag under way.
    @ObservationIgnored private var beforeDrag: LightCurve?
    @ObservationIgnored private var run: (edit: LightCurveEdit, last: Date)?

    func use(_ manager: UndoManager) {
        guard manager !== self.manager else { return }
        self.manager = manager
        undoable = 0
        run = nil
    }

    func undo() { manager?.undo() }

    /// A drag is changing the curve from `curve`. Only its first counts.
    func dragging(from curve: LightCurve) { beforeDrag = beforeDrag ?? curve }

    /// The curve went from `before` to `after`. `runTime` is for a single step
    /// that may be one of a run, such as from a held key.
    func record(_ edit: LightCurveEdit, from before: LightCurve, to after: LightCurve, runTime: Date? = nil) {
        let before = beforeDrag ?? before
        beforeDrag = nil
        guard before != after else { return }
        let last = run
        run = runTime.map { (edit, $0) }
        // Undoing the run's first step undoes them all.
        if let last, let runTime, last.edit == edit,
           abs(runTime.timeIntervalSince(last.last)) < Self.runGap { return }
        guard let manager else { return }
        register(edit, restoring: before, in: manager)
        undoable += 1
    }

    private func register(_ edit: LightCurveEdit, restoring curve: LightCurve, in manager: UndoManager) {
        manager.beginUndoGrouping()
        manager.registerUndo(withTarget: self) { [weak manager] history in
            MainActor.assumeIsolated {
                guard let manager else { return }
                history.undoable += manager.isUndoing ? -1 : 1
                history.beforeDrag = nil
                history.run = nil
                // While undoing, this is what redoes it, and the reverse.
                history.register(edit, restoring: history.swap(curve), in: manager)
            }
        }
        manager.setActionName(edit.title)
        manager.endUndoGrouping()
    }
}
