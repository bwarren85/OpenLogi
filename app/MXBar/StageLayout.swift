import CoreGraphics

/// Where the main window's panels go, and how large its picture can be.
struct StageLayout: Equatable {
    enum Panels: Equatable { case hidden, beside, over }

    /// Below this window width the panels float over the stage.
    static let narrowWidth: CGFloat = 860

    let panels: Panels

    init(windowWidth: CGFloat, panelsShown: Bool) {
        panels = if !panelsShown {
            .hidden
        } else if windowWidth < Self.narrowWidth {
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
