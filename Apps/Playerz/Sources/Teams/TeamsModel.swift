import Foundation
import Observation
import PlayerzAPI

/// Профил → «Отбори» (projectZ#751, owner 2026-12-10): the teams the person
/// saved, then the ones they play in, and making a new one.
@MainActor
@Observable
final class TeamsModel {
    enum Phase: Equatable { case loading, loaded, failed }

    private(set) var phase: Phase = .loading
    private(set) var items: [Components.Schemas.TeamSummary] = []
    private(set) var busy = false
    var problem: String?

    var mine: [Components.Schemas.TeamSummary] { items.filter(\.mine) }
    var playingIn: [Components.Schemas.TeamSummary] { items.filter { !$0.mine } }

    func load(_ session: SessionModel) async {
        guard let client = await session.client(),
              let list = try? await client.listTeams().ok.body.json.data
        else {
            if phase != .loaded { phase = .failed }
            return
        }
        items = list.items
        phase = .loaded
    }

    /// A new team; its id to open, or nil with `problem` saying why.
    func create(name: String, format: Int, _ session: SessionModel) async -> String? {
        guard let client = await session.client() else { return nil }
        busy = true
        problem = nil
        defer { busy = false }
        do {
            let response = try await client.createTeam(body: .json(.init(
                name: name,
                format: .init(rawValue: format) ?? ._5
            )))
            if case let .created(created) = response {
                let team = try created.body.json.data
                await load(session)
                return team.id
            }
            problem = TeamText.error(apiErrorCode(response))
        } catch {
            problem = TeamText.error(nil)
        }
        return nil
    }
}
