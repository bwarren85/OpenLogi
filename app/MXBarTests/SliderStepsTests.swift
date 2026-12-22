import Testing

struct SliderStepsTests {
    private let kelvin = SliderSteps(range: 2900...7000, step: 100)

    @Test func aDragLandsOnTheNearestStep() {
        #expect(kelvin.snap(4349) == 4300)
        #expect(kelvin.snap(4351) == 4400)
        #expect(kelvin.snap(9000) == 7000)
        #expect(kelvin.snap(0) == 2900)
    }

    @Test func aSmallKeyPressStillMovesAStep() {
        #expect(kelvin.snap(4341, from: 4300) == 4400)
        #expect(kelvin.snap(4259, from: 4300) == 4200)
    }

    @Test func aLargerOneMovesAsFarAsItSays() {
        #expect(kelvin.snap(4710, from: 4300) == 4700)
    }

    @Test func theEndsHold() {
        #expect(kelvin.snap(7000, from: 7000) == 7000)
        #expect(kelvin.snap(7040, from: 7000) == 7000)
        #expect(kelvin.snap(2880, from: 2900) == 2900)
    }

    @Test func aTypedValueIsTakenAsItsWritten() {
        let dpi = SliderSteps(range: 200...8000, step: 50)
        #expect(dpi.typed("1100", unit: "DPI") == 1100)
        #expect(dpi.typed(" 1,150 dpi ", unit: "DPI") == 1150)
    }

    @Test func aTypedValueIsMovedToOneTheMouseHas() {
        let dpi = SliderSteps(range: 200...8000, step: 50)
        #expect(dpi.typed("1120", unit: "DPI") == 1100)
        #expect(dpi.typed("5", unit: "DPI") == 200)
        #expect(dpi.typed("99999999999999999999999", unit: "DPI") == 8000)
    }

    @Test(arguments: ["", "DPI", "fast", "-400", "11.5", "1e3"]) func anythingElseIsRefused(text: String) {
        #expect(SliderSteps(range: 200...8000, step: 50).typed(text, unit: "DPI") == nil)
    }
}
