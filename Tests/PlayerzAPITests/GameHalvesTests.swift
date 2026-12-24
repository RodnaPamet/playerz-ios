import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing

@testable import PlayerzAPI

/// Answers each operation with a status and body, and keeps the JSON it was sent.
private actor Wire: ClientTransport {
    private let replies: [String: (Int, String)]
    private(set) var sent: [String: String] = [:]

    init(_ replies: [String: (Int, String)]) { self.replies = replies }

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        if let body { sent[operationID] = try await String(collecting: body, upTo: 1 << 16) }
        guard let (status, json) = replies[operationID] else {
            return (HTTPResponse(status: .notFound), nil)
        }
        return (
            HTTPResponse(status: .init(code: status), headerFields: [.contentType: "application/json"]),
            HTTPBody(json)
        )
    }

    /// What `operationID` was sent, as a JSON object.
    func body(_ operationID: String) throws -> [String: String?]? {
        guard let text = sent[operationID] else { return nil }
        return try JSONDecoder().decode([String: String?].self, from: Data(text.utf8))
    }
}

private func client(_ wire: Wire) -> Client {
    Playerz.client(baseURL: URL(string: "https://playerz.test/api/v1")!, transport: wire)
}

private typealias Player = Components.Schemas.OpenGamePlayer
private typealias Half = Components.Schemas.OpenGameHalf

private func player(
    _ name: String, _ side: Components.Schemas.GameSide?, id: String?, booker: Bool = false, you: Bool = false
) -> Player {
    .init(firstName: name, avatarUrl: nil, level: nil, isBooker: booker, isYou: you, side: side, participantId: id)
}

private func halves(
    a: (Int, Int, Int), b: (Int, Int, Int), spotsLeft: Int, players: [Player]?, booker: Bool = false
) -> GameHalves? {
    GameHalves(
        sides: .init(
            A: Half(taken: a.0, free: a.1, open: a.2),
            B: Half(taken: b.0, free: b.1, open: b.2)
        ),
        players: players,
        spotsLeft: spotsLeft,
        viewerIsBooker: booker
    )
}

/// A game of a sport played in teams (projectZ#796): the halves, who may move
/// whom, and what the phone sends.
@Suite("Game halves")
struct GameHalvesTests {
    // ─── Decoding the server's JSON ──────────────────────────────────

    @Test("a padel game for four: the halves' counts and each player's half")
    func decodesSidesAndPlayersSides() async throws {
        let wire = Wire(["getOpenGame": (200, SIDED_GAME)])
        let game = try await client(wire).getOpenGame(path: .init(id: "g")).ok.body.json.data
        let sides = try #require(game.sides)
        #expect(sides.A == Half(taken: 2, free: 0, open: 0))
        #expect(sides.B == Half(taken: 1, free: 1, open: 1))
        let players = try #require(game.players)
        #expect(players.map(\.side) == [.A, .A, .B])
        #expect(players.map(\.participantId) == [nil, "p1", "p2"])

        let halves = try #require(GameHalves(game: game))
        #expect(halves.a.players.map(\.firstName) == ["Иван", "Вие"])
        #expect(halves.b.players.map(\.firstName) == ["Петър"])
        #expect(halves.mySide == .A)
    }

    @Test("a singles: the server sends null for the halves and for each player's")
    func singlesHasNoSides() async throws {
        let wire = Wire(["getOpenGame": (200, SINGLES)])
        let game = try await client(wire).getOpenGame(path: .init(id: "g")).ok.body.json.data
        #expect(game.sides == nil)
        #expect(game.players?.map(\.side) == [nil, nil])
        #expect(GameHalves(game: game) == nil)
        #expect(GameSeats(game: game, picture: { _ in nil }).halves == nil)
    }

    @Test("today's server sends neither key, and the game still reads as before")
    func anOlderServer() async throws {
        let wire = Wire(["getOpenGame": (200, OLD_SERVER)])
        let game = try await client(wire).getOpenGame(path: .init(id: "g")).ok.body.json.data
        #expect(game.sides == nil)
        #expect(game.players?.first?.side == nil && game.players?.first?.participantId == nil)
        #expect(GameHalves(game: game) == nil)
    }

    @Test("a refused move carries its code")
    func refusals() async throws {
        for (status, code) in [(409, "SIDE_FULL"), (409, "NOT_ON_SIDE"), (409, "NO_SIDES"), (429, "RATE_LIMITED")] {
            let wire = Wire(["moveGameSide": (status, #"{"error":{"code":"\#(code)","message":"no"}}"#)])
            let response = try await client(wire)
                .moveGameSide(path: .init(id: "g"), body: .json(GameHalves.switchRequest(to: .B)))
            switch response {
            case .conflict(let refused): #expect(try refused.body.json.error.code == code)
            case .tooManyRequests(let refused): #expect(try refused.body.json.error.code == code)
            default: Issue.record("\(code) read as \(response)")
            }
        }
    }

    @Test("a move answers the game with the halves as they are now")
    func aMoveAnswersTheGame() async throws {
        let wire = Wire(["moveGameSide": (200, SIDED_GAME)])
        let game = try await client(wire)
            .moveGameSide(path: .init(id: "g"), body: .json(GameHalves.switchRequest(to: .A)))
            .ok.body.json.data
        #expect(game.sides?.B.open == 1)
    }

    // ─── What the phone sends ────────────────────────────────────────

    @Test("asking on a game with sides sends the half picked")
    func askWithASide() async throws {
        let wire = Wire(["askToJoinGame": (201, SIDED_GAME)])
        _ = try await client(wire).askToJoinGame(
            path: .init(id: "g"), body: .json(GameHalves.askBody(note: nil, slotId: nil, side: .B))
        )
        #expect(try await wire.body("askToJoinGame") == ["side": "B"])
    }

    @Test("asking without a half, or for a lineup position, sends no side")
    func askWithoutASide() async throws {
        let wire = Wire(["askToJoinGame": (201, SIDED_GAME)])
        _ = try await client(wire).askToJoinGame(
            path: .init(id: "g"), body: .json(GameHalves.askBody(note: "Здравей", slotId: nil, side: nil))
        )
        #expect(try await wire.body("askToJoinGame") == ["note": "Здравей"])
        _ = try await client(wire).askToJoinGame(
            path: .init(id: "g"), body: .json(GameHalves.askBody(note: nil, slotId: "A-3", side: .B))
        )
        #expect(try await wire.body("askToJoinGame") == ["slotId": "A-3"])
    }

    @Test("«Смени страната» names only the half: the caller is the one moving")
    func switchBody() async throws {
        let wire = Wire(["moveGameSide": (200, SIDED_GAME)])
        _ = try await client(wire)
            .moveGameSide(path: .init(id: "g"), body: .json(GameHalves.switchRequest(to: .B)))
        #expect(try await wire.body("moveGameSide") == ["side": "B"])
    }

    @Test("the booker's move and swaps, as sent")
    func bookerBodies() async throws {
        let ivan = player("Иван", .A, id: nil, booker: true, you: true)
        let maria = player("Мария", .A, id: "p1")
        let petar = player("Петър", .B, id: "p2")
        let elena = player("Елена", .B, id: "p3")
        let roomy = try #require(halves(a: (2, 0, 0), b: (1, 1, 1), spotsLeft: 1, players: [ivan, maria, petar], booker: true))
        let full = try #require(halves(a: (2, 0, 0), b: (2, 0, 0), spotsLeft: 0, players: [ivan, maria, petar, elena], booker: true))

        let wire = Wire(["moveGameSide": (200, SIDED_GAME)])
        let move = try #require(roomy.bookerActions(for: maria).first?.request)
        _ = try await client(wire).moveGameSide(path: .init(id: "g"), body: .json(move))
        #expect(try await wire.body("moveGameSide") == ["side": "B", "participantId": "p1"])

        let swap = try #require(full.bookerActions(for: maria).first?.request)
        _ = try await client(wire).moveGameSide(path: .init(id: "g"), body: .json(swap))
        #expect(try await wire.body("moveGameSide") == ["side": "B", "participantId": "p1", "swapWith": "p2"])

        // Petar with the booker: sent as the booker swapping with Petar.
        let withMe = try #require(full.bookerActions(for: petar).first { $0.kind == .swap(with: ivan) }?.request)
        _ = try await client(wire).moveGameSide(path: .init(id: "g"), body: .json(withMe))
        #expect(try await wire.body("moveGameSide") == ["side": "B", "swapWith": "p2"])
    }

    // ─── Which actions show ──────────────────────────────────────────

    @Test("a player switches while the other half has room, and is told when it has none")
    func switchOffer() throws {
        let me = player("Вие", .A, id: "p1", you: true)
        let ivan = player("Иван", .A, id: nil, booker: true)
        let roomy = try #require(halves(a: (2, 0, 0), b: (0, 2, 2), spotsLeft: 2, players: [ivan, me]))
        #expect(roomy.switchOffer == .can(to: .B))
        let full = try #require(halves(a: (2, 0, 0), b: (2, 0, 0), spotsLeft: 0, players: [ivan, me, player("П", .B, id: "p2"), player("Е", .B, id: "p3")]))
        #expect(full.switchOffer == .full)
        // Somebody who only asked sees the players but is not on a half.
        let asked = try #require(halves(a: (1, 1, 1), b: (0, 2, 2), spotsLeft: 3, players: [ivan]))
        #expect(asked.switchOffer == nil)
        // A browser sees counts only.
        let browsing = try #require(halves(a: (1, 1, 1), b: (0, 2, 2), spotsLeft: 3, players: nil))
        #expect(browsing.switchOffer == nil && !browsing.named && browsing.a.players.isEmpty)
    }

    @Test("the booker can switch their own seat too")
    func bookerSwitchesThemselves() throws {
        let ivan = player("Иван", .A, id: nil, booker: true, you: true)
        let game = try #require(halves(a: (1, 1, 1), b: (0, 2, 2), spotsLeft: 3, players: [ivan], booker: true))
        #expect(game.switchOffer == .can(to: .B))
        #expect(game.bookerActions(for: ivan).isEmpty)
    }

    @Test("the booker moves a player while the other half has room")
    func bookerMoves() throws {
        let ivan = player("Иван", .A, id: nil, booker: true, you: true)
        let maria = player("Мария", .A, id: "p1")
        let game = try #require(halves(a: (2, 0, 0), b: (0, 2, 2), spotsLeft: 2, players: [ivan, maria], booker: true))
        #expect(game.bookerActions(for: maria).map(\.kind) == [.move(to: .B)])
    }

    @Test("the other half full: a swap with each player on it, the booker included")
    func bookerSwaps() throws {
        let ivan = player("Иван", .B, id: nil, booker: true, you: true)
        let maria = player("Мария", .A, id: "p1")
        let petar = player("Петър", .A, id: "p2")
        let elena = player("Елена", .B, id: "p3")
        let game = try #require(halves(a: (2, 0, 0), b: (2, 0, 0), spotsLeft: 0, players: [ivan, maria, petar, elena], booker: true))
        #expect(game.bookerActions(for: maria).map(\.kind) == [.swap(with: ivan), .swap(with: elena)])
        #expect(game.bookerActions(for: elena).map(\.kind) == [.swap(with: maria), .swap(with: petar)])
        // The swap with the booker's seat is sent as the booker's own.
        let withMe = try #require(game.bookerActions(for: maria).first?.request)
        #expect(withMe == .init(side: .A, swapWith: "p1"))
    }

    @Test("a full half with nobody on it to swap with is shown, not offered")
    func fullAndEmpty() throws {
        let ivan = player("Иван", .A, id: nil, booker: true, you: true)
        let maria = player("Мария", .A, id: "p1")
        // A game that shrank keeps its halves: B holds none and has none.
        let game = try #require(halves(a: (2, 0, 0), b: (0, 0, 0), spotsLeft: 0, players: [ivan, maria], booker: true))
        let actions = game.bookerActions(for: maria)
        #expect(actions.map(\.kind) == [.full(.B)] && actions.first?.request == nil)
    }

    @Test("nobody but the booker gets the menu")
    func onlyTheBooker() throws {
        let ivan = player("Иван", .A, id: nil, booker: true)
        let me = player("Вие", .A, id: "p1", you: true)
        let maria = player("Мария", .B, id: "p2")
        let game = try #require(halves(a: (2, 0, 0), b: (1, 1, 1), spotsLeft: 1, players: [ivan, me, maria]))
        #expect(game.bookerActions(for: maria).isEmpty)
        #expect(game.bookerActions(for: ivan).isEmpty)
    }

    @Test("asking offers both halves, the full one not, the roomier one picked")
    func askChoices() throws {
        let game = try #require(halves(a: (2, 0, 0), b: (1, 1, 1), spotsLeft: 1, players: nil))
        #expect(game.choices.map(\.offered) == [false, true])
        #expect(game.suggested == .B)
        let tie = try #require(halves(a: (1, 1, 1), b: (1, 1, 1), spotsLeft: 2, players: nil))
        #expect(tie.suggested == .A)
        let none = try #require(halves(a: (2, 0, 0), b: (2, 0, 0), spotsLeft: 0, players: nil))
        #expect(none.suggested == nil)
    }

    @Test("an odd game's last place goes to either half: one line, not one per half")
    func eitherHalf() throws {
        // A game of 5 with 2 on each half.
        let game = try #require(halves(a: (2, 1, 1), b: (2, 1, 1), spotsLeft: 1, players: nil))
        #expect(game.either)
        #expect(game.freeShown(.A) == nil)
        let even = try #require(halves(a: (2, 1, 1), b: (1, 2, 2), spotsLeft: 3, players: nil))
        #expect(!even.either && even.freeShown(.B) == 2)
    }

    // ─── The court ───────────────────────────────────────────────────

    @Test("the court draws each player on their own half")
    func courtHalves() throws {
        let ivan = player("Иван", .B, id: nil, booker: true)
        let me = player("Вие", .A, id: "p1", you: true)
        let game = try #require(halves(a: (1, 1, 1), b: (1, 1, 1), spotsLeft: 2, players: [ivan, me]))
        let seats = GameSeats(halves: game, capacity: 4)
        #expect(seats.left == [.you, .open])
        #expect(seats.right == [.organiser(isYou: false), .open])
        #expect(seats.halves == game)
    }

    @Test("to a browser the court shows each half's count, and the places not offered")
    func courtCounts() throws {
        let game = try #require(halves(a: (2, 0, 0), b: (1, 1, 1), spotsLeft: 1, players: nil))
        let seats = GameSeats(halves: game, capacity: 6)
        #expect(seats.left == [.taken, .taken, .closed])
        #expect(seats.right == [.taken, .open, .closed])
    }

    @Test("a big team game draws six a half and counts the rest")
    func courtLarge() throws {
        let game = try #require(halves(a: (4, 7, 7), b: (3, 8, 8), spotsLeft: 15, players: nil))
        let seats = GameSeats(halves: game, capacity: 22)
        #expect(seats.left.count == 6 && seats.right.count == 6)
        #expect(seats.hidden == 10)
    }
}

// Shaped as projectZ#800's `toOpenGameDto` writes them (open-play-sides.test.ts).
private let SIDED_GAME = #"{"data":{"id":"g","sport":"PADEL","resourceType":"COURT","courtName":"Court 1","isIndoor":false,"venue":{"id":"v","slug":"venue","name":"Venue","city":"Sofia","cityKey":null,"cityNames":{"bg":"София","en":"Sofia"},"logoUrl":null},"courtPrice":{"totalCents":2400,"currency":"EUR"},"players":[{"firstName":"Иван","avatarUrl":null,"level":null,"isBooker":true,"isYou":false,"side":"A","participantId":null},{"firstName":"Вие","avatarUrl":null,"level":4.5,"isBooker":false,"isYou":true,"side":"A","participantId":"p1"},{"firstName":"Петър","avatarUrl":"/media/p.webp","level":3,"isBooker":false,"isYou":false,"side":"B","participantId":"p2"}],"sides":{"A":{"taken":2,"free":0,"open":0},"B":{"taken":1,"free":1,"open":1}},"startTs":"2026-12-28T17:00:00.000Z","endTs":"2026-12-28T18:30:00.000Z","timezone":"Europe/Sofia","cutoffAt":"2026-12-27T17:00:00.000Z","capacity":4,"playersCount":3,"spotsLeft":1,"open":true,"levelMin":null,"levelMax":null,"note":null,"booker":{"firstName":"Иван","avatarUrl":null},"viewer":{"isBooker":false,"isPlaying":true,"bookingId":"b","request":{"id":"r","status":"ACCEPTED"},"levelFits":null},"playersUntil":"2026-12-28T16:00:00.000Z"}}"#
private let SINGLES = #"{"data":{"id":"g","sport":"TENNIS","resourceType":"COURT","courtName":"Court 2","isIndoor":false,"venue":{"id":"v","slug":"venue","name":"Venue","city":"Sofia","cityKey":null,"cityNames":{"bg":"София","en":"Sofia"},"logoUrl":null},"courtPrice":{"totalCents":2000,"currency":"EUR"},"players":[{"firstName":"Иван","avatarUrl":null,"level":null,"isBooker":true,"isYou":false,"side":null,"participantId":null},{"firstName":"Мария","avatarUrl":null,"level":null,"isBooker":false,"isYou":true,"side":null,"participantId":"p1"}],"sides":null,"startTs":"2026-12-28T17:00:00.000Z","endTs":"2026-12-28T18:00:00.000Z","timezone":"Europe/Sofia","cutoffAt":"2026-12-27T17:00:00.000Z","capacity":4,"playersCount":2,"spotsLeft":0,"open":false,"levelMin":null,"levelMax":null,"note":null,"booker":{"firstName":"Иван","avatarUrl":null},"viewer":{"isBooker":false,"isPlaying":true,"bookingId":"b","request":null,"levelFits":null}}}"#
private let OLD_SERVER = #"{"data":{"id":"g","sport":"PADEL","resourceType":"COURT","courtName":"Court 1","isIndoor":false,"venue":{"id":"v","slug":"venue","name":"Venue","city":"Sofia","cityKey":null,"cityNames":{"bg":"София","en":"Sofia"},"logoUrl":null},"courtPrice":{"totalCents":2400,"currency":"EUR"},"players":[{"firstName":"Иван","avatarUrl":null,"level":null,"isBooker":true,"isYou":false}],"startTs":"2026-12-28T17:00:00.000Z","endTs":"2026-12-28T18:30:00.000Z","timezone":"Europe/Sofia","cutoffAt":"2026-12-27T17:00:00.000Z","capacity":4,"playersCount":1,"spotsLeft":3,"open":true,"levelMin":null,"levelMax":null,"note":null,"booker":{"firstName":"Иван","avatarUrl":null},"viewer":{"isBooker":false,"isPlaying":false,"bookingId":null,"request":{"id":"r","status":"PENDING"},"levelFits":null}}}"#
