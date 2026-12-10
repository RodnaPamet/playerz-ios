import Foundation

/// The lineup's refusals in the person's words (projectZ#750).
enum LineupText {
    static func error(_ code: String?) -> String {
        switch code {
        case "LINEUP_FORMAT_TOO_LARGE": String(localized: "lineup.error.tooLarge")
        case "LINEUP_SLOT_UNAVAILABLE": String(localized: "lineup.error.slotTaken")
        case "PLAYER_NOT_FOUND": String(localized: "lineup.error.notOnBooking")
        case "BOOKING_PLAYERS_CLOSED": String(localized: "lineup.error.closed")
        case "LINEUP_NO_CHAT": String(localized: "lineup.error.noChat")
        case "LINEUP_NOT_SET": String(localized: "lineup.error.notSet")
        case "TEAM_NOT_FOUND": String(localized: "teams.error.gone")
        case "PHONE_REQUIRED": String(localized: "phone.required.title")
        case .some: String(localized: "invitations.error.other")
        case .none: String(localized: "circle.error.NETWORK")
        }
    }
}
