import Foundation
import Testing

@testable import PlayerzAPI

/// A venue's opening hours, amenities and the free-time chips on its card
/// (projectZ#667), as the server sends them and as the app lists them.
@Suite("Venue hours, amenities and free starts")
struct VenueInfoTests {
    private static func client(_ replies: [String: (Int, String)]) -> Client {
        Playerz.client(baseURL: URL(string: "https://playerz.test/api/v1")!, transport: Canned(replies: replies))
    }

    private static func at(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    // MARK: Decoding

    @Test("a card carries its hours, amenities and free starts")
    func listDecodes() async throws {
        let page = try await Self.client(["listVenues": (200, LIST)]).listVenues(.init()).ok.body.json.data
        let venue = try #require(page.items.first)
        #expect(venue.timezone == "Europe/Sofia")
        #expect(venue.hours?.map(\.dayOfWeek) == [1, 2, 6])
        #expect(venue.hours?.first?.open == "08:00")
        #expect(venue.hours?.last?.close == "24:00")
        #expect(venue.nextFreeStarts == [Self.at("2026-12-22T17:00:00Z"), Self.at("2026-12-22T17:30:00Z"), Self.at("2026-12-23T06:00:00Z")])
    }

    @Test("an amenity this build has never seen decodes, and is not shown")
    func unknownAmenityDecodes() async throws {
        let page = try await Self.client(["listVenues": (200, LIST)]).listVenues(.init()).ok.body.json.data
        let venue = try #require(page.items.first)
        #expect(venue.amenities == ["SHOWERS", "SAUNA", "PARKING"])
        #expect(VenueAmenities.shown(venue.amenities) == ["PARKING", "SHOWERS"])
    }

    @Test("a card without free starts reads as unknown, not as nothing free")
    func absentFreeStarts() async throws {
        let page = try await Self.client(["listVenues": (200, LIST)]).listVenues(.init()).ok.body.json.data
        let second = try #require(page.items.last)
        #expect(second.nextFreeStarts == nil)
        #expect(second.hours == [])
        #expect(second.amenities == [])
    }

    @Test("a card near me carries its free starts too")
    func nearDecodes() async throws {
        let result = try await Self.client(["findVenuesNear": (200, NEAR)])
            .findVenuesNear(.init(query: .init(lat: 42.7, lng: 23.3))).ok.body.json.data
        let venue = try #require(result.venues.first)
        #expect(venue.value1.nextFreeStarts == [])
        #expect(venue.value2.distanceKm == 1.5)
    }

    @Test("the venue page carries its hours and amenities")
    func detailDecodes() async throws {
        let venue = try await Self.client(["getVenue": (200, DETAIL)]).getVenue(.init(path: .init(id: "v1"))).ok.body.json.data
        #expect(venue.amenities == ["CAFE", "FLOODLIGHTS"])
        #expect(venue.hours?.count == 7)
        #expect(VenueAmenities.shown(venue.amenities) == ["FLOODLIGHTS", "CAFE"])
    }

    // Prod before the server's change is deployed (projectZ#667, server #777)
    // sends none of the new keys. A build that ships first must still read
    // every venue list, the venue page and the club page, and show nothing new.

    @Test("a card from a server without the new keys decodes, with nothing to show")
    func listWithoutNewKeys() async throws {
        let page = try await Self.client(["listVenues": (200, LIST_BEFORE)]).listVenues(.init()).ok.body.json.data
        let venue = try #require(page.items.first)
        #expect(venue.timezone == nil && venue.hours == nil && venue.amenities == nil && venue.nextFreeStarts == nil)
        #expect(VenueWeek.days(venue.hours, timezone: venue.timezone ?? "Europe/Sofia").isEmpty)
        #expect(VenueAmenities.shown(venue.amenities).isEmpty)
        #expect(FreeStarts.chips(venue.nextFreeStarts, timezone: "Europe/Sofia").isEmpty)
    }

    @Test("a card near me from a server without the new keys decodes")
    func nearWithoutNewKeys() async throws {
        let result = try await Self.client(["findVenuesNear": (200, NEAR_BEFORE)])
            .findVenuesNear(.init(query: .init(lat: 42.7, lng: 23.3))).ok.body.json.data
        let venue = try #require(result.venues.first)
        #expect(venue.value1.hours == nil)
        #expect(venue.value2.distanceKm == 1.5)
    }

    @Test("the venue page from a server without the new keys decodes, with no hours or amenities")
    func detailWithoutNewKeys() async throws {
        let venue = try await Self.client(["getVenue": (200, DETAIL_BEFORE)]).getVenue(.init(path: .init(id: "v1"))).ok.body.json.data
        #expect(venue.hours == nil && venue.amenities == nil)
        #expect(VenueWeek.days(venue.hours, timezone: venue.timezone).isEmpty)
        #expect(VenueAmenities.shown(venue.amenities).isEmpty)
    }

    @Test("the club page from a server without the new keys decodes")
    func clubWithoutNewKeys() async throws {
        let club = try await Self.client(["getClub": (200, CLUB_BEFORE)]).getClub(.init(path: .init(slug: "demo"))).ok.body.json.data
        let venue = try #require(club.venues.first)
        #expect(venue.hours == nil && venue.amenities == nil)
    }

    @Test("the app's amenities are the server's, in its order")
    func amenitiesMatchTheSpec() throws {
        let url = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources/PlayerzAPI/openapi.json")
        let spec = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let schemas = try #require((spec["components"] as? [String: Any])?["schemas"] as? [String: Any])
        let amenity = try #require(schemas["VenueAmenity"] as? [String: Any])
        // Open: a frozen enum would fail the whole page on a new code.
        #expect(amenity["enum"] == nil)
        #expect(amenity["x-known-values"] as? [String] == VenueAmenities.known)
    }

    // MARK: The week

    @Test("the week runs Monday first, a day not listed closed, today at the venue marked")
    func week() {
        let hours: [Components.Schemas.VenueOpeningDay] = [
            .init(dayOfWeek: 0, open: "10:00", close: "18:00"),
            .init(dayOfWeek: 1, open: "08:00", close: "22:00"),
        ]
        // Tuesday 22 Dec 2026, 23:30 UTC: already Wednesday in Sofia.
        let days = VenueWeek.days(hours, timezone: "Europe/Sofia", now: Self.at("2026-12-22T23:30:00Z"))
        #expect(days.map(\.dayOfWeek) == [1, 2, 3, 4, 5, 6, 0])
        #expect(days[0].open == "08:00" && days[0].close == "22:00" && !days[0].isClosed)
        #expect(days[1].isClosed)
        #expect(days[6].open == "10:00")
        #expect(days.filter(\.isToday).map(\.dayOfWeek) == [3])
    }

    @Test("no hours given is no week, not closed every day")
    func noHours() {
        #expect(VenueWeek.days([], timezone: "Europe/Sofia").isEmpty)
    }

    // MARK: Free starts

    @Test("today's starts are times, tomorrow's are marked, on the venue's clock")
    func chips() {
        let now = Self.at("2026-12-22T16:10:00Z") // 18:10 in Sofia
        let chips = FreeStarts.chips(
            [Self.at("2026-12-22T17:00:00Z"), Self.at("2026-12-22T17:30:00Z"), Self.at("2026-12-23T06:00:00Z")],
            timezone: "Europe/Sofia", now: now
        )
        #expect(chips.map(\.time) == ["19:00", "19:30", "08:00"])
        #expect(chips.map(\.isTomorrow) == [false, false, true])
    }

    @Test("the venue's midnight decides tomorrow, not the phone's")
    func venueMidnight() {
        // 21:30 UTC is 23:30 in Sofia: 22:30 UTC is past Sofia's midnight.
        let chips = FreeStarts.chips(
            [Self.at("2026-12-22T21:45:00Z"), Self.at("2026-12-22T22:30:00Z")],
            timezone: "Europe/Sofia", now: Self.at("2026-12-22T21:30:00Z")
        )
        #expect(chips.map(\.time) == ["23:45", "00:30"])
        #expect(chips.map(\.isTomorrow) == [false, true])
    }

    @Test("a start that has begun, or one past tomorrow, is not a chip; three at most, soonest first")
    func dropsAndCaps() {
        let now = Self.at("2026-12-22T10:00:00Z")
        let chips = FreeStarts.chips(
            [
                Self.at("2026-12-22T16:00:00Z"), Self.at("2026-12-22T09:00:00Z"),
                Self.at("2026-12-24T08:00:00Z"), Self.at("2026-12-22T12:00:00Z"),
                Self.at("2026-12-22T14:00:00Z"), Self.at("2026-12-22T12:00:00Z"),
            ],
            timezone: "Europe/Sofia", now: now
        )
        #expect(chips.map(\.date) == [Self.at("2026-12-22T12:00:00Z"), Self.at("2026-12-22T14:00:00Z"), Self.at("2026-12-22T16:00:00Z")])
    }

    @Test("unknown free starts are no chips")
    func unknown() {
        #expect(FreeStarts.chips(nil, timezone: "Europe/Sofia").isEmpty)
    }
}

private let LIST = #"""
{"data":{"items":[
 {"id":"v1","slug":"demo","clubSlug":"demo","publicSlug":null,"name":"Демо клуб","city":"София","cityKey":"sofia","cityNames":{"bg":"София","en":"Sofia"},"country":"BG","avgRating":4.5,"reviewCount":12,"sports":["TENNIS","PADEL"],"fromPriceCents":2400,"currency":"EUR","clubLogoUrl":null,"coverPhotoUrl":null,"cover":null,"lat":42.69,"lng":23.32,
  "timezone":"Europe/Sofia","amenities":["SHOWERS","SAUNA","PARKING"],
  "hours":[{"dayOfWeek":1,"open":"08:00","close":"22:00"},{"dayOfWeek":2,"open":"08:00","close":"22:00"},{"dayOfWeek":6,"open":"09:00","close":"24:00"}],
  "nextFreeStarts":["2026-12-22T17:00:00.000Z","2026-12-22T17:30:00.000Z","2026-12-23T06:00:00.000Z"]},
 {"id":"v2","slug":"old","clubSlug":"old","publicSlug":null,"name":"Old","city":"Пловдив","cityKey":null,"cityNames":{"bg":"Пловдив","en":"Plovdiv"},"country":"BG","avgRating":0,"reviewCount":0,"sports":[],"fromPriceCents":null,"currency":null,"clubLogoUrl":null,"coverPhotoUrl":null,"cover":null,"lat":42.1,"lng":24.7,
  "timezone":"Europe/Sofia","amenities":[],"hours":[]}
],"nextCursor":null}}
"""#

private let NEAR = #"""
{"data":{"venues":[
 {"id":"v1","slug":"demo","clubSlug":"demo","publicSlug":null,"name":"Демо клуб","city":"София","cityKey":"sofia","cityNames":{"bg":"София","en":"Sofia"},"country":"BG","avgRating":4.5,"reviewCount":12,"sports":["TENNIS"],"fromPriceCents":2400,"currency":"EUR","clubLogoUrl":null,"coverPhotoUrl":null,"cover":null,"lat":42.69,"lng":23.32,
  "timezone":"Europe/Sofia","amenities":["PARKING"],"hours":[],"nextFreeStarts":[],"distanceKm":1.5}
],"radiusKm":25,"maxResults":50,"paginated":false}}
"""#

private let DETAIL = #"""
{"data":{"id":"v1","slug":"demo","clubSlug":"demo","publicSlug":null,"name":"Демо клуб","city":"София","cityKey":"sofia","cityNames":{"bg":"София","en":"Sofia"},"country":"BG","avgRating":4.5,"reviewCount":12,"sports":["TENNIS"],"fromPriceCents":2400,"currency":"EUR","clubLogoUrl":null,"coverPhotoUrl":null,"cover":null,
 "description":null,"addressLine":"ул. Тест 1","lat":42.69,"lng":23.32,"timezone":"Europe/Sofia","phone":null,"openingHours":{},"photos":[],"resources":[],"cancellationCutoffHours":24,
 "amenities":["CAFE","FLOODLIGHTS"],
 "hours":[{"dayOfWeek":0,"open":"09:00","close":"20:00"},{"dayOfWeek":1,"open":"08:00","close":"22:00"},{"dayOfWeek":2,"open":"08:00","close":"22:00"},{"dayOfWeek":3,"open":"08:00","close":"22:00"},{"dayOfWeek":4,"open":"08:00","close":"22:00"},{"dayOfWeek":5,"open":"08:00","close":"23:00"},{"dayOfWeek":6,"open":"09:00","close":"24:00"}]}}
"""#

// The shapes prod sends before projectZ#667 is deployed: no `timezone`,
// `amenities`, `hours` or `nextFreeStarts` on a card, no `amenities` or
// `hours` on the venue page or a club's venue.
private let CARD_BEFORE = #"""
"id":"v1","slug":"demo","clubSlug":"demo","publicSlug":null,"name":"Демо клуб","city":"София","cityKey":"sofia","cityNames":{"bg":"София","en":"Sofia"},"country":"BG","avgRating":4.5,"reviewCount":12,"sports":["TENNIS"],"fromPriceCents":2400,"currency":"EUR","clubLogoUrl":null,"coverPhotoUrl":null,"cover":null,"lat":42.69,"lng":23.32
"""#

private let LIST_BEFORE = #"{"data":{"items":[{"# + CARD_BEFORE + #"}],"nextCursor":null}}"#

private let NEAR_BEFORE = #"{"data":{"venues":[{"# + CARD_BEFORE + #","distanceKm":1.5}],"radiusKm":25,"maxResults":50,"paginated":false}}"#

private let DETAIL_BEFORE = #"""
{"data":{"id":"v1","slug":"demo","clubSlug":"demo","publicSlug":null,"name":"Демо клуб","city":"София","cityKey":"sofia","cityNames":{"bg":"София","en":"Sofia"},"country":"BG","avgRating":4.5,"reviewCount":12,"sports":["TENNIS"],"fromPriceCents":2400,"currency":"EUR","clubLogoUrl":null,"coverPhotoUrl":null,"cover":null,
 "description":null,"addressLine":"ул. Тест 1","lat":42.69,"lng":23.32,"timezone":"Europe/Sofia","phone":null,"openingHours":{},"photos":[],"resources":[],"cancellationCutoffHours":24}}
"""#

private let CLUB_BEFORE = #"""
{"data":{"id":"c1","slug":"demo","name":"Демо клуб","logoUrl":null,"description":null,"phone":null,"cover":null,
 "venues":[{"id":"v1","publicSlug":"demo","name":"Демо клуб","addressLine":"ул. Тест 1","city":"София","cityKey":"sofia","cityNames":{"bg":"София","en":"Sofia"},"country":"BG","timezone":"Europe/Sofia","phone":null,"sports":["TENNIS"],"resourceTypes":["COURT"],"cover":null}]}}
"""#
