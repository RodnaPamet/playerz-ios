import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing

@testable import PlayerzAPI

/// The national ranking (playerz-ios#155, server projectZ#799), decoded
/// through the generated client: `GET /me/stats`'s `national` and
/// `GET /rankings/{sport}`, in the shapes the server's DTOs answer with and
/// its integration tests (`tests/integration/national-ranking.test.ts`) pin.
@Suite("The national ranking decodes the server's JSON")
struct RankingDecodingTests {
    private func client(_ replies: [String: (Int, String)]) -> Client {
        Playerz.client(baseURL: URL(string: "https://playerz.test/api/v1")!, transport: Canned(replies: replies))
    }

    private func stats(_ national: String?) async throws -> Components.Schemas.MyStats {
        try await client(["getMyStats": (200, statsJSON(national))]).getMyStats().ok.body.json.data
    }

    @Test("a ranked player: the place, of how many, the level")
    func ranked() async throws {
        let national = try #require(try await stats(
            #"{"sport":"PADEL","position":2,"total":2,"level":5.0,"matchesPlayed":5,"absent":null}"#
        ).national)
        #expect(national.sport == "PADEL")
        #expect(national.position == 2)
        #expect(national.total == 2)
        #expect(national.level == 5.0)
        #expect(national.matchesPlayed == 5)
        #expect(national.absent == nil)
    }

    @Test("too few results: no place, the count for «N от 5»")
    func fewResults() async throws {
        let national = try #require(try await stats(
            #"{"sport":"TENNIS","position":null,"total":1,"level":5.3,"matchesPlayed":4,"absent":"FEW_RESULTS"}"#
        ).national)
        #expect(national.position == nil)
        #expect(national.absent == "FEW_RESULTS")
        #expect(national.matchesPlayed == 4)
    }

    @Test("never played the sport: no level either")
    func neverPlayed() async throws {
        let national = try #require(try await stats(
            #"{"sport":"PADEL","position":null,"total":0,"level":null,"matchesPlayed":0,"absent":"FEW_RESULTS"}"#
        ).national)
        #expect(national.level == nil)
        #expect(national.total == 0)
    }

    @Test("a hidden level and an account that does not play")
    func hiddenAndNotPlaying() async throws {
        let hidden = try await stats(
            #"{"sport":"TENNIS","position":null,"total":1,"level":5.0,"matchesPlayed":8,"absent":"HIDDEN"}"#
        ).national
        #expect(hidden?.absent == "HIDDEN")
        let club = try await stats(
            #"{"sport":"TENNIS","position":null,"total":2,"level":null,"matchesPlayed":0,"absent":"NOT_PLAYING"}"#
        ).national
        #expect(club?.absent == "NOT_PLAYING")
    }

    @Test("a reason this build does not know still decodes (\"more may come\")")
    func unknownReason() async throws {
        let national = try await stats(
            #"{"sport":"TENNIS","position":null,"total":3,"level":4.0,"matchesPlayed":6,"absent":"SUSPENDED"}"#
        ).national
        #expect(national?.absent == "SUSPENDED")
    }

    @Test("no sport: null")
    func noSport() async throws {
        #expect(try await stats("null").national == nil)
    }

    @Test("today's production server, which sends no `national` at all, still decodes (ABSENT_TOLERATED)")
    func olderServer() async throws {
        let stats = try await stats(nil)
        #expect(stats.national == nil)
        #expect(stats.sport == "PADEL")
    }

    @Test("a page of the ranking: places, first names, pictures, the caller marked")
    func firstPage() async throws {
        let page = try await client(["listNationalRanking": (200, Self.pageOne)])
            .listNationalRanking(path: .init(sport: "TENNIS"))
            .ok.body.json.data
        #expect(page.sport == "TENNIS")
        #expect(page.total == 5)
        #expect(page.items.map(\.position) == [1, 2])
        #expect(page.items[0].firstName == "Ана")
        #expect(page.items[0].avatarUrl == "/api/media/avatars/u-ana.webp")
        #expect(page.items[0].level == 6)
        #expect(page.items[0].matchesPlayed == 9)
        #expect(page.items[0].isYou == false)
        #expect(page.items[1].firstName == nil)
        #expect(page.items[1].avatarUrl == nil)
        #expect(page.items[1].isYou)
        #expect(page.nextCursor == "2")
    }

    @Test("the next page skips a place left out for a block, and ends")
    func secondPage() async throws {
        let page = try await client(["listNationalRanking": (200, Self.pageTwo)])
            .listNationalRanking(path: .init(sport: "TENNIS"), query: .init(cursor: "2"))
            .ok.body.json.data
        #expect(page.items.map(\.position) == [4, 5])
        #expect(page.nextCursor == nil)
    }

    @Test("past the end: no rows, the total still there")
    func pastTheEnd() async throws {
        let page = try await client(["listNationalRanking": (200, #"{"data":{"sport":"TENNIS","total":5,"items":[],"nextCursor":null}}"#)])
            .listNationalRanking(path: .init(sport: "TENNIS"), query: .init(cursor: "5"))
            .ok.body.json.data
        #expect(page.items.isEmpty)
        #expect(page.total == 5)
    }

    @Test("an unknown sport is a 404, signed out a 401")
    func refusals() async throws {
        let error = #"{"error":{"code":"NOT_FOUND","message":"No such sport","requestId":"r1"}}"#
        let missing = try await client(["listNationalRanking": (404, error)])
            .listNationalRanking(path: .init(sport: "CURLING"))
        guard case .notFound = missing else { Issue.record("expected 404, got \(missing)"); return }
        let unauthorized = #"{"error":{"code":"UNAUTHORIZED","message":"Authentication required","requestId":"r2"}}"#
        let signedOut = try await client(["listNationalRanking": (401, unauthorized)])
            .listNationalRanking(path: .init(sport: "TENNIS"))
        guard case .unauthorized = signedOut else { Issue.record("expected 401, got \(signedOut)"); return }
    }

    @Test("the sport goes in the path, the cursor and limit in the query")
    func request() async throws {
        let seen = Recorded()
        let client = Playerz.client(
            baseURL: URL(string: "https://playerz.test/api/v1")!,
            transport: Recording(seen: seen, json: Self.pageTwo)
        )
        _ = try await client.listNationalRanking(path: .init(sport: "TENNIS"), query: .init(cursor: "2", limit: 20))
        let path = try #require(await seen.path)
        #expect(path.hasPrefix("/api/v1/rankings/TENNIS?"))
        #expect(path.contains("cursor=2"))
        #expect(path.contains("limit=20"))
    }

    // `toNationalRankingDto` over the integration test's paging case: five
    // ranked, limit 2, the third in a block with the caller.
    private static let pageOne = #"""
    {"data":{"sport":"TENNIS","total":5,"items":[
      {"position":1,"userId":"u-ana","firstName":"Ана","avatarUrl":"/api/media/avatars/u-ana.webp","level":6,"matchesPlayed":9,"isYou":false},
      {"position":2,"userId":"u-me","firstName":null,"avatarUrl":null,"level":5,"matchesPlayed":7,"isYou":true}
    ],"nextCursor":"2"}}
    """#

    private static let pageTwo = #"""
    {"data":{"sport":"TENNIS","total":5,"items":[
      {"position":4,"userId":"u-4","firstName":"Иван","avatarUrl":null,"level":4.3,"matchesPlayed":6,"isYou":false},
      {"position":5,"userId":"u-5","firstName":"Мария","avatarUrl":null,"level":4.3,"matchesPlayed":5,"isYou":false}
    ],"nextCursor":null}}
    """#
}

/// `GET /me/stats` for a newcomer in padel, with `national` as given; nil
/// leaves the key out, as a server from before projectZ#799 answers.
private func statsJSON(_ national: String?) -> String {
    let months = (1...12).map { #"{"month":"2026-\#(String(format: "%02d", $0))","games":0}"# }.joined(separator: ",")
    let hours = Array(repeating: "0", count: 24).joined(separator: ",")
    let tail = national.map { #","national":\#($0)"# } ?? ""
    return #"{"data":{"sports":["PADEL"],"sport":"PADEL","rating":null,"performance":{"games":0,"wins":0,"losses":0,"draws":0,"winRate":null,"currentStreak":null,"bestWinStreak":0},"form":[],"sets":null,"partners":[],"rivals":[],"activity":{"months":[\#(months)],"weekdays":[0,0,0,0,0,0,0],"hours":[\#(hours)],"venues":[]},"standing":null\#(tail),"milestones":[]}}"#
}

private actor Recorded {
    var path: String?
    func record(_ path: String?) { self.path = path }
}

/// Answers every call with `json`, keeping the path it was asked for.
private struct Recording: ClientTransport {
    let seen: Recorded
    let json: String

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        await seen.record(baseURL.path + (request.path ?? ""))
        return (HTTPResponse(status: .ok, headerFields: [.contentType: "application/json"]), HTTPBody(json))
    }
}
