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
        let noon = schedule.sun(onDayOf: try date(2026, 12, 22, 12, in: calendar), calendar: calendar)
        for hour in [0, 23] {
            #expect(schedule.sun(onDayOf: try date(2026, 12, 22, hour, in: calendar), calendar: calendar) == noon)
        }
        #expect(SunSchedule().sun(onDayOf: try date(2026, 12, 22, 23, in: calendar), calendar: calendar)
            == .rises(try date(2026, 12, 22, 7, in: calendar), sets: try date(2026, 12, 22, 19, in: calendar)))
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

    // MARK: The curve

    @Test func middayIsTheDayValueAndMidnightTheEvenings() throws {
        let uk = try calendar("Europe/London")
        for location in [nil, Self.london] {
            let schedule = SunSchedule(location: location)
            #expect(schedule.kelvin(at: try date(2026, 3, 1, 12, in: uk), calendar: uk) == 5600)
            #expect(schedule.kelvin(at: try date(2026, 3, 1, 0, in: uk), calendar: uk) == 3200)
        }
    }

    @Test func itBlendsForAnHourAfterSunriseAndBeforeSunset() throws {
        let uk = try calendar("Europe/London")
        let schedule = SunSchedule(location: Self.london)
        let sun = try times(Self.london, near: date(2026, 3, 1, 12, in: uk))
        func kelvin(_ date: Date, _ minutes: Double) -> Int {
            schedule.kelvin(at: date + minutes * 60, calendar: uk)
        }
        #expect(kelvin(sun.rise, -30) == 3200)
        #expect(kelvin(sun.rise, 0) == 3200)
        #expect(kelvin(sun.rise, 30) == 4400)
        #expect(kelvin(sun.rise, 60) == 5600)
        #expect(kelvin(sun.set, -60) == 5600)
        #expect(kelvin(sun.set, -30) == 4400)
        #expect(kelvin(sun.set, 0) == 3200)
        #expect(kelvin(sun.set, 30) == 3200)
    }

    @Test func withoutALocationTheSunRisesAtSevenAndSetsAtSeven() throws {
        let au = try calendar("Australia/Sydney")
        let schedule = SunSchedule()
        for (hour, minute, kelvin) in [(6, 59, 3200), (7, 0, 3200), (7, 30, 4400), (8, 0, 5600),
                                       (18, 0, 5600), (18, 30, 4400), (19, 0, 3200)] {
            #expect(schedule.kelvin(at: try date(2026, 5, 5, hour, minute, in: au), calendar: au) == kelvin)
        }
    }

    @Test func valuesRoundToTheNearestHundred() throws {
        let uk = try calendar("Europe/London")
        let schedule = SunSchedule()
        // 40 K a minute: 3240 K, then 3280 K.
        #expect(schedule.kelvin(at: try date(2026, 5, 5, 7, 1, in: uk), calendar: uk) == 3200)
        #expect(schedule.kelvin(at: try date(2026, 5, 5, 7, 2, in: uk), calendar: uk) == 3300)
    }

    @Test func valuesTheLightDoesNotHaveAreClamped() throws {
        let uk = try calendar("Europe/London")
        let schedule = SunSchedule(day: 9000, evening: 1000)
        #expect(schedule.kelvin(at: try date(2026, 5, 5, 12, in: uk), calendar: uk) == 7000)
        #expect(schedule.kelvin(at: try date(2026, 5, 5, 0, in: uk), calendar: uk) == 2900)
    }

    // MARK: Brightness

    @Test func brightnessBlendsForTwoHoursAfterSunriseAndBeforeSunset() throws {
        let uk = try calendar("Europe/London")
        let schedule = SunSchedule()
        for (hour, minute, percent) in [(0, 0, 10), (7, 0, 10), (8, 0, 45), (9, 0, 80), (12, 0, 80),
                                        (17, 0, 80), (18, 0, 45), (18, 30, 28), (19, 0, 10), (23, 0, 10)] {
            #expect(schedule.brightness(at: try date(2026, 5, 5, hour, minute, in: uk), calendar: uk) == percent)
        }
    }

    @Test func brightnessUsesTheLocationsSun() throws {
        let uk = try calendar("Europe/London")
        let schedule = SunSchedule(dayBrightness: 60, nightBrightness: 20, location: Self.london)
        let sun = try times(Self.london, near: date(2026, 3, 1, 12, in: uk))
        #expect(schedule.brightness(at: sun.rise, calendar: uk) == 20)
        #expect(schedule.brightness(at: sun.rise + 3600, calendar: uk) == 40)
        #expect(schedule.brightness(at: sun.set - 2 * 3600, calendar: uk) == 60)
        #expect(schedule.brightness(at: sun.set, calendar: uk) == 20)
    }

    /// 0 would be off.
    @Test func brightnessStaysWithinOneToAHundred() throws {
        let uk = try calendar("Europe/London")
        let schedule = SunSchedule(dayBrightness: 140, nightBrightness: 0)
        #expect(schedule.brightness(at: try date(2026, 5, 5, 12, in: uk), calendar: uk) == 100)
        #expect(schedule.brightness(at: try date(2026, 5, 5, 0, in: uk), calendar: uk) == 1)
    }

    // MARK: Saving

    /// As saved before brightness had a schedule.
    @Test func anOlderSavedScheduleGetsTheDefaultBrightness() throws {
        let saved = #"{"day":6000,"evening":3000,"location":{"latitude":51.5,"longitude":-0.1}}"#
        let schedule = try JSONDecoder().decode(SunSchedule.self, from: Data(saved.utf8))
        #expect(schedule == SunSchedule(day: 6000, evening: 3000, dayBrightness: 80, nightBrightness: 10,
                                        location: Self.near))
        let bare = try JSONDecoder().decode(SunSchedule.self, from: Data(#"{"day":5600,"evening":3200}"#.utf8))
        #expect(bare == SunSchedule())
    }

    @Test func aSavedScheduleComesBackWhole() throws {
        let schedule = SunSchedule(day: 6000, evening: 3000, dayBrightness: 70, nightBrightness: 5,
                                   location: Self.near)
        #expect(try JSONDecoder().decode(SunSchedule.self, from: JSONEncoder().encode(schedule)) == schedule)
    }

    // MARK: Unusual days

    @Test func polarDayHoldsTheDayValueAndPolarNightTheEvenings() throws {
        let norway = try calendar("Europe/Oslo")
        let schedule = SunSchedule(location: Self.tromso)
        for hour in 0..<24 {
            #expect(schedule.kelvin(at: try date(2026, 6, 21, hour, in: norway), calendar: norway) == 5600)
            #expect(schedule.kelvin(at: try date(2026, 12, 21, hour, in: norway), calendar: norway) == 3200)
            #expect(schedule.brightness(at: try date(2026, 6, 21, hour, in: norway), calendar: norway) == 80)
            #expect(schedule.brightness(at: try date(2026, 12, 21, hour, in: norway), calendar: norway) == 10)
        }
    }

    @Test func aDayTooShortForBothBlendsHasNoJumps() throws {
        let norway = try calendar("Europe/Oslo")
        let schedule = SunSchedule(location: Self.tromso)
        // Tromsø's sun comes back in mid-January, for well under two hours.
        let noon = try #require(try (10...25).lazy.map { try date(2026, 1, $0, 12, in: norway) }.first {
            if case .rises = Self.tromso.sun(near: $0) { true } else { false }
        })
        let sun = try times(Self.tromso, near: noon)
        #expect(sun.set.timeIntervalSince(sun.rise) < 2 * 3600)
        let values = (-300...300).map { schedule.kelvin(at: noon + Double($0) * 60, calendar: norway) }
        #expect(zip(values, values.dropFirst()).allSatisfy { abs($0 - $1) <= 100 })
        #expect(values.max()! > 3200)
        #expect(values.max()! < 5600)
        #expect(values.first == 3200)
        #expect(values.last == 3200)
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

        let fixed = SunSchedule()
        #expect(fixed.kelvin(at: try date(year, month, day, 7, 0, in: calendar), calendar: calendar) == 3200)
        #expect(fixed.kelvin(at: try date(year, month, day, 7, 30, in: calendar), calendar: calendar) == 4400)
        #expect(fixed.kelvin(at: try date(year, month, day, 18, 30, in: calendar), calendar: calendar) == 4400)

        let drift = try times(location, near: change).rise
            .timeIntervalSince(times(location, near: before).rise) - 24 * 3600
        #expect(abs(drift) < 4 * 60)
    }

    /// Typed-in coordinates needn't match the Mac's time zone.
    @Test func theTimeZoneMakesNoDifferenceWithALocation() throws {
        let uk = try calendar("Europe/London"), au = try calendar("Australia/Sydney")
        let schedule = SunSchedule(location: Self.london)
        let start = try date(2026, 3, 1, 0, in: uk)
        for minutes in stride(from: 0.0, to: 24 * 60, by: 10) {
            let date = start + minutes * 60
            #expect(schedule.kelvin(at: date, calendar: uk) == schedule.kelvin(at: date, calendar: au))
        }
    }

    @Test(arguments: [-90.0, -66.5, -33.9, 0, 51.5, 69.6, 90])
    func aWholeYearStaysInRangeAndInSteps(latitude: Double) throws {
        let utc = try calendar("UTC")
        let start = try date(2026, 1, 1, 0, in: utc)
        for longitude in [-180.0, 0, 151, 180] {
            let schedule = SunSchedule(location: .init(latitude: latitude, longitude: longitude))
            // Every 37 minutes, so each day is sampled at different times.
            let values = stride(from: 0.0, to: 365 * 24 * 60, by: 37).map {
                schedule.kelvin(at: start + $0 * 60, calendar: utc)
            }
            #expect(values.allSatisfy { (3200...5600).contains($0) && $0 % 100 == 0 })
            #expect(Set(values).isSuperset(of: [3200, 5600]))
        }
    }

    @Test func coordinatesOffTheMapAreRefused() {
        #expect(SunSchedule.Location(checking: 51.5, -0.1) == Self.near)
        #expect(SunSchedule.Location(checking: 91, 0) == nil)
        #expect(SunSchedule.Location(checking: 0, -181) == nil)
        #expect(SunSchedule.Location(checking: .nan, 0) == nil)
    }
    private static let near = SunSchedule.Location(latitude: 51.5, longitude: -0.1)
}
