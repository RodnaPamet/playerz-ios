import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing

@testable import PlayerzAPI

/// Real v1 responses for «Близък кръг» (projectZ#745, playerz-ios#134),
/// decoded through the generated client.
///
/// Captured from the server's routes on a real database: Мария asks Георги
/// into her circle, Георги asks Петър (still waiting), and Елена and Николай
/// accept his requests. Then Георги reads his circle and Елена's card.
@Suite("The close circle decodes the server's JSON")
struct CircleDecodingTests {
    private func client(_ replies: [String: (Int, String)]) -> Client {
        Playerz.client(
            baseURL: URL(string: "https://playerz.test/api/v1")!,
            transport: Canned(replies: replies)
        )
    }

    @Test func theCircleWithRequestsBothWays() async throws {
        let circle = try await client(["getMyCircle": (200, CIRCLE)])
            .getMyCircle().ok.body.json.data
        #expect(circle.members.map(\.name) == ["Николай Стоянов", "Елена Димитрова"])
        #expect(circle.incoming.first?.name == "Мария Георгиева")
        #expect(circle.incoming.first?.requestId == "cmxbtb5dd00052mizp9m0mg3s")
        #expect(circle.outgoing.first?.name == "Петър Иванов")
    }

    @Test func askingAndAccepting() async throws {
        let asked = try await client(["requestCircle": (200, REQUEST)])
            .requestCircle(body: .json(.init(userId: "u"))).ok.body.json.data
        #expect(asked.state == "REQUESTED")
        #expect(asked.requestId == "cmxbtb5dd00052mizp9m0mg3s")
        let accepted = try await client(["acceptCircleRequest": (200, ACCEPT)])
            .acceptCircleRequest(path: .init(id: "r")).ok.body.json.data
        #expect(accepted.state == "MEMBER")
        #expect(accepted.requestId == nil)
    }

    @Test func theCardSaysWhereTheTwoStand() async throws {
        let card = try await client(["getPlayerCard": (200, CARD)])
            .getPlayerCard(path: .init(id: "u")).ok.body.json.data
        #expect(card.circle?.state == "MEMBER")
        // A server before P96 sends no `circle`: the card still decodes.
        let older = try await client(["getPlayerCard": (200, NO_CIRCLE)])
            .getPlayerCard(path: .init(id: "u")).ok.body.json.data
        #expect(older.circle == nil)
    }

    @Test func aStateANewerServerAddsStillDecodes() async throws {
        let later = try await client(["requestCircle": (200, #"{"data":{"state":"BLOCKED_LATER"}}"#)])
            .requestCircle(body: .json(.init(userId: "u"))).ok.body.json.data
        #expect(later.state == "BLOCKED_LATER")
    }

    @Test func refusalsCarryTheirCode() async throws {
        let response = try await client(["requestCircle": (404, NOT_FOUND)])
            .requestCircle(body: .json(.init(userId: "u")))
        guard case let .notFound(refusal) = response else {
            Issue.record("a refused request is 404")
            return
        }
        #expect(try refusal.body.json.error.code == "PLAYER_NOT_FOUND")
    }
}

private let CIRCLE = #"{"data":{"members":[{"userId":"cmv71azl3000alhiz973xo7tf","name":"Николай Стоянов","avatarUrl":null,"since":"2026-12-06T12:23:04.426Z"},{"userId":"cmv71az8g000gkniz4x67t3ib","name":"Елена Димитрова","avatarUrl":null,"since":"2026-12-06T12:23:04.343Z"}],"incoming":[{"userId":"cmv71aqut0001juiz6fhdcq81","name":"Мария Георгиева","avatarUrl":null,"requestId":"cmxbtb5dd00052mizp9m0mg3s","createdAt":"2026-12-06T12:23:04.177Z"}],"outgoing":[{"userId":"cmv71ayii0000mhizwrkak72m","name":"Петър Иванов","avatarUrl":null,"requestId":"cmxbtb5fk00072mizku4xlt98","createdAt":"2026-12-06T12:23:04.256Z"}]}}"#
private let REQUEST = #"{"data":{"state":"REQUESTED","requestId":"cmxbtb5dd00052mizp9m0mg3s"}}"#
private let ACCEPT = #"{"data":{"state":"MEMBER"}}"#
private let CARD = #"{"data":{"userId":"cmv71az8g000gkniz4x67t3ib","name":"Елена Димитрова","avatarUrl":null,"sports":[],"circle":{"state":"MEMBER"}}}"#
private let NO_CIRCLE = #"{"data":{"userId":"cmv71az8g000gkniz4x67t3ib","name":"Елена Димитрова","avatarUrl":null,"sports":[]}}"#
private let NOT_FOUND = #"{"error":{"code":"PLAYER_NOT_FOUND","message":"Player not found","requestId":"r1"}}"#
