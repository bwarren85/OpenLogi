import Foundation
import Testing

struct LightCurveTests {
    typealias Point = LightCurve.Point

    /// 07:00 and 19:00.
    private let sun = SunTimes.fixed
    private static let old = LightCurve(day: 5600, evening: 3200, dayBrightness: 80, nightBrightness: 10)

    private func curve(_ points: [(Point.Anchor, Int, Int, Int)]) throws -> LightCurve {
        try #require(LightCurve(points.enumerated().map { index, point in
            Point(id: index, anchor: point.0, offsetMinutes: point.1, brightness: point.2, kelvin: point.3)
        }))
    }

    private func brightness(_ curve: LightCurve, _ minute: Double, _ sun: SunTimes = .fixed) -> Double {
        curve.level(at: minute, sun: sun).brightness
    }

    // MARK: From the four old settings

    @Test func theFourOldValuesBecomeFourPoints() {
        #expect(Self.old.points.map(\.anchor) == [.sunrise, .sunrise, .sunset, .sunset])
        #expect(Self.old.points.map(\.offsetMinutes) == [0, 120, -120, 0])
        #expect(Self.old.points.map(\.brightness) == [10, 80, 80, 10])
        #expect(Self.old.points.map(\.kelvin) == [3200, 5600, 5600, 3200])
        #expect(LightCurve.firstDefault == Self.old)
    }

    // MARK: The default

    @Test func theDefaultIsTenPointsTheEveningTheMorningBackwards() {
        let points = LightCurve().points
        #expect(points.map(\.anchor) == Array(repeating: .sunrise, count: 5) + Array(repeating: .sunset, count: 5))
        #expect(points.map(\.offsetMinutes) == [-30, 30, 90, 180, 300, -300, -180, -90, -30, 30])
        #expect(points.map(\.brightness) == [10, 35, 60, 82, 95, 95, 82, 60, 35, 10])
        #expect(points.map(\.kelvin) == [3200, 3600, 4300, 5000, 5600, 5600, 5000, 4300, 3600, 3200])
        #expect(Set(points.map(\.id)).count == 10)
        #expect(LightCurve() != .firstDefault)
    }

    @Test func oldValuesTheLightDoesNotHaveAreClamped() {
        let curve = LightCurve(day: 9000, evening: 1000, dayBrightness: 140, nightBrightness: 0)
        #expect(curve.points.map(\.brightness) == [1, 100, 100, 1])
        #expect(curve.points.map(\.kelvin) == [2900, 7000, 7000, 2900])
    }

    // MARK: The shape

    @Test func itIsFlatOvernightAndThroughTheMiddleOfTheDay() {
        for minute in Array(0...420) + Array(1140...1439) {
            #expect(Self.old.level(at: Double(minute), sun: sun) == .init(brightness: 10, kelvin: 3200))
        }
        for minute in 540...1020 {
            #expect(Self.old.level(at: Double(minute), sun: sun) == .init(brightness: 80, kelvin: 5600))
        }
    }

    @Test func halfwayUpIsHalfway() {
        #expect(abs(brightness(Self.old, 480) - 45) < 0.001)
        #expect(abs(Self.old.level(at: 480, sun: sun).kelvin - 4400) < 0.001)
    }

    @Test func itPassesThroughEveryPointAndNeverOvershoots() throws {
        let curve = try curve([(.sunrise, -10, 10, 3200), (.sunrise, 155, 70, 5000), (.sunrise, 410, 80, 5600),
                               (.sunset, -155, 62, 5200), (.sunset, 25, 22, 3400), (.sunset, 130, 10, 3200)])
        let placed = curve.placed(sun)
        for (point, minute) in placed.map({ ($0.point, $0.minute) }) {
            #expect(abs(brightness(curve, minute) - Double(point.brightness)) < 0.001)
        }
        for (from, to) in zip(placed, placed.dropFirst()) {
            let low = Double(min(from.point.brightness, to.point.brightness))
            let high = Double(max(from.point.brightness, to.point.brightness))
            for minute in stride(from: from.minute, through: to.minute, by: 1) {
                #expect((low - 0.001...high + 0.001).contains(brightness(curve, minute)))
            }
        }
    }

    /// No corner at a point: the slope is the same either side.
    @Test func itIsSmoothAtItsPoints() throws {
        let curve = try curve([(.sunrise, 0, 10, 3200), (.sunrise, 120, 50, 4000), (.sunrise, 300, 90, 5600),
                               (.sunset, 0, 10, 3200)])
        let before = brightness(curve, 540) - brightness(curve, 539.9)
        let after = brightness(curve, 540.1) - brightness(curve, 540)
        #expect(before > 0.01)
        #expect(abs(before - after) < 0.001)
    }

    @Test func itWrapsAtMidnightWithoutAJump() throws {
        let curve = try curve([(.sunrise, 0, 20, 3000), (.sunset, 0, 90, 6000)])
        #expect(abs(brightness(curve, 0) - brightness(curve, 1440)) < 0.001)
        #expect(abs(brightness(curve, 1439.9) - brightness(curve, 0)) < 0.1)
        // Midnight is halfway from 19:00 to 07:00 (1 am) less an hour.
        #expect((55...90).contains(brightness(curve, 0)))
        #expect(abs(brightness(curve, 60) - 55) < 0.001)
    }

    // MARK: Following the sun

    @Test func pointsMoveWithTheSun() {
        let june = SunTimes(sunrise: 420, sunset: 1014), december = SunTimes(sunrise: 341, sunset: 1205)
        #expect(Self.old.placed(june).map(\.minute) == [420, 540, 894, 1014])
        #expect(Self.old.placed(december).map(\.minute) == [341, 461, 1085, 1205])
        #expect(brightness(Self.old, 341, december) == 10)
        #expect(brightness(Self.old, 461, december) == 80)
    }

    /// A location far from the Mac's time zone: the sun is up over midnight.
    @Test func aSunUpOverMidnightWorks() {
        let sun = SunTimes(sunrise: 1200, sunset: 300)
        #expect(Self.old.placed(sun).map(\.minute) == [180, 300, 1200, 1320])
        #expect(brightness(Self.old, 0, sun) == 80)
        #expect(brightness(Self.old, 720, sun) == 10)
    }

    @Test func aDayTooShortForItsPointsKeepsTheirOrder() {
        let sun = SunTimes(sunrise: 690, sunset: 780)
        let placed = Self.old.placed(sun)
        #expect(placed.map(\.point.id) == [0, 1, 2, 3])
        #expect(zip(placed, placed.dropFirst()).allSatisfy { $0.minute < $1.minute })
        #expect(brightness(Self.old, 735, sun) == 80)
        #expect(brightness(Self.old, 600, sun) == 10)
        #expect(brightness(Self.old, 900, sun) == 10)
    }

    @Test func aNightTooShortForItsPointsKeepsTheirOrder() throws {
        let curve = try curve([(.sunrise, -180, 10, 3200), (.sunrise, 60, 80, 5600), (.sunset, -60, 80, 5600),
                               (.sunset, 180, 10, 3200)])
        let placed = curve.placed(SunTimes(sunrise: 60, sunset: 1320))
        #expect(Set(placed.map(\.minute)).count == 4)
        #expect(placed.map(\.point.id) == [0, 1, 2, 3] || placed.map(\.point.id) == [1, 2, 3, 0])
    }

    // MARK: Editing

    @Test func aMovedPointAnchorsToTheNearerEndOfTheDay() {
        var curve = Self.old
        curve.move(1, to: 600, sun: sun)
        #expect(curve.point(1)?.anchor == .sunrise)
        #expect(curve.point(1)?.offsetMinutes == 180)
        curve.move(1, to: 800, sun: sun)
        #expect(curve.point(1)?.anchor == .sunset)
        #expect(curve.point(1)?.offsetMinutes == -340)
        #expect(curve.minute(of: 1, sun: sun) == 800)
    }

    @Test func aMovedPointStopsShortOfItsNeighbours() {
        var curve = Self.old
        curve.move(1, to: 100, sun: sun)
        #expect(curve.minute(of: 1, sun: sun) == 420 + LightCurve.minimumGap)
        curve.move(1, to: 1400, sun: sun)
        #expect(curve.minute(of: 1, sun: sun) == 1020 - LightCurve.minimumGap)
    }

    @Test func theEndPointsStayWithinTheDay() {
        var curve = Self.old
        curve.move(0, to: -50, sun: sun)
        #expect(curve.minute(of: 0, sun: sun) == 0)
        curve.move(3, to: 2000, sun: sun)
        #expect(curve.minute(of: 3, sun: sun) == 1440 - LightCurve.minimumGap)
    }

    /// Nothing else on the chart shifts under the pointer.
    @Test func movingAPointOnASqueezedDayLeavesTheOthersWhereTheyWere() throws {
        let short = SunTimes(sunrise: 600, sunset: 780)
        var curve = Self.old
        let before = curve.placed(short)
        curve.move(2, to: 720, sun: short)
        #expect(try abs(#require(curve.minute(of: 2, sun: short)) - 720) <= 1)
        for id in [0, 1, 3] {
            let was = try #require(before.first { $0.point.id == id }).minute
            #expect(try abs(#require(curve.minute(of: id, sun: short)) - was) <= 1)
        }
    }

    @Test func aPointPlacedByHandKeepsARoundDistanceFromTheSun() {
        let sun = SunTimes(sunrise: 341, sunset: 1205)
        #expect(LightCurve.snapped(463, sun: sun) == 461)
        #expect(LightCurve.snapped(1052, sun: sun) == 1050)
        #expect(LightCurve.snapped(1204, sun: sun) == 1205)
    }

    @Test func theNearestPointCountsAcrossMidnight() {
        #expect(Self.old.nearest(to: 5, sun: sun)?.id == 3)
        #expect(Self.old.nearest(to: 600, sun: sun)?.id == 1)
    }

    @Test func valuesAreKeptWithinWhatTheLightHas() {
        var curve = Self.old
        curve.setBrightness(0, of: 1)
        curve.setKelvin(5149, of: 1)
        #expect(curve.point(1)?.brightness == 1)
        #expect(curve.point(1)?.kelvin == 5100)
    }

    @Test func anAddedPointSitsOnTheCurve() throws {
        var curve = Self.old
        let added = curve.add(at: 480, sun: sun)
        let id = try #require(added)
        #expect(curve.points.count == 5)
        #expect(curve.point(id)?.brightness == 45)
        #expect(curve.point(id)?.kelvin == 4400)
        #expect(curve.minute(of: id, sun: sun) == 480)
        #expect(Set(curve.points.map(\.id)).count == 5)
    }

    @Test func aPointOnTopOfAnotherIsRefused() {
        var curve = Self.old
        let added = curve.add(at: 425, sun: sun)
        #expect(added == nil)
        #expect(curve == Self.old)
    }

    @Test func theWidestGapIsWhereThereIsRoom() {
        // 19:00 to 07:00, so 01:00.
        #expect(Self.old.middleOfWidestGap(sun) == 60)
    }

    @Test func itHoldsTwoToTwelvePoints() {
        var curve = Self.old
        for minute in [100.0, 200, 300, 600, 700, 800, 1250, 1350] { curve.add(at: minute, sun: sun) }
        #expect(curve.points.count == 12)
        let thirteenth = curve.add(at: 900, sun: sun)
        #expect(thirteenth == nil)
        for id in curve.points.map(\.id) { curve.remove(id) }
        #expect(curve.points.count == 2)
    }

    // MARK: Saving

    @Test func aSavedCurveComesBackWhole() throws {
        var curve = Self.old
        curve.add(at: 700, sun: sun)
        #expect(try JSONDecoder().decode(LightCurve.self, from: JSONEncoder().encode(curve)) == curve)
    }

    @Test func aSavedCurveThatCannotBeDrawnIsRefused() {
        #expect(LightCurve([]) == nil)
        let one = #"{"points":[{"id":0,"anchor":"sunrise","offsetMinutes":0,"brightness":10,"kelvin":3200}]}"#
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(LightCurve.self, from: Data(one.utf8)) }
    }

    // MARK: Words

    @Test func aPointIsNamedByItsDistanceFromTheSun() {
        func name(_ anchor: Point.Anchor, _ offset: Int) -> String {
            Point(id: 0, anchor: anchor, offsetMinutes: offset, brightness: 62, kelvin: 5200).place
        }
        #expect(name(.sunset, -155) == "2 h 35 min before sunset")
        #expect(name(.sunrise, 120) == "2 h after sunrise")
        #expect(name(.sunrise, 45) == "45 min after sunrise")
        #expect(name(.sunset, 0) == "At sunset")
    }

    @Test func aPointSpeaksItsPlaceAndValues() {
        let point = Point(id: 0, anchor: .sunset, offsetMinutes: -155, brightness: 62, kelvin: 5200)
        #expect(point.spoken == "2 h 35 min before sunset, 62 percent, 5200 Kelvin")
    }
}
