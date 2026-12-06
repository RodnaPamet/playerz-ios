import Foundation

/// The circle's refusals in the person's words.
enum CircleText {
    /// A refusal in the person's words; nil is a lost connection.
    static func error(_ code: String?) -> String {
        switch code {
        case "PLAYER_NOT_FOUND": String(localized: "circle.error.PLAYER_NOT_FOUND")
        case "CIRCLE_FULL": String(localized: "circle.error.CIRCLE_FULL")
        case "CIRCLE_REQUEST_NOT_FOUND": String(localized: "circle.error.CIRCLE_REQUEST_NOT_FOUND")
        default: String(localized: "circle.error.NETWORK")
        }
    }
}
