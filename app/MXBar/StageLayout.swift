import CoreGraphics
import Observation

/// Whether a page's settings are on show: the saved choice, or, in a narrow
/// window on a page that tucks them away to leave its stage whole, a choice
/// made for the moment.
struct PanelsChoice: Equatable {
    /// Saved: hidden, in any window wide enough to have them beside the
    /// stage, and on a page that doesn't tuck them away.
    var isHidden: Bool
    /// For the moment: opened over the stage of a narrow page that tucks them
    /// away. Never saved, and dropped once the window is wide again.
    var isOpenWhileNarrow = false

    func shows(isNarrow: Bool, tucksWhenNarrow: Bool) -> Bool {
        isNarrow && tucksWhenNarrow ? isOpenWhileNarrow : !isHidden
    }

    /// What the toolbar's button does: it changes the choice that's deciding
    /// now, and leaves the other alone.
    mutating func toggle(isNarrow: Bool, tucksWhenNarrow: Bool) {
        if isNarrow && tucksWhenNarrow {
            isOpenWhileNarrow.toggle()
        } else {
            isHidden.toggle()
        }
    }
}

/// What the main window's pages and the toggle share about its settings that
/// isn't saved: whether it's narrow, and whether they've been opened over a
/// narrow page for the moment.
@MainActor
@Observable
final class NarrowPanels {
    private(set) var isNarrow = false
    var isOpen = false

    /// The window is wide again, or narrow again: either way the next narrow
    /// page starts with its settings tucked away.
    func widthChanged(isNarrow: Bool) {
        guard isNarrow != self.isNarrow else { return }
        self.isNarrow = isNarrow
        isOpen = false
    }

    /// Another page is on show, or the window has just opened or closed: a
    /// narrow page always starts with its settings tucked away, however the
    /// last one was left.
    func pageChanged() {
        isOpen = false
    }
}

/// Where the main window's panels go, and how large its picture can be.
struct StageLayout: Equatable {
    enum Panels: Equatable { case hidden, beside, over }

    /// Below this window width the panels float over the stage.
    static let narrowWidth: CGFloat = 920

    let panels: Panels

    static func isNarrow(_ windowWidth: CGFloat) -> Bool { windowWidth < narrowWidth }

    init(windowWidth: CGFloat, panelsShown: Bool) {
        panels = if !panelsShown {
            .hidden
        } else if Self.isNarrow(windowWidth) {
            .over
        } else {
            .beside
        }
    }

    /// The largest size with `aspect` (width / height) that fits `size`, or
    /// zero when there's no shape to fit or nowhere to fit it.
    static func fitted(aspect: CGFloat, in size: CGSize) -> CGSize {
        guard aspect > 0, aspect.isFinite, size.width > 0, size.height > 0 else { return .zero }
        let width = min(size.width, size.height * aspect)
        return CGSize(width: width, height: width / aspect)
    }

    /// The part of a picture of `size` that panels over its trailing
    /// `covered` points leave in the clear. A point on their edge is theirs.
    static func clearPart(of size: CGSize, covered: CGFloat) -> CGRect {
        CGRect(x: 0, y: 0, width: max(0, size.width - max(0, covered)), height: size.height)
    }
}
