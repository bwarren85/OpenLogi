import Foundation
import Testing

struct StageLayoutTests {
    @Test func panelsSitBesideAWideStage() {
        #expect(StageLayout(windowWidth: 1280, panelsShown: true).panels == .beside)
        #expect(StageLayout(windowWidth: 920, panelsShown: true).panels == .beside)
    }

    @Test func panelsFloatOverANarrowStage() {
        #expect(StageLayout(windowWidth: 919, panelsShown: true).panels == .over)
    }

    /// A mouse's stage holds the mouse and its labels, so its page is narrow
    /// sooner: between the two widths the camera's settings are beside its
    /// picture and a mouse's are over its map.
    @Test func aMousesPageIsNarrowSooner() {
        let mouse = DevicePageKind.mouse.narrowWidth, camera = DevicePageKind.camera.narrowWidth
        #expect(mouse == 1060)
        #expect(camera == 920)
        #expect(StageLayout(windowWidth: 1000, panelsShown: true, narrowWidth: camera).panels == .beside)
        #expect(StageLayout(windowWidth: 1000, panelsShown: true, narrowWidth: mouse).panels == .over)
        #expect(StageLayout(windowWidth: 1059, panelsShown: true, narrowWidth: mouse).panels == .over)
        #expect(StageLayout(windowWidth: 1060, panelsShown: true, narrowWidth: mouse).panels == .beside)
    }

    /// The mouse on its page, laid out as the page does, in a window 700 pt
    /// tall: its map is then 542 pt tall.
    private func mouse(inWindow width: CGFloat, panelsShown: Bool) -> CGSize {
        let layout = StageLayout(windowWidth: width, panelsShown: panelsShown,
                                 narrowWidth: DevicePageKind.mouse.narrowWidth)
        return ButtonMapLayout(size: CGSize(width: layout.stageWidth(inWindow: width), height: 542),
                               aspect: 636.0 / 1024.0, markers: [:], labels: [:],
                               calloutWidth: ButtonMapLayout.calloutWidth).image.size
    }

    /// Why 1060: with the settings beside it, the least that gives the mouse
    /// its full size. Just below it the settings are over the map, which
    /// keeps its size too.
    @Test(arguments: [919, 920, 921, 1059, 1060, 1061] as [CGFloat])
    func theMouseIsFullSizeEitherSideOfItsNarrowWidth(width: CGFloat) {
        let full = mouse(inWindow: 2000, panelsShown: true)
        #expect(full.width > 260)
        #expect(mouse(inWindow: width, panelsShown: true) == full)
        #expect(mouse(inWindow: width, panelsShown: false) == full)
    }

    /// What tucking them any later would do.
    @Test func settingsBesideTheMouseAnySoonerWouldSqueezeIt() {
        func beside(_ width: CGFloat) -> CGFloat {
            let stage = StageLayout(windowWidth: width, panelsShown: true, narrowWidth: 0).stageWidth(inWindow: width)
            return ButtonMapLayout(size: CGSize(width: stage, height: 542), aspect: 636.0 / 1024.0, markers: [:],
                                   labels: [:], calloutWidth: ButtonMapLayout.calloutWidth).image.width
        }
        let full = mouse(inWindow: 2000, panelsShown: true).width
        #expect(beside(StageLayout.mouseNarrowWidth) == full)
        #expect(beside(StageLayout.mouseNarrowWidth - 20) < full)
        #expect(beside(StageLayout.narrowWidth) < full / 2)
    }

    @Test func hiddenPanelsAreHiddenAtAnyWidth() {
        #expect(StageLayout(windowWidth: 1280, panelsShown: false).panels == .hidden)
        #expect(StageLayout(windowWidth: 600, panelsShown: false).panels == .hidden)
    }

    @Test func aPictureFitsWithoutCropping() {
        #expect(StageLayout.fitted(aspect: 16.0 / 9, in: CGSize(width: 1600, height: 1000)) == CGSize(width: 1600, height: 900))
        #expect(StageLayout.fitted(aspect: 16.0 / 9, in: CGSize(width: 1600, height: 450)) == CGSize(width: 800, height: 450))
        #expect(StageLayout.fitted(aspect: 16.0 / 9, in: .zero) == .zero)
    }

    @Test(arguments: [0, -1, .nan, .infinity] as [CGFloat])
    func aPictureWithoutAShapeHasNoSize(aspect: CGFloat) {
        #expect(StageLayout.fitted(aspect: aspect, in: CGSize(width: 1600, height: 900)) == .zero)
        #expect(StageLayout.fitted(aspect: aspect, in: .zero) == .zero)
    }

    @Test(arguments: [CGSize(width: -10, height: 450), CGSize(width: 800, height: -10), CGSize(width: 800, height: 0)])
    func aPictureWithoutRoomHasNoSize(room: CGSize) {
        #expect(StageLayout.fitted(aspect: 16.0 / 9, in: room) == .zero)
    }

    @Test(arguments: [
        (x: 100, covered: 376, isClear: true),   // left of the panels
        (x: 323.5, covered: 376, isClear: true),
        (x: 324, covered: 376, isClear: false),  // on their edge
        (x: 600, covered: 376, isClear: false),  // over them
        (x: 600, covered: 0, isClear: true),     // panels hidden, or beside
        (x: 100, covered: 700, isClear: false),  // nothing left
        (x: 100, covered: 900, isClear: false),
    ] as [(x: CGFloat, covered: CGFloat, isClear: Bool)])
    func panelsOverThePictureTakeTheirPart(x: CGFloat, covered: CGFloat, isClear: Bool) {
        let clear = StageLayout.clearPart(of: CGSize(width: 700, height: 400), covered: covered)
        #expect(clear.contains(CGPoint(x: x, y: 200)) == isClear)
    }
}

/// Whether a page's settings show (`docs/plans/phase-13.md`): a mouse's page
/// tucks them away in a narrow window, and the toggle opens them for the
/// moment.
struct PanelsChoiceTests {
    @Test func aWideWindowFollowsTheSavedChoice() {
        #expect(PanelsChoice(isHidden: false).shows(isNarrow: false, tucksWhenNarrow: true))
        #expect(!PanelsChoice(isHidden: true).shows(isNarrow: false, tucksWhenNarrow: true))
    }

    @Test func aNarrowPageThatDoesNotTuckFollowsTheSavedChoiceToo() {
        #expect(PanelsChoice(isHidden: false).shows(isNarrow: true, tucksWhenNarrow: false))
        #expect(!PanelsChoice(isHidden: true).shows(isNarrow: true, tucksWhenNarrow: false))
    }

    @Test func aNarrowPageThatTucksStartsWithThemAway() {
        #expect(!PanelsChoice(isHidden: false).shows(isNarrow: true, tucksWhenNarrow: true))
        #expect(!PanelsChoice(isHidden: true).shows(isNarrow: true, tucksWhenNarrow: true))
    }

    @Test func theToggleOpensThemForTheMomentAndLeavesTheSavedChoice() {
        for saved in [false, true] {
            var choice = PanelsChoice(isHidden: saved)
            choice.toggle(isNarrow: true, tucksWhenNarrow: true)
            #expect(choice.shows(isNarrow: true, tucksWhenNarrow: true))
            #expect(choice.isHidden == saved)
            choice.toggle(isNarrow: true, tucksWhenNarrow: true)
            #expect(!choice.shows(isNarrow: true, tucksWhenNarrow: true))
            #expect(choice.isHidden == saved)
        }
    }

    @Test func theToggleChangesTheSavedChoiceEverywhereElse() {
        var choice = PanelsChoice(isHidden: false)
        choice.toggle(isNarrow: false, tucksWhenNarrow: true)
        #expect(choice == PanelsChoice(isHidden: true))
        choice.toggle(isNarrow: true, tucksWhenNarrow: false)
        #expect(choice == PanelsChoice(isHidden: false))
    }

    /// Opened for the moment over a narrow mouse page, then the camera's tab:
    /// its settings follow the saved choice, as they always have.
    @Test func openedForTheMomentMeansNothingOnAPageThatDoesNotTuck() {
        let choice = PanelsChoice(isHidden: true, isOpenWhileNarrow: true)
        #expect(!choice.shows(isNarrow: true, tucksWhenNarrow: false))
    }

    @MainActor @Test func aChangeOfWidthPutsThemAwayAgain() {
        let window = NarrowPanels()
        window.widthChanged(800)
        window.isOpen = true
        window.widthChanged(1200)
        #expect(!window.isOpen)
        window.widthChanged(800)
        #expect(!window.isOpen)
    }

    /// One window, two measures: the camera's page stays alive behind a
    /// mouse's, and both report the same width.
    @MainActor @Test func eachPageAsksByItsOwnMeasure() {
        let window = NarrowPanels()
        window.widthChanged(1200)
        #expect(!window.isNarrow(for: .mouse))
        #expect(!window.isNarrow(for: .camera))
        window.widthChanged(1000)
        #expect(window.isNarrow(for: .mouse))
        #expect(!window.isNarrow(for: .camera))
        #expect(!window.isNarrow(for: .cameraAway))
        window.widthChanged(900)
        #expect(window.isNarrow(for: .mouse))
        #expect(window.isNarrow(for: .camera))
    }

    /// Just below, at and above each width, going from one page to the other
    /// and back: what shows follows the page, and the saved choice is never
    /// written by a resize or a change of page.
    @MainActor @Test(arguments: [919, 920, 921, 1059, 1060, 1061] as [CGFloat], [false, true])
    func goingBetweenThePagesKeepsTheSavedChoice(width: CGFloat, isHidden: Bool) {
        let window = NarrowPanels()
        window.widthChanged(1400)
        window.widthChanged(width)
        var saved = isHidden
        func choice() -> PanelsChoice { PanelsChoice(isHidden: saved, isOpenWhileNarrow: window.isOpen) }
        func shows(_ page: DevicePageKind) -> Bool {
            choice().shows(isNarrow: window.isNarrow(for: page), tucksWhenNarrow: page.tucksPanelsWhenNarrow)
        }
        func toggle(_ page: DevicePageKind) {
            var choice = choice()
            choice.toggle(isNarrow: window.isNarrow(for: page), tucksWhenNarrow: page.tucksPanelsWhenNarrow)
            (saved, window.isOpen) = (choice.isHidden, choice.isOpenWhileNarrow)
        }
        #expect(window.isNarrow(for: .mouse) == (width < 1060))
        #expect(window.isNarrow(for: .camera) == (width < 920))
        #expect(shows(.camera) == !isHidden)
        window.pageChanged()
        #expect(shows(.mouse) == (width >= 1060 && !isHidden))
        if width < 1060 {
            toggle(.mouse)
            #expect(shows(.mouse))
            #expect(saved == isHidden)
        }
        window.pageChanged()
        #expect(shows(.camera) == !isHidden)
        window.pageChanged()
        #expect(shows(.mouse) == (width >= 1060 && !isHidden))
        window.widthChanged(1400)
        #expect(shows(.mouse) == !isHidden)
        #expect(saved == isHidden)
    }

    /// Settings opened over a mouse's map stay open while the window is
    /// dragged past the camera's width, which means nothing to a mouse's page.
    @MainActor @Test func onlyTheTuckingPagesWidthPutsThemAway() {
        let window = NarrowPanels()
        window.widthChanged(1000)
        window.isOpen = true
        window.widthChanged(900)
        #expect(window.isOpen)
        window.widthChanged(1000)
        #expect(window.isOpen)
        window.widthChanged(1060)
        #expect(!window.isOpen)
    }

    /// Another tab, a mouse that went away and came back, a window closed
    /// and opened again: each starts tucked away.
    @MainActor @Test func anotherPagePutsThemAwayAgain() {
        let window = NarrowPanels()
        window.widthChanged(800)
        window.isOpen = true
        window.pageChanged()
        #expect(!window.isOpen)
        #expect(window.isNarrow(for: .mouse))
    }

    /// Every page of the window reports its width, and a resize reports
    /// every point of it; news that crosses nothing doesn't close what was
    /// just opened.
    @MainActor @Test func theSameWidthAgainLeavesThemOpen() {
        let window = NarrowPanels()
        window.widthChanged(800)
        window.isOpen = true
        window.widthChanged(800)
        window.widthChanged(760)
        #expect(window.isOpen)
    }

    @Test func onlyAMousesPageTucks() {
        #expect(DevicePageKind.mouse.tucksPanelsWhenNarrow)
        #expect(!DevicePageKind.mouseAway.tucksPanelsWhenNarrow)
        #expect(!DevicePageKind.camera.tucksPanelsWhenNarrow)
        #expect(!DevicePageKind.cameraAway.tucksPanelsWhenNarrow)
    }
}
