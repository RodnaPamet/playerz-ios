import Foundation
import Observation
import PlayerzAPI

/// One saved team (projectZ#751): its pitch, its bench, and its owner's
/// changes. Every change answers the whole team, which replaces what is shown.
@MainActor
@Observable
final class TeamModel {
    enum Phase: Equatable { case loading, loaded, failed, gone }

    let teamId: String
    private(set) var phase: Phase = .loading
    private(set) var team: Components.Schemas.Team?
    private(set) var busy = false
    var problem: String?
    /// The player being moved: the next tap on a position puts them there.
    var moving: Components.Schemas.TeamPlayer?

    init(teamId: String) {
        self.teamId = teamId
    }

    var bench: [Components.Schemas.TeamPlayer] { team?.players.filter { $0.index == nil } ?? [] }

    func player(_ memberId: String?) -> Components.Schemas.TeamPlayer? {
        guard let memberId else { return nil }
        return team?.players.first { $0.memberId == memberId }
    }

    func load(_ session: SessionModel) async {
        guard let client = await session.client() else {
            if phase != .loaded { phase = .failed }
            return
        }
        do {
            let response = try await client.getTeam(path: .init(id: teamId))
            switch response {
            case let .ok(ok):
                team = try ok.body.json.data
                phase = .loaded
            case .notFound:
                phase = .gone
            default:
                if phase != .loaded { phase = .failed }
            }
        } catch {
            if phase != .loaded { phase = .failed }
        }
    }

    /// The name, size, formation or kit; nil keeps it.
    func update(name: String? = nil, format: Int? = nil, formation: String? = nil, kit: String? = nil, _ session: SessionModel) async {
        await run(session) { client in
            let response = try await client.updateTeam(
                path: .init(id: self.teamId),
                body: .json(.init(
                    name: name,
                    format: format.flatMap { .init(rawValue: $0) },
                    formation: formation,
                    kit: kit
                ))
            )
            if case let .ok(ok) = response { return try ok.body.json.data }
            throw Refusal(code: apiErrorCode(response))
        }
    }

    /// Somebody from the close circle, or a typed name; on `index` if it is free.
    func add(userId: String? = nil, name: String? = nil, index: Int? = nil, _ session: SessionModel) async {
        await run(session) { client in
            let response = try await client.addTeamPlayer(
                path: .init(id: self.teamId),
                body: .json(.init(userId: userId, name: name, index: index))
            )
            if case let .ok(ok) = response { return try ok.body.json.data }
            throw Refusal(code: apiErrorCode(response))
        }
    }

    /// Move (whoever stood there swaps), bench, number (0 takes it off), captain.
    func change(
        _ memberId: String,
        index: Int? = nil,
        bench: Bool? = nil,
        number: Int? = nil,
        captain: Bool? = nil,
        _ session: SessionModel
    ) async {
        await run(session) { client in
            let response = try await client.updateTeamPlayer(
                path: .init(id: self.teamId, memberId: memberId),
                body: .json(.init(index: index, bench: bench, number: number, captain: captain))
            )
            if case let .ok(ok) = response { return try ok.body.json.data }
            throw Refusal(code: apiErrorCode(response))
        }
    }

    func remove(_ memberId: String, _ session: SessionModel) async {
        await run(session) { client in
            let response = try await client.removeTeamPlayer(path: .init(id: self.teamId, memberId: memberId))
            if case let .ok(ok) = response { return try ok.body.json.data }
            throw Refusal(code: apiErrorCode(response))
        }
    }

    /// The owner deletes the team; true when it is gone.
    func delete(_ session: SessionModel) async -> Bool {
        guard let client = await session.client() else { return false }
        busy = true
        defer { busy = false }
        let response = try? await client.deleteTeam(path: .init(id: teamId))
        if case .noContent = response { return true }
        problem = TeamText.error(response.flatMap(apiErrorCode))
        return false
    }

    /// A player leaves the team; true when they are out.
    func leave(_ session: SessionModel) async -> Bool {
        guard let client = await session.client() else { return false }
        busy = true
        defer { busy = false }
        let response = try? await client.leaveTeam(path: .init(id: teamId))
        if case .noContent = response { return true }
        problem = TeamText.error(response.flatMap(apiErrorCode))
        return false
    }

    private struct Refusal: Error { let code: String? }

    private func run(_ session: SessionModel, _ call: (Client) async throws -> Components.Schemas.Team) async {
        guard let client = await session.client() else { return }
        busy = true
        problem = nil
        defer { busy = false }
        do {
            team = try await call(client)
        } catch let refusal as Refusal {
            problem = TeamText.error(refusal.code)
        } catch {
            problem = TeamText.error(nil)
        }
    }
}
