import Foundation
import PlayerzAPI

/// A sport's drills, read once a session per sport and language: they change
/// only with a deploy (the server sends them `public, max-age=3600`).
@MainActor
final class DrillsCache {
    static let shared = DrillsCache()

    struct Read {
        let sport: String
        /// Every sport with drills, in the registry's order: the pill's choices.
        let sports: [String]
        let drills: [TrainingDrill]
    }

    private var reads: [String: Read] = [:]

    private static func key(_ sport: String) -> String {
        "\(sport)|\(AppLanguageChoice.current.rawValue)"
    }

    /// What was read already, without asking the server.
    func kept(_ sport: String) -> Read? {
        reads[Self.key(sport)]
    }

    /// The sport's drills in the app's language; nil when the read failed.
    func read(_ sport: String, session: SessionModel) async -> Read? {
        let language = AppLanguageChoice.current
        let key = Self.key(sport)
        if let read = reads[key] { return read }
        guard let client = await session.client(),
              let answer = try? await client.getSportDrills(
                  path: .init(sport: sport),
                  query: .init(locale: language == .en ? .en : .bg)
              ).ok.body.json.data
        else { return nil }
        let read = Read(
            sport: answer.sport,
            sports: answer.sports,
            drills: answer.drills.map { TrainingDrill(drill: $0, animation: try? DrillMotion.Animation($0.animation)) }
        )
        reads[key] = read
        return read
    }
}
