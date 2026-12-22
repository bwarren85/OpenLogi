import CoreGraphics
import Testing

struct PanelPlacementTests {
    /// A 1710 × 1112 screen with a 38 pt menu bar and the Dock at the bottom.
    private let visible = CGRect(x: 0, y: 111, width: 1710, height: 963)
    private let size = CGSize(width: 360, height: 440)

    private func icon(x: CGFloat, y: CGFloat = 1074) -> CGRect {
        CGRect(x: x, y: y, width: 31, height: 38)
    }

    @Test func hangsUnderTheIconFromItsLeftEdge() {
        let frame = PanelPlacement.frame(size: size, under: icon(x: 900), within: visible)
        #expect(frame == CGRect(x: 900, y: 632, width: 360, height: 440))
    }

    @Test func staysOnScreenAtEitherSide() {
        let right = PanelPlacement.frame(size: size, under: icon(x: 1660), within: visible)
        #expect(right.maxX == visible.maxX - PanelPlacement.margin)
        let left = PanelPlacement.frame(size: size, under: icon(x: -20), within: visible)
        #expect(left.minX == visible.minX + PanelPlacement.margin)
    }

    /// A display left of and below the main one has negative coordinates.
    @Test func staysOnItsOwnDisplay() {
        let display = CGRect(x: -1920, y: -300, width: 1920, height: 1055)
        let frame = PanelPlacement.frame(size: size, under: icon(x: -40, y: 755), within: display)
        #expect(display.contains(frame))
        #expect(frame.maxX == -PanelPlacement.margin)
    }

    @Test func aNewHeightLeavesTheTopWhereItWas() {
        let tall = PanelPlacement.frame(size: size, under: icon(x: 900), within: visible)
        let short = PanelPlacement.frame(size: CGSize(width: 360, height: 260), under: icon(x: 900), within: visible)
        #expect(short.maxY == tall.maxY)
        #expect(short.minX == tall.minX)
    }
}
