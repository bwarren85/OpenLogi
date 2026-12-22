import Testing

struct PanelRetryTests {
    private var retry = PanelRetry()

    /// Report the mouse, and whether that asks for a read.
    private mutating func report(identity: Bool = true, panel: Bool = true, reading: Bool = false) -> Bool {
        retry.shouldRead(hasIdentity: identity, hasPanel: panel, isReading: reading)
    }

    @Test mutating func aMouseThatWakesIsReadAgainEvenWithAPanelOrARead() {
        let asleep = report(identity: false)
        let woke = report(reading: true)
        let again = report()
        #expect(!asleep)
        #expect(woke)
        #expect(!again)
    }

    @Test mutating func aMissingPanelIsRetriedOnceNoReadIsRunning() {
        _ = report(panel: false)
        let during = report(panel: false, reading: true)
        let after = report(panel: false)
        #expect(!during)
        #expect(after)
    }

    @Test mutating func aMouseWithoutAnIdentityIsNotRead() {
        let read = report(identity: false, panel: false)
        #expect(!read)
    }

    @Test mutating func wakingAgainReadsAgain() {
        _ = report()
        _ = report(identity: false)
        let woke = report()
        #expect(woke)
    }
}
