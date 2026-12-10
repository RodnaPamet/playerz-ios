import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing

@testable import PlayerzAPI

/// Real v1 responses for saved teams and their chats (projectZ#751), decoded
/// through the generated client. Captured from the server's route handlers on
/// a real database: an 8-a-side team with the owner in goal, two people from
/// the close circle (one the captain, number 4), a typed name on a position
/// and another on the bench, and a message in the team chat.
@Suite("Saved teams decode the server's JSON")
struct TeamsDecodingTests {
    private func client(_ replies: [String: (Int, String)]) -> Client {
        Playerz.client(
            baseURL: URL(string: "https://playerz.test/api/v1")!,
            transport: Canned(replies: replies)
        )
    }

    @Test func aTeamWithItsPositionsAndBench() async throws {
        let team = try await client(["getTeam": (200, TEAM)])
            .getTeam(path: .init(id: "t")).ok.body.json.data
        #expect(team.format == ._8)
        #expect(team.formation == "3-3-1")
        #expect(team.positions.count == 8)
        #expect(team.formations.additionalProperties["11"]?.contains("4-4-2") == true)
        let captain = team.players.first { $0.captain }
        #expect(captain?.number == 4)
        #expect(captain?.code == "CB")
        let bench = team.players.filter { $0.index == nil }
        #expect(bench.count == 1)
        #expect(bench.first?.typed == true)
        #expect(team.positions.first?.memberId == team.players.first { $0.isYou }?.memberId)
        #expect(team.chatId != nil)
    }

    @Test func theListOfTeams() async throws {
        let list = try await client(["listTeams": (200, TEAMS)])
            .listTeams().ok.body.json.data
        #expect(list.items.first?.mine == true)
        #expect(list.items.first?.players == 5)
    }

    /// A lineup the host posted into the game chat (projectZ#750): the message
    /// carries the booking; any other message, none.
    @Test func aMessageCarryingALineup() async throws {
        let chat = try await client(["getMyConversation": (200, SHARED_LINEUP)])
            .getMyConversation(path: .init(id: "c")).ok.body.json.data
        let shared = chat.messages.compactMap(\.lineup)
        #expect(shared.count == 1)
        #expect(shared.first?.bookingId.isEmpty == false)
    }

    @Test func aTeamChatIsItsOwnKind() async throws {
        let chat = try await client(["getMyConversation": (200, TEAM_CHAT)])
            .getMyConversation(path: .init(id: "c")).ok.body.json.data
        #expect(chat.kind == "team")
        guard case .case4(let team) = chat.counterpart else {
            Issue.record("a team chat's counterpart is the team")
            return
        }
        #expect(team.name == "Лъвовете")
        #expect(team.members == 3)
    }
}

private let TEAM = ##"{"data":{"id":"cmxhxpdge0002wzizsfa0ntfl","name":"Лъвовете","format":8,"formation":"3-3-1","formations":{"5":["2-2","1-2-1","2-1-1"],"8":["3-3-1","3-2-2","2-3-2"],"11":["4-4-2","4-3-3","4-2-3-1","3-5-2"]},"kit":"#C8102E","positions":[{"index":0,"code":"GK","x":0.5,"y":0.05,"memberId":"cmxhxpdgo0003wzizxsgwkeid"},{"index":1,"code":"LB","x":0.25,"y":0.16,"memberId":null},{"index":2,"code":"CB","x":0.5,"y":0.16,"memberId":"cmxhxpdia0004wziz5zmsojad"},{"index":3,"code":"RB","x":0.75,"y":0.16,"memberId":null},{"index":4,"code":"LM","x":0.25,"y":0.295,"memberId":null},{"index":5,"code":"CM","x":0.5,"y":0.295,"memberId":"cmxhxpdk20005wzizh1kip1kv"},{"index":6,"code":"RM","x":0.75,"y":0.295,"memberId":null},{"index":7,"code":"ST","x":0.5,"y":0.43,"memberId":"cmxhxpdlj0006wzizaxr16rb4"}],"players":[{"memberId":"cmxhxpdgo0003wzizxsgwkeid","userId":"cmv6zfkwm002q6iiz38wcjrel","name":"Georgi Ivanov","avatarUrl":null,"typed":false,"index":0,"code":"GK","x":0.5,"y":0.05,"number":null,"captain":false,"isYou":true},{"memberId":"cmxhxpdia0004wziz5zmsojad","userId":"cmv71azl3000alhiz973xo7tf","name":"Николай Стоянов","avatarUrl":null,"typed":false,"index":2,"code":"CB","x":0.5,"y":0.16,"number":4,"captain":true,"isYou":false},{"memberId":"cmxhxpdk20005wzizh1kip1kv","userId":"cmv71az8g000gkniz4x67t3ib","name":"Елена Димитрова","avatarUrl":null,"typed":false,"index":5,"code":"CM","x":0.5,"y":0.295,"number":null,"captain":false,"isYou":false},{"memberId":"cmxhxpdlj0006wzizaxr16rb4","userId":null,"name":"Чичо Митко","avatarUrl":null,"typed":true,"index":7,"code":"ST","x":0.5,"y":0.43,"number":null,"captain":false,"isYou":false},{"memberId":"cmxhxpdml0007wzizr7ld2q94","userId":null,"name":"Вальо","avatarUrl":null,"typed":true,"index":null,"code":null,"x":null,"y":null,"number":null,"captain":false,"isYou":false}],"owner":{"userId":"cmv6zfkwm002q6iiz38wcjrel","name":"Georgi Ivanov"},"canEdit":true,"chatId":"ce9pw1lsazo0rjaqw3dkfyzk0"}}"##
private let TEAMS = ##"{"data":{"items":[{"id":"cmxhxpdge0002wzizsfa0ntfl","name":"Лъвовете","format":8,"kit":"#C8102E","players":5,"mine":true,"chatId":"ce9pw1lsazo0rjaqw3dkfyzk0"}]}}"##
private let TEAM_CHAT = ##"{"data":{"id":"ce9pw1lsazo0rjaqw3dkfyzk0","kind":"team","counterpart":{"kind":"team","teamId":"cmxhxpdge0002wzizsfa0ntfl","name":"Лъвовете","kit":"#C8102E","members":3},"state":"active","blockedByMe":false,"canSend":true,"unreadCount":0,"olderCursor":null,"messages":[{"id":"cmxhxqwyl000bwzizdfqy2tdi","mine":true,"fromClub":false,"sender":{"name":"Georgi Ivanov","deleted":false,"clubName":null},"body":"Утре в 19:00 на Терен 1, носете червените фланелки!","deleted":false,"createdAt":"2026-12-10T19:13:55.292Z"}]}}"##
private let SHARED_LINEUP = ##"{"data":{"id":"c91qcbdh7epch38adxk22o0ic","kind":"game","counterpart":{"kind":"game","gameId":"cmxhpc4nv000krniz48kwtbdt","bookingId":"cmxbrthdz0002d5izo2e6p2bz","venueName":"Sofia Padel Club","sport":"FOOTBALL","startTs":"2026-12-11T00:23:00.000Z","endTs":"2026-12-11T01:23:00.000Z","timezone":"Europe/Sofia","members":2},"state":"active","blockedByMe":false,"canSend":true,"unreadCount":0,"olderCursor":null,"messages":[{"id":"cmxhy3qqx000c6zizeyc5elc3","mine":true,"fromClub":false,"sender":{"name":"Georgi Ivanov","deleted":false,"clubName":null},"body":"Съставът за играта, 8×8","deleted":false,"createdAt":"2026-12-10T19:23:53.769Z","lineup":{"bookingId":"cmxbrthdz0002d5izo2e6p2bz","gameId":"cmxhpc4nv000krniz48kwtbdt"}}]}}"##
