import Foundation
import Testing

/// Learning from a value set by hand: when MXBar offers to keep it, and what
/// keeping it does to the curve.
struct KeepOfferTests {
    private let sun = SunTimes.fixed
    /// The curve's values where the tests are.
    private static let usual = KeyLightAutomation.Auto(kelvin: 5600, brightness: 80)

    private func light(_ events: KeyLightAutomation.Event...) -> KeyLightAutomation {
        var light = KeyLightAutomation()
        for event in [.setOn(true)] + events { light.handle(event, auto: Self.usual) }
        return light
    }

    private func offer(_ light: KeyLightAutomation, steadyFor: Duration = .seconds(10)) -> KeepOffer? {
        light.keepOffer(auto: Self.usual, steadyFor: steadyFor, after: .seconds(10))
    }

    // MARK: When it's offered

    @Test func aSteadyValueWellOffTheCurveIsOffered() {
        let light = light(.setBrightness(90))
        #expect(offer(light, steadyFor: .seconds(9.9)) == nil)
        #expect(offer(light) == KeepOffer(brightness: 90, kelvin: nil, differences: [.brighter]))
    }

    @Test func aSmallDifferenceIsNot() {
        #expect(offer(light(.setBrightness(84))) == nil)
        #expect(offer(light(.setBrightness(85)))?.differences == [.brighter])
        #expect(offer(light(.setBrightness(75)))?.differences == [.dimmer])
        #expect(offer(light(.setTemperature(5500))) == nil)
        #expect(offer(light(.setTemperature(5400)))?.differences == [.warmer])
        #expect(offer(light(.setTemperature(5800)))?.differences == [.cooler])
    }

    @Test func autoAndADarkLightOfferNothing() {
        #expect(offer(light()) == nil)
        #expect(offer(light(.setBrightness(90), .useAutoBrightness)) == nil)
        #expect(offer(light(.setBrightness(90), .setOn(false))) == nil)
        #expect(offer(light(.setOn(false), .setTemperature(4000))) == nil)
    }

    /// What's on the light is what's kept, so both rows go back to Auto.
    @Test func everythingSetByHandIsKeptTogether() {
        let offer = offer(light(.setBrightness(82), .setTemperature(4000)))
        #expect(offer == KeepOffer(brightness: 82, kelvin: 4000, differences: [.warmer]))
    }

    @Test func keepingPutsBothRowsBackInAuto() {
        var light = light(.setBrightness(90), .setTemperature(4000))
        let response = light.handle(.resumeAuto, auto: .init(kelvin: 4000, brightness: 90))
        #expect(light.brightnessMode == .auto)
        #expect(light.temperatureMode == .schedule)
        #expect(response == .init())
    }

    // MARK: What it says

    @Test func theLineSaysHowItDiffersAndThenWhatChanged() {
        let brighter = KeepOffer(brightness: 90, kelvin: nil, differences: [.brighter])
        #expect(brighter.question(at: "2 pm") == "Brighter than usual for 2 pm")
        #expect(brighter.answer(at: "2 pm") == "Your 2 pm is now 90%")
        let both = KeepOffer(brightness: 40, kelvin: 4000, differences: [.dimmer, .warmer])
        #expect(both.question(at: "2 pm") == "Dimmer and warmer than usual")
        #expect(both.answer(at: "2 pm") == "Your 2 pm is now 40% · 4000 K")
    }

    @Test func aKeptNightIsNamed() {
        func answer(_ brightness: Int?, _ kelvin: Int?) -> String {
            KeepOffer(brightness: brightness, kelvin: kelvin, differences: [.brighter])
                .answer(at: "11 pm", isWholeNight: true)
        }
        #expect(answer(15, nil) == "Your night is now 15%")
        #expect(answer(nil, 2900) == "Your night is now 2900 K")
        #expect(answer(15, 2900) == "Your night is now 15% · 2900 K")
    }

    // MARK: What it does to the curve

    @Test func farFromAnyPointItAddsOne() {
        let old = LightCurve.firstDefault
        let kept = old.keeping(brightness: 90, kelvin: nil, at: 780, sun: sun)
        #expect(kept.points.count == 5)
        #expect(kept.level(at: 780, sun: sun) == .init(brightness: 90, kelvin: 5600))
        #expect(kept.points.prefix(4) == old.points.prefix(4))
    }

    @Test(arguments: [975.0, 1020, 1065])
    func within45MinutesItMovesTheNearestPoint(minute: Double) {
        let kept = LightCurve.firstDefault.keeping(brightness: 60, kelvin: 5000, at: minute, sun: sun)
        #expect(kept.points.count == 4)
        #expect(kept.minute(of: 2, sun: sun) == minute)
        #expect(kept.level(at: minute, sun: sun) == .init(brightness: 60, kelvin: 5000))
    }

    @Test func just46MinutesAwayItAddsOne() {
        #expect(LightCurve.firstDefault.keeping(brightness: 60, kelvin: nil, at: 974, sun: sun).points.count == 5)
    }

    /// Only the row set by hand changes: the other keeps what the curve gave.
    @Test func theOtherValueStaysOnTheCurve() {
        let old = LightCurve.firstDefault
        let kept = old.keeping(brightness: 90, kelvin: nil, at: 1050, sun: sun)
        #expect(kept.level(at: 1050, sun: sun).steppedKelvin == old.level(at: 1050, sun: sun).steppedKelvin)
    }

    @Test func aFullCurveReplacesTheNearestPoint() {
        var full = LightCurve.firstDefault
        for minute in [100.0, 200, 300, 600, 700, 800, 1250, 1350] { full.add(at: minute, sun: sun) }
        let nearest = full.placed(sun).last { $0.minute < 900 }
        let kept = full.keeping(brightness: 30, kelvin: nil, at: 890, sun: sun)
        #expect(full.points.count == 12)
        #expect(kept.points.count == 12)
        #expect(kept.minute(of: nearest?.point.id ?? -1, sun: sun) == 890)
        #expect(kept.level(at: 890, sun: sun).percent == 30)
    }

    @Test func theNearestPointCanBeAcrossMidnight() throws {
        let curve = try #require(LightCurve([
            .init(id: 0, anchor: .sunrise, offsetMinutes: 300, brightness: 80, kelvin: 5600),
            .init(id: 1, anchor: .sunset, offsetMinutes: 290, brightness: 10, kelvin: 3200),
        ]))
        let kept = curve.keeping(brightness: 5, kelvin: nil, at: 20, sun: sun)
        #expect(kept.points.count == 2)
        #expect(kept.minute(of: 1, sun: sun) == 20)
        #expect(!curve.keepsWholeNight(at: 20, sun: sun))
    }

    // MARK: A level night

    /// Sunset and sunrise are its ends, at 19:00 and 7:00.
    @Test(arguments: [1140.0, 1150, 1380, 0, 180, 410, 420])
    func aLevelNightStaysLevel(minute: Double) {
        let old = LightCurve.firstDefault
        #expect(old.keepsWholeNight(at: minute, sun: sun))
        let kept = old.keeping(brightness: 15, kelvin: 2900, at: minute, sun: sun)
        #expect(kept.placed(sun).map(\.minute) == old.placed(sun).map(\.minute))
        for night in [1140.0, 1300, 0, 200, 420] {
            #expect(kept.level(at: night, sun: sun) == .init(brightness: 15, kelvin: 2900))
        }
        #expect(kept.point(1) == old.point(1))
        #expect(kept.point(2) == old.point(2))
    }

    @Test func aLevelNightKeepsTheValueNotSetByHand() {
        let kept = LightCurve.firstDefault.keeping(brightness: 15, kelvin: nil, at: 1380, sun: sun)
        #expect(kept.level(at: 100, sun: sun) == .init(brightness: 15, kelvin: 3200))
        let warmer = LightCurve.firstDefault.keeping(brightness: nil, kelvin: 2900, at: 1380, sun: sun)
        #expect(warmer.level(at: 100, sun: sun) == .init(brightness: 10, kelvin: 2900))
    }

    @Test(arguments: [true, false])
    func aNightThatIsNotLevelGetsAPoint(byBrightness: Bool) {
        var old = LightCurve.firstDefault
        if byBrightness { old.setBrightness(20, of: 3) } else { old.setKelvin(3400, of: 3) }
        #expect(!old.keepsWholeNight(at: 1380, sun: sun))
        let kept = old.keeping(brightness: 40, kelvin: nil, at: 1380, sun: sun)
        #expect(kept.points.count == 5)
        #expect(kept.points.prefix(4) == old.points.prefix(4))
    }

    /// Even just before sunset, when the night's first point is the nearest.
    @Test(arguments: [421.0, 780, 1139])
    func byDayTheNightIsLeftAlone(minute: Double) {
        #expect(!LightCurve.firstDefault.keepsWholeNight(at: minute, sun: sun))
    }

    /// A curve that's dark from an hour after sunset to an hour before sunrise.
    private var shortNight: LightCurve {
        LightCurve([
            .init(id: 0, anchor: .sunrise, offsetMinutes: -60, brightness: 10, kelvin: 3200),
            .init(id: 1, anchor: .sunrise, offsetMinutes: 120, brightness: 80, kelvin: 5600),
            .init(id: 2, anchor: .sunset, offsetMinutes: -120, brightness: 80, kelvin: 5600),
            .init(id: 3, anchor: .sunset, offsetMinutes: 60, brightness: 10, kelvin: 3200),
        ])!
    }

    /// With the sun down, near an end of the night: the end comes to the time,
    /// so the light doesn't change, and the other end follows its level.
    @Test(arguments: [(1160.0, 3), (400, 0)])
    func nearAnEndOfTheNightAfterDarkItStaysLevel(minute: Double, end: Int) {
        let old = shortNight
        #expect(old.keepsWholeNight(at: minute, sun: sun))
        let kept = old.keeping(brightness: 15, kelvin: 2900, at: minute, sun: sun)
        #expect(kept.points.count == 4)
        #expect(kept.minute(of: end, sun: sun) == minute)
        #expect(kept.minute(of: 3 - end, sun: sun) == old.minute(of: 3 - end, sun: sun))
        for night in [minute, 1300, 0, 300] {
            #expect(kept.level(at: night, sun: sun) == .init(brightness: 15, kelvin: 2900))
        }
    }

    @Test func afterDarkButFarFromTheNightItAddsAPoint() {
        var evening = shortNight
        evening.move(3, to: 1320, sun: sun)
        #expect(!evening.keepsWholeNight(at: 1200, sun: sun))
        let kept = evening.keeping(brightness: 50, kelvin: nil, at: 1200, sun: sun)
        #expect(kept.points.count == 5)
        #expect(kept.level(at: 0, sun: sun).percent == 10)
    }

    /// There's no separate day to leave alone.
    @Test func twoPointsAtOneLevelBothChange() throws {
        let level = try #require(LightCurve([
            .init(id: 0, anchor: .sunrise, offsetMinutes: 0, brightness: 40, kelvin: 4000),
            .init(id: 1, anchor: .sunset, offsetMinutes: 0, brightness: 40, kelvin: 4000),
        ]))
        let kept = level.keeping(brightness: 15, kelvin: nil, at: 1380, sun: sun)
        #expect(kept.points.map(\.brightness) == [15, 15])
        #expect(kept.level(at: 780, sun: sun) == .init(brightness: 15, kelvin: 4000))
        // By day it's the usual rule.
        #expect(level.keeping(brightness: 60, kelvin: nil, at: 780, sun: sun).points.count == 3)
    }
}
