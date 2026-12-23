import AppKit
import Testing

struct MenuBarIconTests {
    private static let every: [MenuBarMark] = [false, true].flatMap { live in
        [false, true].flatMap { light in
            [false, true].map { MenuBarMark(isCameraLive: live, isLightOn: light, isMouseLow: $0) }
        }
    }

    private func reds(_ mark: MenuBarMark) -> Int { mark.parts.filter { $0.ink == .red }.count }

    @Test func idleIsThePlateTheMouseCutOutAndTheWheel() {
        let idle = MenuBarMark()
        #expect(!idle.hasColour)
        #expect(idle.parts.map(\.ink) == [.mark, .cut, .mark])
    }

    @Test func theLightGrowsTheDotWithoutColour() throws {
        let lit = MenuBarMark(isLightOn: true)
        #expect(!lit.hasColour)
        let dot = try #require(lit.parts.last), plain = try #require(MenuBarMark().parts.last)
        #expect(dot.rect.width > plain.rect.width)
        #expect(dot.rect.midX == plain.rect.midX && dot.rect.midY == plain.rect.midY)
    }

    @Test func theCameraTurnsTheDotRedAndALowMouseAddsASliver() {
        #expect(MenuBarMark(isCameraLive: true).parts.last?.ink == .red)
        #expect(reds(MenuBarMark(isCameraLive: true)) == 1)
        #expect(reds(MenuBarMark(isMouseLow: true)) == 1)
        #expect(reds(MenuBarMark(isCameraLive: true, isLightOn: true, isMouseLow: true)) == 2)
    }

    /// Its neighbours in the menu bar mustn't move, and nothing is drawn
    /// outside the plate.
    @Test(arguments: every) func everyStateKeepsTheMarksSize(mark: MenuBarMark) {
        #expect(mark.parts.first?.rect == MenuBarMark.plate)
        #expect(mark.parts.allSatisfy { MenuBarMark.plate.contains($0.rect) })
        #expect(MenuBarIcon.image(mark, onDark: true).size == MenuBarIcon.size)
    }

    /// macOS colours a template itself, and would lose the red.
    @Test(arguments: every) func onlyAMarkWithRedIsDrawnInColour(mark: MenuBarMark) {
        #expect(mark.hasColour == (reds(mark) > 0))
        #expect(MenuBarIcon.image(mark, onDark: false).isTemplate == !mark.hasColour)
    }

    @Test func theLabelNamesTheState() {
        #expect(MenuBarMark().label == "Emmex")
        #expect(MenuBarMark(isCameraLive: true, isLightOn: true, isMouseLow: true).label
            == "Emmex, camera live, key light on, mouse battery low")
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
