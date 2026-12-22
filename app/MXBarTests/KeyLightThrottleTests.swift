import Testing

struct KeyLightThrottleTests {
    private var throttle = KeyLightThrottle(interval: .milliseconds(50))
    private let start = ContinuousClock.now

    private mutating func next(at milliseconds: Int) -> KeyLightThrottle.Step? {
        throttle.next(at: start + .milliseconds(milliseconds))
    }

    @Test mutating func theFirstMoveGoesStraightOut() {
        throttle.offer(.brightness(10))
        let first = next(at: 0)
        let rest = next(at: 0)
        #expect(first == .send(.brightness(10)))
        #expect(rest == nil)
    }

    @Test mutating func movesInsideTheIntervalKeepOnlyTheLatest() {
        throttle.offer(.brightness(10))
        _ = next(at: 0)
        throttle.offer(.brightness(20))
        throttle.offer(.brightness(30))
        let early = next(at: 20)
        let due = next(at: 50)
        let after = next(at: 200)
        #expect(early == .wait(.milliseconds(30)))
        #expect(due == .send(.brightness(30)))
        #expect(after == nil)
    }

    @Test mutating func eachKindHasItsOwnInterval() {
        throttle.offer(.brightness(10))
        _ = next(at: 0)
        throttle.offer(.brightness(20))
        throttle.offer(.temperature(4300))
        let temperature = next(at: 10)
        let brightness = next(at: 10)
        #expect(temperature == .send(.temperature(4300)))
        #expect(brightness == .wait(.milliseconds(40)))
    }

    /// A switch-off mustn't be followed by a slider value from before it, of
    /// either kind.
    @Test mutating func droppedMovesAreNeverSent() {
        throttle.offer(.brightness(10))
        throttle.offer(.temperature(4300))
        throttle.dropAll()
        let dropped = next(at: 100)
        throttle.offer(.brightness(20))
        let later = next(at: 100)
        #expect(dropped == nil)
        #expect(later == .send(.brightness(20)))
    }

    @Test mutating func aSteadyDragStaysWithinTheRateAndEndsOnItsLastValue() {
        var sent: [KeyLightCommand] = []
        // A move every 5 ms for a second, then time for the last one.
        for tick in 0..<240 {
            if tick <= 200 { throttle.offer(.brightness(tick / 2)) }
            if case .send(let command) = next(at: tick * 5) { sent.append(command) }
        }
        #expect(sent.count <= 22)
        #expect(sent.last == .brightness(100))
    }
}
