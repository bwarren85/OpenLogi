import Testing

struct WheelModeTests {
    private func setting(ratchet: Bool, smart: Bool) -> SmartShiftSetting {
        SmartShiftSetting(ratchet: ratchet, smart: smart, threshold: 16, thresholdMin: 1, thresholdMax: 50,
                          thresholdDefault: 10, torque: 60)
    }

    @Test func theTwoFlagsMakeThreeModes() {
        #expect(WheelMode(setting(ratchet: true, smart: false)) == .ratchet)
        #expect(WheelMode(setting(ratchet: true, smart: true)) == .smartShift)
        #expect(WheelMode(setting(ratchet: false, smart: true)) == .freeSpin)
        #expect(WheelMode(setting(ratchet: false, smart: false)) == .freeSpin)
    }

    @Test(arguments: WheelMode.choices) func choosingAModeSetsItAndNothingElse(mode: WheelMode) {
        for ratchet in [false, true] {
            for smart in [false, true] {
                let next = mode.applied(to: setting(ratchet: ratchet, smart: smart))
                #expect(WheelMode(next) == mode)
                #expect(next.threshold == 16)
                #expect(next.torque == 60)
            }
        }
    }

    @Test func spinningFreelyLeavesSmartShiftAsItWas() {
        #expect(WheelMode.freeSpin.applied(to: setting(ratchet: true, smart: true)).smart)
        #expect(!WheelMode.freeSpin.applied(to: setting(ratchet: true, smart: false)).smart)
    }
}
