import MapKit
import Observation

/// A city the search found, not yet looked up on the map.
struct PlaceSuggestion: Hashable, Identifiable, Sendable {
    /// Such as "Sydney".
    let title: String
    /// Such as "New South Wales, Australia". Can be empty.
    let subtitle: String

    var id: Self { self }
}

/// Where the city search gets its answers, so tests don't need the network.
@MainActor
protocol PlaceSearching: AnyObject {
    /// Cities for a text, which may have changed since.
    var onSuggestions: ((_ text: String, _ suggestions: Result<[PlaceSuggestion], any Error>) -> Void)? { get set }
    /// Starts looking for cities as the text is typed.
    func suggest(for text: String)
    /// Where a suggested city is; `nil` when the map doesn't say.
    func location(of suggestion: PlaceSuggestion) async throws -> SunSchedule.Location?
}

/// The Lighting card's city search. It sets where sunrise and sunset are taken
/// from, without the Location permission.
@MainActor
@Observable
final class PlaceSearch {
    enum State: Equatable {
        /// Nothing typed yet.
        case idle
        /// `showing` is what was found for an earlier text. It keeps its place
        /// until the answer comes, but can't be picked.
        case searching(showing: [PlaceSuggestion])
        /// For the text as it is now.
        case found([PlaceSuggestion])
        case noMatches
        /// Apple Maps couldn't be reached.
        case failed
    }

    private(set) var state = State.idle
    var text = "" {
        didSet { if query != oldValue.trimmingCharacters(in: .whitespaces) { search() } }
    }

    /// What to list, whether or not it can be picked.
    var cities: [PlaceSuggestion] {
        switch state {
        case .searching(let cities), .found(let cities): cities
        case .idle, .noMatches, .failed: []
        }
    }

    @ObservationIgnored private let source: any PlaceSearching
    private var query: String { text.trimmingCharacters(in: .whitespaces) }

    init(source: any PlaceSearching = MapPlaces()) {
        self.source = source
        source.onSuggestions = { [weak self] text, suggestions in self?.show(suggestions, for: text) }
    }

    /// The city to pick at `index`: only ever one found for the text as it is.
    func city(at index: Int) -> PlaceSuggestion? {
        guard case .found(let cities) = state, cities.indices.contains(index) else { return nil }
        return cities[index]
    }

    /// The picked city, ready to save. `nil` when it couldn't be looked up,
    /// which `state` then says, or when the text changed meanwhile.
    func locate(_ suggestion: PlaceSuggestion) async -> SunSchedule.Location? {
        let picked = query
        let location = try? await source.location(of: suggestion)
        guard query == picked else { return nil }
        if location == nil { state = .failed }
        return location
    }

    private func search() {
        guard !query.isEmpty else {
            state = .idle
            return
        }
        state = .searching(showing: cities)
        source.suggest(for: query)
    }

    private func show(_ suggestions: Result<[PlaceSuggestion], any Error>, for text: String) {
        guard text == query, !query.isEmpty else { return }
        state = switch suggestions {
        case .success(let found): found.isEmpty ? .noMatches : .found(found)
        case .failure: .failed
        }
    }
}

/// Cities from Apple Maps. What's typed goes to Apple.
@MainActor
final class MapPlaces: NSObject, PlaceSearching {
    var onSuggestions: ((String, Result<[PlaceSuggestion], any Error>) -> Void)?

    private let completer = MKLocalSearchCompleter()
    private var completions: [PlaceSuggestion: MKLocalSearchCompletion] = [:]
    private static let limit = 5

    override init() {
        super.init()
        completer.resultTypes = .address
        completer.addressFilter = MKAddressFilter(including: .locality)
        completer.delegate = self
    }

    /// The completer waits for a pause in the typing by itself.
    func suggest(for text: String) {
        // Given the text it already has, it wouldn't answer again.
        if completer.queryFragment == text { completer.queryFragment = "" }
        completer.queryFragment = text
    }

    func location(of suggestion: PlaceSuggestion) async throws -> SunSchedule.Location? {
        guard let completion = completions[suggestion] else { return nil }
        let response = try await MKLocalSearch(request: MKLocalSearch.Request(completion: completion)).start()
        guard let place = response.mapItems.first?.location.coordinate else { return nil }
        return SunSchedule.Location(checking: place.latitude, place.longitude, name: suggestion.title)
    }
}

extension MapPlaces: @MainActor MKLocalSearchCompleterDelegate {
    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let found = completer.results.prefix(Self.limit).map {
            (PlaceSuggestion(title: $0.title, subtitle: $0.subtitle), $0)
        }
        completions = Dictionary(found) { first, _ in first }
        var seen: Set<PlaceSuggestion> = []
        onSuggestions?(completer.queryFragment, .success(found.map(\.0).filter { seen.insert($0).inserted }))
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error) {
        let isNoMatch = (error as? MKError)?.code == .placemarkNotFound
        onSuggestions?(completer.queryFragment, isNoMatch ? .success([]) : .failure(error))
    }
}
