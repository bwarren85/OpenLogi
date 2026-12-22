import Foundation
import Testing

struct RoomSensorTests {
    // MARK: Lux to brightness

    @Test(arguments: [(0.0, 10), (1, 10), (16, 10), (89.44, 50), (500, 90), (20000, 90)])
    func theCurveIsEvenByTheLogarithmAndHoldsOutsideItsPoints(lux: Double, percent: Int) {
        #expect(LuxCurve().brightness(at: lux) == percent)
    }

    @Test func theCurveUsesItsOwnPoints() {
        let curve = LuxCurve(dim: .init(lux: 10, brightness: 20), bright: .init(lux: 1000, brightness: 60))
        #expect(curve.brightness(at: 5) == 20)
        #expect(curve.brightness(at: 100) == 40)
        #expect(curve.brightness(at: 1000) == 60)
    }

    @Test func theCurveNeverSwitchesTheLightOff() {
        let curve = LuxCurve(dim: .init(lux: 10, brightness: 0), bright: .init(lux: 100, brightness: 140))
        #expect(curve.brightness(at: 1) == 1)
        #expect(curve.brightness(at: 1000) == 100)
    }

    @Test func pointsTheWrongWayRoundOrTogetherStillWork() {
        let swapped = LuxCurve(dim: .init(lux: 1000, brightness: 60), bright: .init(lux: 10, brightness: 20))
        #expect(swapped.brightness(at: 5) == 20)
        #expect(swapped.brightness(at: 100) == 40)
        #expect(swapped.brightness(at: 5000) == 60)
        let together = LuxCurve(dim: .init(lux: 50, brightness: 10), bright: .init(lux: 50, brightness: 90))
        #expect(together.brightness(at: 49) == 10)
        #expect(together.brightness(at: 51) == 90)
    }

    // MARK: The shortcut's output

    private static let english = Locale(identifier: "en_AU")
    private static let german = Locale(identifier: "de_DE")

    @Test(arguments: [
        ("15.999 lx", 15.999), ("15.999 lx\n", 15.999), ("16", 16), ("0 lx", 0), ("Room: 42.5lux, 3 min ago", 42.5),
        ("12,5 lx", 12.5), ("1,234 lx", 1234), ("1,234.5 lx", 1234.5), ("1,234,567 lx", 1_234_567),
        ("1.234,5 lx", 1234.5), ("1234.567 lx", 1234.567),
    ])
    func theFirstNumberIsTheReading(output: String, lux: Double) {
        #expect(RoomSensor.lux(in: output, locale: Self.english) == lux)
    }

    @Test(arguments: [("15,999 lx", 15.999), ("1.234 lx", 1234), ("1.234,5 lx", 1234.5), ("15.99 lx", 15.99)])
    func aLoneSeparatorGoesByTheRegion(output: String, lux: Double) {
        #expect(RoomSensor.lux(in: output, locale: Self.german) == lux)
    }

    @Test(arguments: ["", "\n", "lx", "No reading", ".,"])
    func outputWithoutANumberIsNoReading(output: String) {
        #expect(RoomSensor.lux(in: output) == nil)
    }

    // MARK: The switch and the name

    @Test func theShortcutRunsOnlyWhenSwitchedOnAndNamed() {
        #expect(RoomSensor().shortcutToRun == nil)
        #expect(RoomSensor(isOn: true).shortcutToRun == nil)
        #expect(RoomSensor(isOn: false, shortcut: "Room Lux").shortcutToRun == nil)
        #expect(RoomSensor(isOn: true, shortcut: "Room Lux").shortcutToRun == "Room Lux")
    }
}
