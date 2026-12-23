import CoreGraphics

/// Where the menu bar panel goes, in screen coordinates (y runs upwards).
enum PanelPlacement {
    /// The gap macOS leaves between the menu bar and a panel.
    static let gap: CGFloat = 2
    /// Kept clear at the sides of the screen.
    static let margin: CGFloat = 8
    /// Clear window kept around the panel's glass for the shadow it casts.
    /// Cut off at the window's edge, the shadow showed only in the corners.
    static let shadowRoom: CGFloat = 32

    /// A panel of `size` hanging under `icon`, their left edges in line, moved
    /// sideways only as far as it must to stay within `visible`, the part of
    /// the icon's screen that windows can use.
    ///
    /// Its top depends on the icon alone, so a panel that changes height grows
    /// and shrinks at the bottom.
    static func frame(size: CGSize, under icon: CGRect, within visible: CGRect) -> CGRect {
        let furthestRight = visible.maxX - margin - size.width
        let x = max(min(icon.minX, furthestRight), visible.minX + margin)
        return CGRect(x: x, y: icon.minY - gap - size.height, width: size.width, height: size.height)
    }
}
