import Foundation
import Observation
import PlayerzAPI

/// A football booking's lineup, for its page (projectZ#750): whether it is
/// football, the sizes the pitch holds, the lineup once a size is picked, and
/// the host's changes. Every change answers the whole lineup, which replaces
/// what is shown.
@MainActor
@Observable
final class LineupModel {
    private(set) var football = false
    private(set) var formats: [Int] = []
    private(set) var lineup: Components.Schemas.Lineup?
    private(set) var loaded = false
    private(set) var busy = false
    var problem: String?
    /// The player being moved: their next tap on a position puts them there.
    var moving: Components.Schemas.LineupMarker?
    /// After a lineup from a saved team: its people who are not on the booking, to invite.
    private(set) var notOnBooking: [String] = []

    func load(bookingId: String, _ session: SessionModel) async {
        guard let client = await session.client(),
              let state = try? await client.getBookingLineup(path: .init(id: bookingId)).ok.body.json.data
        else {
            loaded = true
            return
        }
        football = state.football
        formats = state.formats
        lineup = state.lineup
        loaded = true
    }

    /// The size, formations and kits; nil keeps what the lineup has.
    func save(
        bookingId: String,
        format: Int,
        formationA: String? = nil,
        formationB: String? = nil,
        kitA: String? = nil,
        kitB: String? = nil,
        _ session: SessionModel
    ) async {
        await run(session) { client in
            let response = try await client.saveBookingLineup(
                path: .init(id: bookingId),
                body: .json(.init(
                    format: .init(rawValue: format) ?? ._5,
                    formationA: formationA ?? self.lineup?.formationA,
                    formationB: formationB ?? self.lineup?.formationB,
                    kitA: kitA ?? self.lineup?.kitA,
                    kitB: kitB ?? self.lineup?.kitB
                ))
            )
            if case let .ok(ok) = response { return try ok.body.json.data }
            throw Refusal(code: apiErrorCode(response))
        }
    }

    /// One position: who stands there, emptied, the number (0 takes it off), the captain.
    func setSlot(
        bookingId: String,
        slotId: String,
        userId: String? = nil,
        free: Bool? = nil,
        number: Int? = nil,
        captain: Bool? = nil,
        _ session: SessionModel
    ) async {
        await run(session) { client in
            let response = try await client.setLineupSlot(
                path: .init(id: bookingId, slotId: slotId),
                body: .json(.init(userId: userId, number: number, captain: captain, free: free))
            )
            if case let .ok(ok) = response { return try ok.body.json.data }
            throw Refusal(code: apiErrorCode(response))
        }
    }

    /// Side A from a saved team (projectZ#757): its size, formation, kit and its
    /// players who are on the booking in their places.
    func fromTeam(bookingId: String, teamId: String, _ session: SessionModel) async {
        notOnBooking = []
        await run(session) { client in
            let response = try await client.lineupFromTeam(
                path: .init(id: bookingId),
                body: .json(.init(teamId: teamId))
            )
            if case let .ok(ok) = response {
                let data = try ok.body.json.data
                self.notOnBooking = data.notOnBooking.compactMap(\.name)
                return data.lineup
            }
            throw Refusal(code: apiErrorCode(response))
        }
    }

    /// Post the lineup into the game chat; the chat's id to open, or nil with `problem` saying why.
    func share(bookingId: String, _ session: SessionModel) async -> String? {
        guard let client = await session.client() else { return nil }
        busy = true
        problem = nil
        defer { busy = false }
        do {
            let response = try await client.shareBookingLineup(path: .init(id: bookingId))
            if case let .created(created) = response { return try created.body.json.data.conversationId }
            problem = LineupText.error(apiErrorCode(response))
        } catch {
            problem = LineupText.error(nil)
        }
        return nil
    }

    private struct Refusal: Error { let code: String? }

    private func run(_ session: SessionModel, _ call: (Client) async throws -> Components.Schemas.Lineup) async {
        guard let client = await session.client() else { return }
        busy = true
        problem = nil
        defer { busy = false }
        do {
            lineup = try await call(client)
        } catch let refusal as Refusal {
            problem = LineupText.error(refusal.code)
        } catch {
            problem = LineupText.error(nil)
        }
    }
}
