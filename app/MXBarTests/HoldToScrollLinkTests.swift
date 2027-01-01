import Testing

/// The hold-to-scroll switch and the button map show the same setting: which
/// change makes the other read again.
struct HoldToScrollLinkTests {
    @Test func turningHoldToScrollOnOrOffReadsTheButtonsAgain() {
        #expect(HoldToScrollLink.rereadsButtons(isWrite: true, changesButtons: true))
    }

    @Test func noOtherSettingReadsTheButtons() {
        #expect(!HoldToScrollLink.rereadsButtons(isWrite: true, changesButtons: false))
    }

    @Test func aChangedButtonReadsTheSettingsOfAMouseThatHoldsToScroll() {
        #expect(HoldToScrollLink.rereadsSettings(isWrite: true, hasHoldToScroll: true))
    }

    /// The MX Master 4: its thumb wheel scrolls sideways, so there's no such
    /// switch to go stale.
    @Test func aMouseWithoutTheSettingIsNotReadAgain() {
        #expect(!HoldToScrollLink.rereadsSettings(isWrite: true, hasHoldToScroll: false))
    }

    /// What keeps the two from setting each other off: each answers a change
    /// with a read, and a read is answered with nothing.
    @Test(arguments: [true, false])
    func aReadNeverAsksForAnother(flag: Bool) {
        #expect(!HoldToScrollLink.rereadsButtons(isWrite: false, changesButtons: flag))
        #expect(!HoldToScrollLink.rereadsSettings(isWrite: false, hasHoldToScroll: flag))
    }
}
