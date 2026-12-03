import Foundation
import PlayerzAPI

/// The words and symbols «Тренировка» puts on a drill. The server sends
/// keys (`easy`, `wall`); the app words them.
enum DrillText {
    static func level(_ level: Components.Schemas.DrillLevel) -> String {
        localized(key: "training.level.\(level.rawValue)")
    }

    /// A gauge that fills with the level.
    static func levelSymbol(_ level: Components.Schemas.DrillLevel) -> String {
        switch level {
        case .easy: "gauge.with.dots.needle.33percent"
        case .medium: "gauge.with.dots.needle.50percent"
        case .hard: "gauge.with.dots.needle.67percent"
        }
    }

    /// «8 мин».
    static func minutes(_ minutes: Int) -> String {
        String(localized: "training.minutes \(minutes)")
    }

    /// «8 минути», for VoiceOver.
    static func minutesSpoken(_ minutes: Int) -> String {
        String(localized: "training.minutes.spoken \(minutes)")
    }

    /// A known item's word (`Drills.shownEquipment` leaves the others out).
    static func equipment(_ item: String) -> String {
        localized(key: "training.equipment.\(item)")
    }

    static func equipmentSymbol(_ item: String, sport: String) -> String {
        switch item {
        case "ball":
            switch sport {
            case "TENNIS": "tennisball"
            case "FOOTBALL", "FOOTBALL5": "soccerball"
            case "BASKETBALL": "basketball"
            case "VOLLEYBALL", "BEACH_VOLLEYBALL": "volleyball"
            default: "circle.fill"
            }
        case "cones": "cone.fill"
        case "wall": "rectangle.split.3x3"
        case "goal": "door.garage.closed"
        case "racket": "tennis.racket"
        case "balls": "circle.grid.2x2.fill"
        case "target": "target"
        case "ladder": "stairs"
        case "hurdles": "figure.track.and.field"
        case "net": "square.grid.3x3"
        default: "circle"
        }
    }

    static var partner: String { String(localized: "training.partner") }

    /// «8 мин · лесно»: a card's line under the title.
    static func meta(_ drill: Components.Schemas.Drill) -> String {
        "\(minutes(drill.minutes)) · \(level(drill.level))"
    }

    /// What VoiceOver reads after a card's title: «лесно, 8 минути, с партньор».
    static func spoken(_ drill: Components.Schemas.Drill) -> String {
        [level(drill.level), minutesSpoken(drill.minutes), drill.partner ? partner : nil]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    /// «Нужно ти е: топка и стена», nil with nothing known to need.
    static func needs(_ drill: Components.Schemas.Drill) -> String? {
        let items = Drills.shownEquipment(drill.equipment).map(equipment)
        guard !items.isEmpty else { return nil }
        return String(localized: "training.needs \(items.formatted(.list(type: .and)))")
    }

    /// The facts under a drill's animation as one sentence: «лесно,
    /// 8 минути. Нужно ти е: топка и стена».
    static func facts(_ drill: Components.Schemas.Drill) -> String {
        [spoken(drill), needs(drill)].compactMap { $0 }.joined(separator: ". ")
    }

    /// «Анимация: Пасове към стена».
    static func animation(_ title: String) -> String {
        String(localized: "training.animation \(title)")
    }

    /// The word with its first letter in capitals, for a chip: «Лесно».
    static func chip(_ word: String) -> String {
        guard let first = word.first else { return word }
        let locale = AppLanguageChoice.chosen.withLock { $0.locale }
        return String(first).uppercased(with: locale) + word.dropFirst()
    }
}
