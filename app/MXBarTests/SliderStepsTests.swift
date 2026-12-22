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
}
