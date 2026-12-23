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
        scroll.hovering = true
        scroll.stop(saving: false)
        #expect(scroll.zoom == nil)
        #expect(!scroll.hovering)
        // Nor later, when the wheel would have rested or the camera is back.
        try await Task.sleep(for: .milliseconds(100))
        scroll.stop()
        #expect(saved.isEmpty)
    }

    @Test func stoppingForgetsThePointer() {
        let scroll = ScrollZoom()
        scroll.hovering = true
        scroll.stop()
        #expect(!scroll.hovering)
    }

    @Test func stoppingWithNothingWaitingSavesNothing() {
        let scroll = ScrollZoom()
        scroll.stop()
        #expect(scroll.zoom == nil)
    }
}
