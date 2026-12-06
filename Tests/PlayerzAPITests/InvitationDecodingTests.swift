import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing

@testable import PlayerzAPI

/// Real v1 responses for invitations to a game (projectZ#746,
/// playerz-ios#134), decoded through the generated client.
///
/// Captured from the server's routes on a real database: Георги invites Ива,
/// found by name, to his padel booking; his players list shows her place
/// held; her list shows the invitation; she accepts, and a decline after
/// that is refused.
@Suite("Invitations to a game decode the server's JSON")
struct InvitationDecodingTests {
    private func client(_ replies: [String: (Int, String)]) -> Client {
        Playerz.client(
            baseURL: URL(string: "https://playerz.test/api/v1")!,
            transport: Canned(replies: replies)
        )
    }

    @Test func theHostInvitesAndSeesThePlaceHeld() async throws {
        let sent = try await client(["inviteToGame": (200, SENT)])
            .inviteToGame(path: .init(id: "b"), body: .json(.init(userId: "u"))).ok.body.json.data
        #expect(sent.state == "PENDING")
        #expect(sent.position == 2)
        let standing = try await client(["listBookingParticipants": (200, PARTICIPANTS)])
            .listBookingParticipants(path: .init(id: "b")).ok.body.json.data
        #expect(standing.spotsLeft == 2)
        #expect(standing.invited?.map(\.name) == ["Ива Петрова"])
        #expect(standing.invited?.first?.position == 2)
    }

    @Test func theInvitedPlayerSeesItAndAccepts() async throws {
        let mine = try await client(["listMyGameInvitations": (200, MINE)])
            .listMyGameInvitations().ok.body.json.data
        #expect(mine.count == 1)
        #expect(mine.first?.inviter.name == "Georgi Ivanov")
        #expect(mine.first?.venueName == "Sofia Padel Club")
        #expect(mine.first?.playersCount == 1)
        let accepted = try await client(["acceptGameInvitation": (200, ACCEPTED)])
            .acceptGameInvitation(path: .init(id: "i")).ok.body.json.data
        #expect(accepted.status == "ACCEPTED")
        let response = try await client(["declineGameInvitation": (409, CLOSED)])
            .declineGameInvitation(path: .init(id: "i"))
        guard case let .conflict(refusal) = response else {
            Issue.record("a closed invitation is 409")
            return
        }
        #expect(try refusal.body.json.error.code == "INVITATION_CLOSED")
    }

    @Test func aParticipantSeesNoInvitations() async throws {
        let standing = try await client(["listBookingParticipants": (200, AS_PARTICIPANT)])
            .listBookingParticipants(path: .init(id: "b")).ok.body.json.data
        #expect(standing.invited == nil)
    }
}

private let SENT = #"{"data":{"invitationId":"cmxbx8dgc0002ibizusa2tnau","state":"PENDING","position":2}}"#
private let PARTICIPANTS = #"{"data":{"viewerRole":"BOOKER","capacity":4,"spotsLeft":2,"playersOpen":true,"liveInviteLinks":0,"players":[{"participantId":null,"name":"Georgi Ivanov","avatarUrl":null,"isBooker":true,"isYou":true,"registered":true,"deleted":false}],"invited":[{"invitationId":"cmxbx8dgc0002ibizusa2tnau","name":"Ива Петрова","avatarUrl":null,"position":2,"invitedAt":"2026-12-06T14:12:53.084Z"}]}}"#
private let MINE = #"{"data":[{"invitationId":"cmxbx8dgc0002ibizusa2tnau","bookingId":"cmxbrthdz0002d5izo2e6p2bz","invitedAt":"2026-12-06T14:12:53.084Z","answerBy":"2026-12-07T16:00:00.000Z","inviter":{"name":"Georgi Ivanov","avatarUrl":null},"sport":"PADEL","venueName":"Sofia Padel Club","venueCity":"Sofia","courtName":"Court 1","startTs":"2026-12-08T16:00:00.000Z","endTs":"2026-12-08T17:00:00.000Z","timezone":"Europe/Sofia","capacity":4,"playersCount":1}]}"#
private let ACCEPTED = #"{"data":{"bookingId":"cmxbrthdz0002d5izo2e6p2bz","status":"ACCEPTED"}}"#
private let CLOSED = #"{"error":{"code":"INVITATION_CLOSED","message":"This invitation can no longer be answered.","requestId":"7f999ed8-3383-4a22-ab13-142cad5121f3"}}"#
private let AS_PARTICIPANT = #"{"data":{"viewerRole":"PARTICIPANT","capacity":4,"spotsLeft":2,"playersOpen":true,"liveInviteLinks":null,"players":[{"participantId":null,"name":"Georgi Ivanov","avatarUrl":null,"isBooker":true,"isYou":true,"registered":true,"deleted":false}],"invited":null}}"#
