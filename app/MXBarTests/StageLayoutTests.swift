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
        window.widthChanged(isNarrow: true)
        window.isOpen = true
        window.widthChanged(isNarrow: false)
        #expect(!window.isOpen)
        window.widthChanged(isNarrow: true)
        #expect(!window.isOpen)
    }

    /// Another tab, a mouse that went away and came back, a window closed
    /// and opened again: each starts tucked away.
    @MainActor @Test func anotherPagePutsThemAwayAgain() {
        let window = NarrowPanels()
        window.widthChanged(isNarrow: true)
        window.isOpen = true
        window.pageChanged()
        #expect(!window.isOpen)
        #expect(window.isNarrow)
    }

    /// Every page of the window reports its width; the same news twice
    /// doesn't close what was just opened.
    @MainActor @Test func theSameWidthAgainLeavesThemOpen() {
        let window = NarrowPanels()
        window.widthChanged(isNarrow: true)
        window.isOpen = true
        window.widthChanged(isNarrow: true)
        #expect(window.isOpen)
    }

    @Test func onlyAMousesPageTucks() {
        #expect(DevicePageKind.mouse.tucksPanelsWhenNarrow)
        #expect(!DevicePageKind.mouseAway.tucksPanelsWhenNarrow)
        #expect(!DevicePageKind.camera.tucksPanelsWhenNarrow)
        #expect(!DevicePageKind.cameraAway.tucksPanelsWhenNarrow)
    }
}
