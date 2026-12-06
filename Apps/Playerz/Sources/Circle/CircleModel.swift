import Foundation
import Observation
import PlayerzAPI

/// Профил → «Кръг» (#134, owner 2026-12-06): the players the person is
/// connected to, and the requests waiting either way. Every write reads the
/// whole circle again, which replaces what is shown.
@MainActor
@Observable
final class CircleModel {
    enum Phase: Equatable { case loading, loaded, failed }

    private(set) var phase: Phase = .loading
    private(set) var members: [Components.Schemas.CircleMember] = []
    private(set) var incoming: [Components.Schemas.CircleRequest] = []
    private(set) var outgoing: [Components.Schemas.CircleRequest] = []
    /// The player a write is running for: their buttons wait.
    private(set) var busy: String?
    var problem: String?

    var isEmpty: Bool { members.isEmpty && incoming.isEmpty && outgoing.isEmpty }

    func load(_ session: SessionModel) async {
        guard let client = await session.client() else {
            if phase != .loaded { phase = .failed }
            return
        }
        do {
            let circle = try await client.getMyCircle().ok.body.json.data
            members = circle.members
            incoming = circle.incoming
            outgoing = circle.outgoing
            phase = .loaded
        } catch {
            if phase != .loaded { phase = .failed }
        }
    }

    /// Where the person stands with `userId`, from the lists: a search shows
    /// it on every row without asking the server for each.
    func state(of userId: String) -> CircleState {
        if members.contains(where: { $0.userId == userId }) { return .member }
        if let r = outgoing.first(where: { $0.userId == userId }) { return .requested(r.requestId) }
        if let r = incoming.first(where: { $0.userId == userId }) { return .incoming(r.requestId) }
        return .none
    }

    func ask(_ userId: String, _ session: SessionModel) async {
        await run(userId, session) { await CircleCalls.ask(userId, session) }
    }

    func accept(_ request: Components.Schemas.CircleRequest, _ session: SessionModel) async {
        await run(request.userId, session) { await CircleCalls.accept(request.requestId, session) }
    }

    /// Decline a request to the person, or cancel theirs.
    func end(_ request: Components.Schemas.CircleRequest, _ session: SessionModel) async {
        await run(request.userId, session) { await CircleCalls.end(request.requestId, session) }
    }

    func remove(_ userId: String, _ session: SessionModel) async {
        await run(userId, session) { await CircleCalls.remove(userId, session) }
    }

    private func run(
        _ userId: String,
        _ session: SessionModel,
        _ call: () async -> Result<CircleState, CircleFailure>
    ) async {
        busy = userId
        problem = nil
        defer { busy = nil }
        if case let .failure(failure) = await call() { problem = failure.text }
        await load(session)
    }
}
