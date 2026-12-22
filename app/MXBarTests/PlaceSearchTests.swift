import Foundation
import Testing

@MainActor
private final class FakePlaces: PlaceSearching {
    var onSuggestions: ((String, Result<[PlaceSuggestion], any Error>) -> Void)?
    var asked: [String] = []
    var location: SunSchedule.Location?
    var fails = false
    /// What happens while a picked city is being looked up.
    var onLocate: () -> Void = {}
    struct Offline: Error {}

    func suggest(for text: String) { asked.append(text) }
    func location(of suggestion: PlaceSuggestion) async throws -> SunSchedule.Location? {
        onLocate()
        if fails { throw Offline() }
        return location
    }
}

@MainActor
struct PlaceSearchTests {
    private let source = FakePlaces()
    private let search: PlaceSearch
    private static let sydney = PlaceSuggestion(title: "Sydney", subtitle: "New South Wales, Australia")

    init() { search = PlaceSearch(source: source) }

    @Test func typingLooksForCitiesAndClearingStops() {
        #expect(search.state == .idle)
        search.text = " Sydn "
        #expect(source.asked == ["Sydn"])
        #expect(search.state == .searching(showing: []))
        source.onSuggestions?("Sydn", .success([Self.sydney]))
        #expect(search.state == .found([Self.sydney]))
        search.text = ""
        #expect(search.state == .idle)
        #expect(source.asked == ["Sydn"])
    }

    @Test func aSpaceIsNotANewSearch() {
        search.text = "New"
        search.text = "New "
        #expect(source.asked == ["New"])
    }

    /// So a quick Return doesn't pick a city for what was typed before.
    @Test func onlyResultsForTheTextAsItIsCanBePicked() {
        #expect(search.city(at: 0) == nil)
        search.text = "Syd"
        #expect(search.city(at: 0) == nil)
        source.onSuggestions?("Syd", .success([Self.sydney]))
        #expect(search.city(at: 0) == Self.sydney)
        #expect(search.city(at: 1) == nil)
        search.text = "Lon"
        #expect(search.cities == [Self.sydney])
        #expect(search.city(at: 0) == nil)
        let london = PlaceSuggestion(title: "London", subtitle: "England")
        source.onSuggestions?("Lon", .success([london]))
        #expect(search.city(at: 0) == london)
    }

    @Test func goingBackToAnEarlierTextWaitsForItsResults() {
        search.text = "Syd"
        source.onSuggestions?("Syd", .success([Self.sydney]))
        search.text = "Sydx"
        search.text = "Syd"
        #expect(source.asked == ["Syd", "Sydx", "Syd"])
        #expect(search.city(at: 0) == nil)
        source.onSuggestions?("Syd", .success([Self.sydney]))
        #expect(search.city(at: 0) == Self.sydney)
    }

    @Test func oldResultsStayUpWhileTheNextOnesComeAndLateOnesAreIgnored() {
        search.text = "Syd"
        source.onSuggestions?("Syd", .success([Self.sydney]))
        search.text = "Sydx"
        #expect(search.state == .searching(showing: [Self.sydney]))
        search.text = "Sydxy"
        #expect(search.state == .searching(showing: [Self.sydney]))
        search.text = "Sydx"
        source.onSuggestions?("Syd", .success([]))
        #expect(search.state == .searching(showing: [Self.sydney]))
        source.onSuggestions?("Sydx", .success([]))
        #expect(search.state == .noMatches)
        search.text = ""
        source.onSuggestions?("Sydx", .success([Self.sydney]))
        #expect(search.state == .idle)
    }

    @Test func beingOfflineIsSaid() {
        search.text = "Syd"
        source.onSuggestions?("Syd", .failure(FakePlaces.Offline()))
        #expect(search.state == .failed)
    }

    @Test func aPickedCityComesWithItsName() async {
        let place = SunSchedule.Location(latitude: -33.87, longitude: 151.21, name: "Sydney")
        source.location = place
        #expect(await search.locate(Self.sydney) == place)
        source.fails = true
        #expect(await search.locate(Self.sydney) == nil)
        #expect(search.state == .failed)
    }

    @Test(arguments: [false, true])
    func typingOnDropsACityStillBeingLookedUp(fails: Bool) async {
        source.location = SunSchedule.Location(latitude: -33.87, longitude: 151.21, name: "Sydney")
        source.fails = fails
        search.text = "Syd"
        source.onLocate = { [search] in search.text = "Lon" }
        #expect(await search.locate(Self.sydney) == nil)
        #expect(search.state == .searching(showing: []))
    }
}
