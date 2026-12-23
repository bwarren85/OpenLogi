import CoreGraphics
import Testing

@MainActor
struct ScrollZoomTests {
    @Test func stoppingSavesAZoomThatWasWaiting() {
        let scroll = ScrollZoom()
        var saved: [Int32] = []
        scroll.zoomed(to: 180) { saved.append($0) }
        scroll.zoomed(to: 220) { saved.append($0) }
        #expect(scroll.zoom == 220)
        #expect(saved.isEmpty)

        scroll.stop()
        #expect(saved == [220])
        #expect(scroll.zoom == nil)
    }

    @Test func aZoomIsSavedOnce() async throws {
        let scroll = ScrollZoom(rest: .milliseconds(20))
        var saved: [Int32] = []
        scroll.zoomed(to: 220) { saved.append($0) }
        scroll.stop()
        scroll.stop()
        try await Task.sleep(for: .milliseconds(100))
        #expect(saved == [220])
    }

    @Test func aZoomIsSavedOnceTheWheelRests() async throws {
        let scroll = ScrollZoom(rest: .milliseconds(20))
        await confirmation { saves in
            await withCheckedContinuation { done in
                scroll.zoomed(to: 220) { _ in
                    saves()
                    done.resume()
                }
            }
        }
        #expect(scroll.zoom == nil)
    }

    @Test func aCameraThatLeftGetsNoZoom() async throws {
        let scroll = ScrollZoom(rest: .milliseconds(20))
        var saved: [Int32] = []
        scroll.zoomed(to: 220) { saved.append($0) }
        scroll.clearPart = CGRect(x: 0, y: 0, width: 400, height: 300)
        scroll.pointer = CGPoint(x: 100, y: 100)
        scroll.stop(saving: false)
        #expect(scroll.zoom == nil)
        #expect(!scroll.isOverPicture)
        // Nor later, when the wheel would have rested or the camera is back.
        try await Task.sleep(for: .milliseconds(100))
        scroll.stop()
        #expect(saved.isEmpty)
    }

    @Test func stoppingForgetsThePointer() {
        let scroll = ScrollZoom()
        scroll.clearPart = CGRect(x: 0, y: 0, width: 400, height: 300)
        scroll.pointer = CGPoint(x: 100, y: 100)
        scroll.stop()
        #expect(!scroll.isOverPicture)
    }

    @Test func panelsShownUnderAStillPointerTakeTheWheel() {
        let scroll = ScrollZoom()
        let picture = CGSize(width: 700, height: 400)
        #expect(!scroll.isOverPicture)
        scroll.pointer = CGPoint(x: 500, y: 200)
        scroll.clearPart = StageLayout.clearPart(of: picture, covered: 0)
        #expect(scroll.isOverPicture)
        scroll.clearPart = StageLayout.clearPart(of: picture, covered: 376)
        #expect(!scroll.isOverPicture)
        scroll.clearPart = StageLayout.clearPart(of: picture, covered: 0)
        #expect(scroll.isOverPicture)
        scroll.pointer = nil
        #expect(!scroll.isOverPicture)
    }

    @Test func stoppingWithNothingWaitingSavesNothing() {
        let scroll = ScrollZoom()
        scroll.stop()
        #expect(scroll.zoom == nil)
    }
}
