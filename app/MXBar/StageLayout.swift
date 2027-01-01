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
/// isn't saved: which pages it's narrow for, and whether they've been opened
/// over a narrow page for the moment.
///
/// The window's width has this one owner. Every page of the window reports
/// it, the camera's from behind a mouse's, and each asks whether it's narrow
/// by its own measure (`DevicePageKind.narrowWidth`), so no two of them can
/// disagree about the same window.
@MainActor
@Observable
final class NarrowPanels {
    /// The pages' narrow widths the window is narrower than. It changes only
    /// as the window crosses one, not with every point of a resize.
    private var narrowerThan: Set<CGFloat> = []
    var isOpen = false

    func isNarrow(for page: DevicePageKind) -> Bool {
        narrowerThan.contains(page.narrowWidth)
    }

    /// A page that tucks its settings away has become narrow, or wide again:
    /// either way it starts with them tucked away.
    func widthChanged(_ width: CGFloat) {
        let pages = DevicePageKind.allCases
        let now = Set(pages.map(\.narrowWidth).filter { width < $0 })
        guard now != narrowerThan else { return }
        let tucking = pages.filter(\.tucksPanelsWhenNarrow).map(\.narrowWidth)
        if tucking.contains(where: { now.contains($0) != narrowerThan.contains($0) }) { isOpen = false }
        narrowerThan = now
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
    /// The same for a mouse's page, which is narrow sooner: its stage holds
    /// the mouse and a column of labels either side. With the settings
    /// beside it, 1060 pt is the least that leaves the mouse its full size
    /// in a window 700 pt tall (264 pt across); at 920 it has 124 pt, and is
    /// smaller than its own labels.
    static let mouseNarrowWidth: CGFloat = 1060

    /// Between the stage and the window's edges, the panels, the banner and
    /// the bottom bar.
    static let margin: CGFloat = 24
    /// How wide the inspector is.
    static let panelColumnWidth: CGFloat = 360
    /// Between the panels and the window's edge.
    static let panelInset: CGFloat = 16
    /// What the panels take from the window's trailing edge.
    static let panelsWidth = panelColumnWidth + panelInset

    /// What the panels take from the stage's trailing edge: nothing unless
    /// they're beside it.
    var widthBesideStage: CGFloat { panels == .beside ? Self.panelsWidth : 0 }

    /// How wide the stage is in a window this wide.
    func stageWidth(inWindow width: CGFloat) -> CGFloat {
        max(0, width - widthBesideStage - 2 * Self.margin)
    }

    let panels: Panels

    /// `narrowWidth` is the page's own: `DevicePageKind.narrowWidth`.
    init(windowWidth: CGFloat, panelsShown: Bool, narrowWidth: CGFloat = StageLayout.narrowWidth) {
        panels = if !panelsShown {
            .hidden
        } else if windowWidth < narrowWidth {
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
