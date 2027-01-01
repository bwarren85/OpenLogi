import Testing

/// What a mouse's closed groups of settings say (`docs/plans/phase-13.md`).
struct MouseSettingsSummaryTests {
    private func panel(smartshift: SmartShiftSetting? = nil, force: ForceSetting? = nil, speed: Float = 50,
                       highResolution: Bool? = nil, rates: [UInt16]? = nil,
                       wheelHold: WheelHoldSetting? = nil) -> PointerPanel {
        PointerPanel(online: true, dpi: nil, pointerSpeed: nil,
                     reportRate: rates.map { ReportRateSetting(current: $0.first ?? 125, supported: $0) },
                     smartshift: smartshift, force: force,
                     scroll: ScrollSetting(inverted: false, highResolution: highResolution, smooth: false, speed: speed),
                     thumbWheelSpeed: nil, wheelHold: wheelHold)
    }

    private func wheel(ratchet: Bool, smart: Bool) -> SmartShiftSetting {
        SmartShiftSetting(ratchet: ratchet, smart: smart, threshold: 16, thresholdMin: 1, thresholdMax: 50,
                          thresholdDefault: 10, torque: 60)
    }

    private let firmness = ForceSetting(current: 3, min: 1, max: 5, default: 3)

    @Test func scrollingSaysTheWheelsSpeedAsItsSliderDoes() {
        #expect(panel(speed: 50).scrollingSummary { $0 / 50 } == "1.0×")
        #expect(panel(speed: 75).scrollingSummary { $0 / 50 } == "1.5×")
    }

    @Test func theWheelsGroupIsNamedForWhatTheMouseHas() {
        #expect(panel(smartshift: wheel(ratchet: true, smart: true), force: firmness).wheelTitle == "Wheel & Panel")
        #expect(panel(smartshift: wheel(ratchet: true, smart: true)).wheelTitle == "Wheel")
        #expect(panel(force: firmness).wheelTitle == "Panel")
    }

    @Test func aMouseWithNeitherHasNoSuchGroup() {
        #expect(panel().wheelTitle == nil)
    }

    @Test func theWheelsGroupSaysHowTheWheelTurns() {
        #expect(panel(smartshift: wheel(ratchet: true, smart: true)).wheelSummary == "Smart")
        #expect(panel(smartshift: wheel(ratchet: true, smart: false)).wheelSummary == "Clicks")
        #expect(panel(smartshift: wheel(ratchet: false, smart: false)).wheelSummary == "Spins")
    }

    /// The panel's firmness alone isn't summed up in a word.
    @Test func nothingIsSaidOfAWheelThatDoesNotSay() {
        #expect(panel(force: firmness).wheelSummary == nil)
    }

    @Test func advancedIsOnlyThereWithSomethingToSet() {
        #expect(!panel().hasAdvanced)
        #expect(panel(highResolution: true).hasAdvanced)
        #expect(panel(rates: [125, 1000]).hasAdvanced)
    }

    /// One report rate is no choice.
    @Test func aSingleReportRateIsNotASetting() {
        #expect(panel(rates: [125]).reportRateChoice == nil)
        #expect(!panel(rates: [125]).hasAdvanced)
        #expect(panel(rates: [125, 1000]).reportRateChoice?.supported == [125, 1000])
    }

    @Test func scrollingHasNoNoteWithNothingToExplain() {
        #expect(panel().scrollingNote(forBothMice: false) == nil)
    }

    @Test func scrollingSaysTheSpeedIsSharedOnlyWhileBothMiceShow() {
        #expect(panel().scrollingNote(forBothMice: true) == "Scroll speed applies to both mice.")
    }

    @Test func scrollingExplainsHoldingAButtonToScrollSideways() throws {
        let note = try #require(panel(wheelHold: WheelHoldSetting(back: true, forward: false))
            .scrollingNote(forBothMice: false))
        #expect(note.hasPrefix("Hold the button and turn the wheel"))
    }
}
