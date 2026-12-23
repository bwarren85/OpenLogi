import Foundation
import Testing

struct StageLayoutTests {
    @Test func panelsSitBesideAWideStage() {
        #expect(StageLayout(windowWidth: 1280, panelsShown: true).panels == .beside)
        #expect(StageLayout(windowWidth: 860, panelsShown: true).panels == .beside)
    }

    @Test func panelsFloatOverANarrowStage() {
        #expect(StageLayout(windowWidth: 859, panelsShown: true).panels == .over)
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
}
