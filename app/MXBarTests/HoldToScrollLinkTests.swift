import Testing

/// The hold-to-scroll switch and the button map show the same setting: which
/// saved change makes the other read again.
struct HoldToScrollLinkTests {
    @Test func turningHoldToScrollOnOrOffReadsTheButtonsAgain() {
        #expect(HoldToScrollLink.rereadsButtons(isWrite: true, changesButtons: true, succeeded: true))
    }

    @Test func noOtherSettingReadsTheButtons() {
        #expect(!HoldToScrollLink.rereadsButtons(isWrite: true, changesButtons: false, succeeded: true))
    }

    @Test func aChangeThatFailedReadsNothingElse() {
        #expect(!HoldToScrollLink.rereadsButtons(isWrite: true, changesButtons: true, succeeded: false))
        #expect(!HoldToScrollLink.rereadsSettings(isWrite: true, succeeded: false, hasHoldToScroll: true))
    }

    @Test func aChangedButtonReadsTheSettingsOfAMouseThatHoldsToScroll() {
        #expect(HoldToScrollLink.rereadsSettings(isWrite: true, succeeded: true, hasHoldToScroll: true))
    }

    /// The MX Master 4: its thumb wheel scrolls sideways, so there's no such
    /// switch to go stale.
    @Test func aMouseWithoutTheSettingIsNotReadAgain() {
        #expect(!HoldToScrollLink.rereadsSettings(isWrite: true, succeeded: true, hasHoldToScroll: false))
    }

    /// What keeps the two from setting each other off: each answers a saved
    /// change with a read, and a read is answered with nothing.
    @Test(arguments: [true, false], [true, false])
    func aReadNeverAsksForAnother(flag: Bool, succeeded: Bool) {
        #expect(!HoldToScrollLink.rereadsButtons(isWrite: false, changesButtons: flag, succeeded: succeeded))
        #expect(!HoldToScrollLink.rereadsSettings(isWrite: false, succeeded: succeeded, hasHoldToScroll: flag))
    }
}
