import Testing

struct LocationEntryTests {
    private func reading(_ latitude: String, _ longitude: String) -> LocationEntry.Reading {
        LocationEntry(latitude: latitude, longitude: longitude).reading
    }

    @Test func aPointACommaAndEitherMinusWork() {
        let london = LocationEntry.Reading.location(.init(latitude: 51.5074, longitude: -0.1278))
        #expect(reading("51.5074", "-0.1278") == london)
        #expect(reading(" 51,5074 ", "\u{2212}0,1278") == london)
    }

    @Test func emptyFieldsAreNoLocationAndOneIsNotEnough() {
        #expect(reading("", "  ") == .empty)
        #expect(reading("51.5", "") == .incomplete)
        #expect(reading("", "0") == .incomplete)
    }

    @Test(arguments: [("91", "0"), ("0", "-180.5"), ("-", "0"), ("51.5.1", "0"), ("nan", "0"),
                      ("0x10", "0"), ("1e1", "0"), ("51.5 N", "0")])
    func whatIsNotOnTheMapIsUnusable(latitude: String, longitude: String) {
        #expect(reading(latitude, longitude) == .unusable)
    }

    @Test func aSavedLocationComesBackExactly() throws {
        let saved = try #require(SunSchedule.Location(checking: -33.8688, 151.2093))
        #expect(LocationEntry(saved).reading == .location(saved))
        #expect(LocationEntry(nil).reading == .empty)
    }
}
