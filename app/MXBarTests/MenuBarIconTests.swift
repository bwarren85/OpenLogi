import AppKit
import Testing

struct MenuBarIconTests {
    private static let every: [MenuBarMark] = [false, true].flatMap { live in
        [false, true].flatMap { light in
            [false, true].map { MenuBarMark(isCameraLive: live, isLightOn: light, isMouseLow: $0) }
        }
    }

    private func reds(_ mark: MenuBarMark) -> Int { mark.parts.filter { $0.ink == .red }.count }

    @Test func idleIsThePlainMark() {
        let idle = MenuBarMark()
        #expect(!idle.hasColour)
        #expect(idle.parts.map(\.style) == [.fill, .stroke(width: 3)])
    }

    @Test func theLightFillsTheRingWithoutColour() {
        let lit = MenuBarMark(isLightOn: true)
        #expect(!lit.hasColour)
        #expect(lit.parts.map(\.style) == [.fill, .fill])
    }

    @Test func theCameraAndALowMouseEachAddRed() {
        #expect(reds(MenuBarMark(isCameraLive: true)) == 1)
        #expect(reds(MenuBarMark(isMouseLow: true)) == 1)
        #expect(reds(MenuBarMark(isCameraLive: true, isLightOn: true, isMouseLow: true)) == 2)
    }

    /// Its neighbours in the menu bar mustn't move.
    @Test(arguments: every) func everyStateKeepsTheMarksSize(mark: MenuBarMark) {
        let outline = mark.parts.map { part -> CGRect in
            guard case .stroke(let width) = part.style else { return part.rect }
            return part.rect.insetBy(dx: -width / 2, dy: -width / 2)
        }.reduce(CGRect.null) { $0.union($1) }
        #expect(outline == CGRect(x: 5, y: 7, width: 29, height: 22))
        #expect(MenuBarIcon.image(mark, onDark: true).size == MenuBarIcon.size)
    }

    /// macOS colours a template itself, and would lose the red.
    @Test(arguments: every) func onlyAMarkWithRedIsDrawnInColour(mark: MenuBarMark) {
        #expect(mark.hasColour == (reds(mark) > 0))
        #expect(MenuBarIcon.image(mark, onDark: false).isTemplate == !mark.hasColour)
    }

    @Test func theLabelNamesTheState() {
        #expect(MenuBarMark().label == "MXBar")
        #expect(MenuBarMark(isCameraLive: true, isLightOn: true, isMouseLow: true).label
            == "MXBar, camera live, key light on, mouse battery low")
    }

    @Test func itFollowsTheMenuBarsAppearance() throws {
        for name in [NSAppearance.Name.darkAqua, .vibrantDark] {
            #expect(MenuBarIcon.isDark(try #require(NSAppearance(named: name))))
        }
        for name in [NSAppearance.Name.aqua, .vibrantLight] {
            #expect(!MenuBarIcon.isDark(try #require(NSAppearance(named: name))))
        }
    }

    @Test func onlyANearlyEmptyMouseThatIsntChargingIsLow() {
        func battery(_ percent: UInt8, _ power: PowerState = .discharging) -> Battery {
            Battery(percent: percent, level: .low, power: power)
        }
        #expect(battery(14).isNearlyEmpty)
        #expect(!battery(15).isNearlyEmpty)
        #expect(!battery(5, .charging).isNearlyEmpty)
        #expect(Battery(percent: nil, level: .critical, power: .discharging).isNearlyEmpty)
    }
}
