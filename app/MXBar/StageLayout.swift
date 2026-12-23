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

    /// The largest size with `aspect` (width / height) that fits `size`.
    static func fitted(aspect: CGFloat, in size: CGSize) -> CGSize {
        let width = min(size.width, size.height * aspect)
        return CGSize(width: width, height: width / aspect)
    }
}
