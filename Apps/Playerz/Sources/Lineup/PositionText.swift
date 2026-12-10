import Foundation

/// A football position's words (projectZ#750): the short mark under a marker
/// and the full name. An unknown code (a newer server's) shows as itself.
enum PositionText {
    static func short(_ code: String) -> String {
        switch code {
        case "GK": String(localized: "position.short.GK")
        case "DEF": String(localized: "position.short.DEF")
        case "MID": String(localized: "position.short.MID")
        case "FWD", "ST": String(localized: "position.short.FWD")
        case "LB": String(localized: "position.short.LB")
        case "CB": String(localized: "position.short.CB")
        case "RB": String(localized: "position.short.RB")
        case "LWB": String(localized: "position.short.LWB")
        case "RWB": String(localized: "position.short.RWB")
        case "DM": String(localized: "position.short.DM")
        case "CM": String(localized: "position.short.CM")
        case "LM": String(localized: "position.short.LM")
        case "RM": String(localized: "position.short.RM")
        case "AM": String(localized: "position.short.AM")
        case "LW": String(localized: "position.short.LW")
        case "RW": String(localized: "position.short.RW")
        default: code
        }
    }

    static func long(_ code: String) -> String {
        switch code {
        case "GK": String(localized: "position.long.GK")
        case "DEF", "LB", "CB", "RB", "LWB", "RWB": String(localized: "position.long.DEF")
        case "MID", "DM", "CM", "LM", "RM", "AM": String(localized: "position.long.MID")
        case "FWD", "ST", "LW", "RW": String(localized: "position.long.FWD")
        default: code
        }
    }
}
