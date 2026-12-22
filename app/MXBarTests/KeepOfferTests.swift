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

    // MARK: What it does to the curve

    @Test func farFromAnyPointItAddsOne() {
        let old = LightCurve()
        let kept = old.keeping(brightness: 90, kelvin: nil, at: 780, sun: sun)
        #expect(kept.points.count == 5)
        #expect(kept.level(at: 780, sun: sun) == .init(brightness: 90, kelvin: 5600))
        #expect(kept.points.prefix(4) == old.points.prefix(4))
    }

    @Test(arguments: [975.0, 1020, 1065])
    func within45MinutesItMovesTheNearestPoint(minute: Double) {
        let kept = LightCurve().keeping(brightness: 60, kelvin: 5000, at: minute, sun: sun)
        #expect(kept.points.count == 4)
        #expect(kept.minute(of: 2, sun: sun) == minute)
        #expect(kept.level(at: minute, sun: sun) == .init(brightness: 60, kelvin: 5000))
    }

    @Test func just46MinutesAwayItAddsOne() {
        #expect(LightCurve().keeping(brightness: 60, kelvin: nil, at: 974, sun: sun).points.count == 5)
    }

    /// Only the row set by hand changes: the other keeps what the curve gave.
    @Test func theOtherValueStaysOnTheCurve() {
        let old = LightCurve()
        let kept = old.keeping(brightness: 90, kelvin: nil, at: 1050, sun: sun)
        #expect(kept.level(at: 1050, sun: sun).steppedKelvin == old.level(at: 1050, sun: sun).steppedKelvin)
    }

    @Test func aFullCurveReplacesTheNearestPoint() {
        var full = LightCurve()
        for minute in [100.0, 200, 700, 800] { full.add(at: minute, sun: sun) }
        let nearest = full.placed(sun).last { $0.minute < 900 }
        let kept = full.keeping(brightness: 30, kelvin: nil, at: 890, sun: sun)
        #expect(kept.points.count == 8)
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
    }
}
