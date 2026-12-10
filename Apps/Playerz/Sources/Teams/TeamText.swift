import Foundation

/// Saved teams' refusals in the person's words (projectZ#751).
enum TeamText {
    static func error(_ code: String?) -> String {
        switch code {
        case "TEAM_PLAYER_NOT_IN_CIRCLE": String(localized: "teams.error.notInCircle")
        case "TEAM_LIMIT": String(localized: "teams.error.limit")
        case "TEAM_INVALID": String(localized: "teams.error.invalid")
        case "TEAM_NOT_FOUND": String(localized: "teams.error.gone")
        case .some: String(localized: "invitations.error.other")
        case .none: String(localized: "circle.error.NETWORK")
        }
    }

    /// «8×8 · 6 играчи».
    static func summary(format: Int, players: Int) -> String {
        String(localized: "teams.summary \(format) \(players)")
    }
}
