import Foundation
import Testing

struct SunScheduleTests {
    private static let london = SunSchedule.Location(latitude: 51.5074, longitude: -0.1278)
    private static let sydney = SunSchedule.Location(latitude: -33.8688, longitude: 151.2093)
    private static let tromso = SunSchedule.Location(latitude: 69.6492, longitude: 18.9553)

    private func calendar(_ zone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0,
                      in calendar: Calendar) throws -> Date {
        try #require(calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute)))
    }

    private func times(_ location: SunSchedule.Location, near date: Date) throws -> (rise: Date, set: Date) {
        guard case .rises(let rise, let set) = location.sun(near: date) else {
            throw NotRising()
        }
        return (rise, set)
    }
    private struct NotRising: Error {}

    // MARK: Sunrise and sunset

    @Test func theDaysSunIsTheSameAtAnyHour() throws {
        let calendar = try calendar("Europe/London")
        let schedule = SunSchedule(location: Self.london)
        let noon = schedule.sunTimes(onDayOf: try date(2026, 12, 22, 12, in: calendar), calendar: calendar)
        #expect(noon != .fixed)
        for hour in [0, 23] {
            #expect(schedule.sunTimes(onDayOf: try date(2026, 12, 22, hour, in: calendar), calendar: calendar) == noon)
        }
    }

    @Test func withoutALocationTheTimesAreFixed() throws {
        let calendar = try calendar("Europe/London")
        let day = try date(2026, 12, 22, 23, in: calendar)
        #expect(SunSchedule().sun(onDayOf: day, calendar: calendar) == nil)
        #expect(SunSchedule().sunTimes(onDayOf: day, calendar: calendar) == SunTimes(sunrise: 420, sunset: 1140))
    }

    /// Published times, to the minute.
    @Test func sunriseAndSunsetMatchThePublishedTimes() throws {
        let uk = try calendar("Europe/London"), au = try calendar("Australia/Sydney")
        let june = try times(Self.london, near: date(2026, 6, 21, 12, in: uk))
        let december = try times(Self.london, near: date(2026, 12, 21, 12, in: uk))
        let summer = try times(Self.sydney, near: date(2026, 12, 21, 12, in: au))
        for (found, expected) in [
            (june.rise, try date(2026, 6, 21, 4, 43, in: uk)),
            (june.set, try date(2026, 6, 21, 21, 21, in: uk)),
            (december.rise, try date(2026, 12, 21, 8, 4, in: uk)),
            (december.set, try date(2026, 12, 21, 15, 53, in: uk)),
            (summer.rise, try date(2026, 12, 21, 5, 41, in: au)),
            (summer.set, try date(2026, 12, 21, 20, 5, in: au)),
        ] {
            #expect(abs(found.timeIntervalSince(expected)) < 4 * 60, "\(found), expected \(expected)")
        }
    }

    // MARK: Following it

    @Test func theFixedTimesDriveTheDefaultCurve() throws {
        let au = try calendar("Australia/Sydney")
        let schedule = SunSchedule(curve: .firstDefault)
        for (hour, percent, kelvin) in [(0, 10, 3200), (7, 10, 3200), (8, 45, 4400), (9, 80, 5600), (12, 80, 5600),
                                        (17, 80, 5600), (18, 45, 4400), (19, 10, 3200), (23, 10, 3200)] {
            let date = try date(2026, 5, 5, hour, in: au)
            #expect(schedule.level(at: date, calendar: au).percent == percent)
            #expect(schedule.level(at: date, calendar: au).steppedKelvin == kelvin)
        }
    }

    @Test(arguments: [(3, 1), (6, 21), (12, 21)])
    func theCurveMovesWithTheSeasons(month: Int, day: Int) throws {
        let uk = try calendar("Europe/London")
        let schedule = SunSchedule(curve: .firstDefault, location: Self.london)
        let sun = try times(Self.london, near: date(2026, month, day, 12, in: uk))
        #expect(schedule.level(at: sun.rise, calendar: uk).percent == 10)
        #expect(schedule.level(at: sun.rise + 2 * 3600 + 60, calendar: uk).percent == 80)
        #expect(schedule.level(at: sun.set - 2 * 3600 - 60, calendar: uk).percent == 80)
        #expect(schedule.level(at: sun.set + 60, calendar: uk).percent == 10)
        #expect((44...46).contains(schedule.level(at: sun.rise + 3600, calendar: uk).percent))
    }

    // MARK: Unusual days

    /// There's no sunrise or sunset for the points to keep to.
    @Test func polarDayAndNightUseTheFixedTimes() throws {
        let norway = try calendar("Europe/Oslo")
        let schedule = SunSchedule(curve: .firstDefault, location: Self.tromso)
        for (month, sun) in [(6, Sun.staysUp), (12, .staysDown)] {
            let noon = try date(2026, month, 21, 12, in: norway)
            #expect(schedule.sun(onDayOf: noon, calendar: norway) == sun)
            #expect(schedule.sunTimes(onDayOf: noon, calendar: norway) == .fixed)
            #expect(schedule.level(at: noon, calendar: norway) == SunSchedule(curve: .firstDefault).level(at: noon, calendar: norway))
        }
    }

    /// Without a location the times follow the clock; with one, the sun.
    @Test(arguments: [("Australia/Sydney", 2026, 10, 4), ("Europe/London", 2026, 3, 29),
                      ("Europe/London", 2026, 10, 25)])
    func aClockChangeMovesOnlyTheFixedTimes(zone: String, year: Int, month: Int, day: Int) throws {
        let calendar = try calendar(zone)
        let location = zone == "Europe/London" ? Self.london : Self.sydney
        let change = try date(year, month, day, 12, in: calendar)
        let before = try #require(calendar.date(byAdding: .day, value: -1, to: change))
        #expect(calendar.timeZone.secondsFromGMT(for: change) != calendar.timeZone.secondsFromGMT(for: before))

        #expect(SunSchedule(curve: .firstDefault).level(at: try date(year, month, day, 8, in: calendar), calendar: calendar).percent == 45)
        let schedule = SunSchedule(curve: .firstDefault, location: location)
        let moved = schedule.sunTimes(onDayOf: change, calendar: calendar).sunrise
            - schedule.sunTimes(onDayOf: before, calendar: calendar).sunrise
        #expect((56...64).contains(abs(moved)))
        let sun = try times(location, near: change)
        #expect(schedule.level(at: sun.rise, calendar: calendar).percent == 10)
    }

    /// The location needn't be in the Mac's time zone.
    @Test func theTimeZoneMakesNoRealDifferenceWithALocation() throws {
        let uk = try calendar("Europe/London"), au = try calendar("Australia/Sydney")
        let schedule = SunSchedule(location: Self.london)
        let start = try date(2026, 3, 1, 0, in: uk)
        for minutes in stride(from: 0.0, to: 24 * 60, by: 10) {
            let date = start + minutes * 60
            // Each takes the sun of its own calendar day, a few minutes apart.
            #expect(abs(schedule.level(at: date, calendar: uk).percent - schedule.level(at: date, calendar: au).percent) <= 4)
        }
    }

    @Test(arguments: [-90.0, -66.5, -33.9, 0, 51.5, 69.6, 90])
    func aWholeYearStaysInRangeAndInSteps(latitude: Double) throws {
        let utc = try calendar("UTC")
        let start = try date(2026, 1, 1, 0, in: utc)
        for longitude in [-180.0, 0, 151, 180] {
            let schedule = SunSchedule(location: .init(latitude: latitude, longitude: longitude))
            // Every 6 h 37 min, so each day is sampled at different times.
            let levels = stride(from: 0.0, to: 365 * 24 * 60, by: 397).map {
                schedule.level(at: start + $0 * 60, calendar: utc)
            }
            #expect(levels.allSatisfy { (3200...5600).contains($0.steppedKelvin) && $0.steppedKelvin % 100 == 0 })
            #expect(levels.allSatisfy { (10...95).contains($0.percent) })
        }
    }

    // MARK: What older versions saved

    /// As saved before brightness had a schedule.
    @Test func anOlderSavedScheduleGetsTheDefaultBrightness() throws {
        let saved = #"{"day":6000,"evening":3000,"location":{"latitude":51.5,"longitude":-0.1}}"#
        #expect(SunSchedule(migrating: Data(saved.utf8))
            == SunSchedule(curve: LightCurve(day: 6000, evening: 3000, dayBrightness: 80, nightBrightness: 10), location: Self.near))
        #expect(SunSchedule(migrating: Data(#"{"day":5600,"evening":3200}"#.utf8)) == SunSchedule(curve: .firstDefault))
        #expect(SunSchedule(migrating: Data("{}".utf8)) == nil)
    }

    @Test func aLocationKeepsItsNameAndAnOlderOneHasNone() throws {
        let named = SunSchedule.Location(latitude: 51.5, longitude: -0.1, name: "London")
        #expect(try JSONDecoder().decode(SunSchedule.Location.self, from: JSONEncoder().encode(named)) == named)
        let old = Data(#"{"latitude":51.5,"longitude":-0.1}"#.utf8)
        #expect(try JSONDecoder().decode(SunSchedule.Location.self, from: old).name == nil)
    }

    @Test func coordinatesOffTheMapAreRefused() {
        #expect(SunSchedule.Location(checking: 51.5, -0.1) == Self.near)
        #expect(SunSchedule.Location(checking: 91, 0) == nil)
        #expect(SunSchedule.Location(checking: 0, -181) == nil)
        #expect(SunSchedule.Location(checking: .nan, 0) == nil)
    }
    private static let near = SunSchedule.Location(latitude: 51.5, longitude: -0.1)
}
