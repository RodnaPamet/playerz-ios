import Foundation
import PlayerzAPI

/// The five circle calls, each answering where the two now stand or the
/// refusal in the person's words. Shared by «Кръг» and the player card.
enum CircleCalls {
    static func ask(_ userId: String, _ session: SessionModel) async -> Result<CircleState, CircleFailure> {
        await call(session) { client in
            let response = try await client.requestCircle(body: .json(.init(userId: userId)))
            if case let .ok(ok) = response { return .success(CircleState(try ok.body.json.data)) }
            return .failure(refusal(response))
        }
    }

    static func accept(_ requestId: String, _ session: SessionModel) async -> Result<CircleState, CircleFailure> {
        await call(session) { client in
            let response = try await client.acceptCircleRequest(path: .init(id: requestId))
            if case .ok = response { return .success(.member) }
            return .failure(refusal(response))
        }
    }

    static func end(_ requestId: String, _ session: SessionModel) async -> Result<CircleState, CircleFailure> {
        await call(session) { client in
            let response = try await client.endCircleRequest(path: .init(id: requestId))
            if case .ok = response { return .success(.none) }
            return .failure(refusal(response))
        }
    }

    static func remove(_ userId: String, _ session: SessionModel) async -> Result<CircleState, CircleFailure> {
        await call(session) { client in
            let response = try await client.removeCircleMember(path: .init(userId: userId))
            if case .ok = response { return .success(.none) }
            return .failure(refusal(response))
        }
    }

    private static func call(
        _ session: SessionModel,
        _ body: (Client) async throws -> Result<CircleState, CircleFailure>
    ) async -> Result<CircleState, CircleFailure> {
        guard let client = await session.client() else { return .failure(.init(text: CircleText.error(nil))) }
        do {
            return try await body(client)
        } catch {
            return .failure(.init(text: CircleText.error(nil)))
        }
    }

    private static func refusal(_ response: Any) -> CircleFailure {
        .init(text: CircleText.error(apiErrorCode(response)))
    }
}
