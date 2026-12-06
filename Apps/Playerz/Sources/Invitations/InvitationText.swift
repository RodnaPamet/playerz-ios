import Foundation

/// Invitations to games in the person's words: the refusals, both ways.
enum InvitationText {
    /// A refusal; nil is a lost connection.
    static func error(_ code: String?) -> String {
        switch code {
        case "INVITATION_CLOSED", "INVITATION_NOT_FOUND": String(localized: "invitations.error.closed")
        case "INVITATION_TOO_LATE": String(localized: "invitations.error.tooLate")
        case "BOOKING_FULL": String(localized: "invitations.error.full")
        case "PLAYER_NOT_FOUND": String(localized: "invitations.error.player")
        case "PHONE_REQUIRED": String(localized: "invitations.error.phone")
        case .some: String(localized: "invitations.error.other")
        case .none: String(localized: "circle.error.NETWORK")
        }
    }
}
