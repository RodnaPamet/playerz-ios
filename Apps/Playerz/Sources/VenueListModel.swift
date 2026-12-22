import Foundation
import Observation
import PlayerzAPI

/// What the club list is narrowed by. Only what the server can really apply:
/// `GET /venues` takes a city, a sport and indoor/outdoor.
struct VenueFilters: Equatable {
    var city: String?
    var sport: String?
    /// True indoor, false outdoor, nil either.
    var indoor: Bool?

    /// How many are on. «Близо до мен» takes the same filters as the list
    /// since projectZ#667.
    var count: Int {
        (sport == nil ? 0 : 1) + (city == nil ? 0 : 1) + (indoor == nil ? 0 : 1)
    }
}

@MainActor
@Observable
final class VenueListModel {
    enum Phase { case loading, loaded, failed, locating, locationDenied }
    /// «Всички», «Близо до мен», or «Любими» (projectZ#672).
    enum Mode { case all, near, favourites }

    /// A row either way, so the list does not need two branches.
    struct Row: Identifiable {
        let id: String
        let name: String
        /// In the app's language (projectZ#667).
        let city: String
        let country: String
        let fromPriceCents: Int?
        /// ISO 4217 of the price; nil with no price.
        let currency: String?
        /// Only present in `near` mode.
        let distanceKm: Double?
        let sports: [String]
        let avgRating: Double
        let reviewCount: Int
        /// Nil for a club with no photo.
        let cover: Components.Schemas.VenuePhoto?
        let clubLogoUrl: String?
        /// Its pin on the clubs map (projectZ#697).
        let lat: Double
        let lng: Double
        /// The next free starts for the chosen sport (projectZ#667); nil when
        /// the read did not carry them (the map, «Любими»): unknown, not none.
        var freeStarts: [Date]? = nil
        /// The venue's zone, the one the free starts are shown in.
        var timezone = "Europe/Sofia"
    }

    /// «Близо до мен»'s reach, 1–100 km (owner 2026-11-13), remembered.
    private(set) var radiusKm: Int = {
        let saved = UserDefaults.standard.integer(forKey: "venues.radiusKm")
        return (1...100).contains(saved) ? saved : 25
    }()

    /// The clubs on the map: every bookable one (`GET /venues/map`) under the
    /// filters in «Всички»; the list's own rows near me or among favourites.
    private(set) var mapRows: [Row] = []
    private(set) var mapLoading = false

    private(set) var phase: Phase = .loading
    private(set) var rows: [Row] = []
    /// DEBUG only: `PLAYERZ_HOME=near` opens on «Близо до мен», for a screenshot.
    private(set) var mode: Mode = DebugLaunch.home == "near" ? .near : .all
    private(set) var filters = VenueFilters(sport: DebugLaunch.sport)
    /// The cities and sports to offer in the filter: the server's venue
    /// facets (projectZ#667), so every option finds at least one club.
    private(set) var cities: [CityChoice] = []
    /// The clubs with the heart on, for every card's heart.
    private(set) var favouriteIds: Set<String> = []
    private(set) var sports: [String] = []

    /// The chosen city's name, for its chip.
    var cityName: String? {
        filters.city.map { value in cities.first { $0.value == value }?.name ?? value }
    }
    private var nextCursor: String?

    private let location = LocationProvider()

    var activeFilterCount: Int { filters.count }

    func setMode(_ mode: Mode, session: SessionModel) async {
        guard mode != self.mode || rows.isEmpty else { return }
        self.mode = mode
        await load(session)
    }

    func apply(_ filters: VenueFilters, session: SessionModel) async {
        guard filters != self.filters else { return }
        self.filters = filters
        await load(session)
    }

    /// «Всички»: every club, nothing narrowed.
    func showEverything(_ session: SessionModel) async {
        guard mode != .all || filters != VenueFilters() || rows.isEmpty else { return }
        mode = .all
        filters = VenueFilters()
        await load(session)
    }

    /// DEBUG only (`PLAYERZ_CLUBS`): no clubs, as the server would leave it.
    private func showForced(_ state: String) {
        rows = []
        nextCursor = nil
        if state == "nomatch", filters.count == 0 { filters = VenueFilters(indoor: true) }
        if state == "favourites" { mode = .favourites }
        phase = state == "failed" ? .failed : .loaded
    }

    /// `quiet` keeps the cards on show while it reads: a pull to refresh.
    func load(_ session: SessionModel, quiet: Bool = false) async {
        let quiet = quiet && phase == .loaded
        if let forced = DebugLaunch.clubs {
            showForced(forced)
            return
        }
        guard let client = await session.client() else {
            phase = .failed
            return
        }

        do {
            switch mode {
            case .all:
                if !quiet { phase = .loading }
                // Discovery is public — BearerMiddleware exempts it, so this
                // works signed out and does not widen what a browse correlates
                // with.
                let page = try await client.listVenues(query: query(cursor: nil)).ok.body.json.data
                rows = page.items.map { Self.row($0) }
                nextCursor = page.nextCursor
                await loadChoices(client)
                await loadFavouriteIds(client)

            case .favourites:
                if !quiet { phase = .loading }
                let favourites = try await client.listMyFavouriteVenues().ok.body.json.data
                favouriteIds = Set(favourites.ids)
                rows = favourites.items.map { Self.row($0) }
                nextCursor = nil

            case .near:
                if !quiet { phase = .locating }
                let here = try await location.current()

                if !quiet { phase = .loading }
                let result = try await client.findVenuesNear(
                    .init(
                        query: .init(
                            lat: here.latitude,
                            lng: here.longitude,
                            // The slider's 1–100 km; the server clamps at 100.
                            radiusKm: Double(radiusKm),
                            sport: filters.sport,
                            city: filters.city,
                            indoor: filters.indoor
                        )
                    )
                ).ok.body.json.data
                nextCursor = nil
                // A full card plus the distance since projectZ#667.
                rows = result.venues.map { Self.row($0.value1, distanceKm: $0.value2.distanceKm) }
            }
            phase = .loaded
        } catch LocationProvider.Failure.denied {
            // Recoverable only in Settings, so say which switch, not "error".
            phase = .locationDenied
        } catch {
            phase = .failed
        }
    }

    /// The next page, when the last card comes on screen.
    func loadMore(_ session: SessionModel) async {
        guard mode == .all, let cursor = nextCursor, let client = await session.client() else { return }
        nextCursor = nil
        let asked = filters
        guard let page = try? await client.listVenues(query: query(cursor: cursor)).ok.body.json.data,
              // The filters changed while it was on its way: not this list's page.
              asked == filters, mode == .all
        else { return }
        let seen = Set(rows.map(\.id))
        rows += page.items.map { Self.row($0) }.filter { !seen.contains($0.id) }
        nextCursor = page.nextCursor
    }

    private func query(cursor: String?) -> Operations.listVenues.Input.Query {
        // 50 is the server's ceiling for a page.
        .init(city: filters.city, sport: filters.sport, indoor: filters.indoor, cursor: cursor, limit: 50)
    }

    private func loadFavouriteIds(_ client: Client) async {
        if let ids = try? await client.listMyFavouriteVenues().ok.body.json.data.ids {
            favouriteIds = Set(ids)
        }
    }

    /// The heart on or off: shown at once, put back if the server says no.
    func toggleFavourite(_ venueId: String, session: SessionModel) async {
        guard let client = await session.client() else { return }
        let on = !favouriteIds.contains(venueId)
        if on { favouriteIds.insert(venueId) } else { favouriteIds.remove(venueId) }
        let saved: Bool
        if on {
            saved = (try? await client.addFavouriteVenue(path: .init(venueId: venueId)).ok) != nil
        } else {
            saved = (try? await client.removeFavouriteVenue(path: .init(venueId: venueId)).ok) != nil
        }
        guard saved else {
            if on { favouriteIds.remove(venueId) } else { favouriteIds.insert(venueId) }
            return
        }
        // «Любими» drops a club the moment its heart goes off.
        if mode == .favourites, !on { rows.removeAll { $0.id == venueId } }
    }

    /// Once; a failure leaves the filter without those sections until the next load.
    private func loadChoices(_ client: Client) async {
        guard cities.isEmpty, let facets = await VenueFacetChoices.load(client) else { return }
        cities = facets.cities
        sports = facets.sports
    }

    private static func row(_ venue: Components.Schemas.VenueSummary, distanceKm: Double? = nil) -> Row {
        Row(
            id: venue.id, name: venue.name, city: CityText.shown(venue.cityNames), country: venue.country,
            fromPriceCents: venue.fromPriceCents, currency: venue.currency, distanceKm: distanceKm,
            sports: venue.sports, avgRating: venue.avgRating, reviewCount: venue.reviewCount,
            cover: venue.cover, clubLogoUrl: venue.clubLogoUrl,
            lat: venue.lat, lng: venue.lng,
            freeStarts: venue.nextFreeStarts,
            // Absent until the server sends it (projectZ#667): Sofia, the
            // zone of every venue so far.
            timezone: venue.timezone ?? "Europe/Sofia"
        )
    }

    /// A new reach, from the slider: kept, and the list read again.
    func setRadius(_ km: Int, session: SessionModel) async {
        let km = min(max(km, 1), 100)
        guard km != radiusKm else { return }
        radiusKm = km
        UserDefaults.standard.set(km, forKey: "venues.radiusKm")
        if mode == .near { await load(session, quiet: true) }
    }

    /// The map's clubs for what is on: «Всички» reads every bookable club
    /// under the filters; near me and favourites show the list's own rows.
    func loadMap(_ session: SessionModel) async {
        guard mode == .all else {
            mapRows = rows
            return
        }
        guard let client = await session.client() else { return }
        mapLoading = true
        defer { mapLoading = false }
        if let data = try? await client.listVenuesForMap(
            query: .init(sport: filters.sport, city: filters.city, indoor: filters.indoor)
        ).ok.body.json.data {
            mapRows = data.venues.map { Self.row($0) }
        }
    }
}
