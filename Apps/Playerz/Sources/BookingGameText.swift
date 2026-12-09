import Foundation

/// «Търсене на играчи» in the booker's words.
enum BookingGameText {
    /// Why the booker cannot look for players now (`BookingGame.closedReason`,
    /// owner 2026-12-09): said on the page rather than an empty form. A reason
    /// a newer server adds reads as the deadline's sentence's neutral sibling.
    static func closed(_ reason: String?, until: String) -> String {
        switch reason {
        case "DEADLINE_PASSED": String(localized: "bookingGame.closed.deadline \(until)")
        case "FULL": String(localized: "bookingGame.closed.full")
        case "NOT_CONFIRMED": String(localized: "bookingGame.closed.notConfirmed")
        case "LESSON": String(localized: "bookingGame.closed.lesson")
        default: String(localized: "bookingGame.closed.other")
        }
    }
}
