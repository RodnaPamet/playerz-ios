import Foundation
import Observation
import PlayerzAPI

/// What «Добави в играта» knows: the circle, the co-players, a search, and
/// what happened to each person picked here.
@MainActor
@Observable
final class AddToGameModel {
    struct Person: Identifiable, Equatable {
        let userId: String
        let name: String?
        let avatarUrl: String?
        var id: String { userId }
    }

    enum Outcome: Equatable { case added, invited }

    private(set) var circle: [Person] = []
    private(set) var recent: [Person] = []
    private(set) var results: [Person] = []
    private(set) var loaded = false
    private(set) var searched = false
    private(set) var searchFailed = false
    private(set) var outcomes: [String: Outcome] = [:]
    /// The person a write is running for.
    private(set) var working: String?
    /// Told about everybody added to the booking here (not invited).
    var onAdded: ((String) -> Void)?
    var problem: String?

    /// Places filled here: each takes one, added or held for an invitation.
    var placed: Int { outcomes.count }

    /// Whether `userId` goes on at once: in the circle, or played with.
    func knows(_ userId: String) -> Bool {
        circle.contains { $0.userId == userId } || recent.contains { $0.userId == userId }
    }

    func load(bookingId: String, _ session: SessionModel) async {
        guard let client = await session.client() else { return }
        async let circleRead = try? client.getMyCircle().ok.body.json.data
        async let recentRead = try? client.listBookingCoPlayers(path: .init(id: bookingId)).ok.body.json.data
        circle = (await circleRead)?.members.map { Person(userId: $0.userId, name: $0.name, avatarUrl: $0.avatarUrl) } ?? []
        recent = (await recentRead)?.map { Person(userId: $0.userId, name: $0.name, avatarUrl: $0.avatarUrl) } ?? []
        loaded = true
    }

    func search(_ query: String, _ session: SessionModel) async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else {
            results = []
            searched = false
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled, let client = await session.client() else { return }
        do {
            results = try await client.searchPlayers(query: .init(q: q)).ok.body.json.data
                .map { Person(userId: $0.userId, name: $0.name, avatarUrl: $0.avatarUrl) }
            searchFailed = false
        } catch {
            if !Task.isCancelled { searchFailed = true }
        }
        searched = true
    }

    /// Adds a person the host knows; invites anybody else.
    func place(_ person: Person, bookingId: String, _ session: SessionModel) async {
        guard outcomes[person.userId] == nil, let client = await session.client() else { return }
        working = person.userId
        problem = nil
        defer { working = nil }
        do {
            if knows(person.userId) {
                let response = try await client.addBookingParticipant(
                    path: .init(id: bookingId),
                    body: .json(.init(userId: person.userId))
                )
                switch response {
                case .ok, .created:
                    outcomes[person.userId] = .added
                    onAdded?(person.userId)
                default: problem = BookingPlayerText.error(apiErrorCode(response))
                }
            } else {
                let response = try await client.inviteToGame(
                    path: .init(id: bookingId),
                    body: .json(.init(userId: person.userId))
                )
                if case let .ok(ok) = response {
                    let sent = try ok.body.json.data
                    outcomes[person.userId] = sent.state == "ON_BOOKING" ? .added : .invited
                    if sent.state == "ON_BOOKING" { onAdded?(person.userId) }
                } else {
                    problem = InvitationText.error(apiErrorCode(response))
                }
            }
        } catch {
            problem = InvitationText.error(nil)
        }
    }
}
