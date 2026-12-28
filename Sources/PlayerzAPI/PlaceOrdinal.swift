import Foundation

/// A place in digits as an ordinal (projectZ#795): «12-и в България»,
/// "12th in Bulgaria".
///
/// Bulgarian is the web's `src/lib/i18n/bg-ordinal.ts`, ported rule for rule
/// so the phone and the web write the same place. CLDR gives Bulgarian one
/// ordinal category, so Foundation's ordinal style writes «12.»; the ending
/// after the hyphen is what the ordinal word adds to the number: «пет» →
/// «пети» is «5-и», «три» → «трети» is «3-ти», «седем» → «седми» is «7-ми».
/// Masculine, as the owner wrote it: the place of a player.
///
///     ends in 1         първи         -ви    (21-ви, 101-ви)
///     ends in 2         втори         -ри
///     ends in 3, 4      трети         -ти
///     ends in 7, 8      седми, осми   -ми
///     11–19, and the rest of the units and tens   -и   (12-и, 20-и, 110-и)
///     a round hundred   стотен        -тен   (100-тен, 300-тен, 1100-тен)
///     a round thousand  хиляден       -ден
///     a round million   милионен      -ен
public enum PlaceOrdinal {
    /// The ending's key, as the web's `BgOrdinalSuffix`.
    public enum BulgarianSuffix: String, Sendable, CaseIterable {
        case vi, ri, ti, mi, ten, den, en, other

        /// The letters after the hyphen.
        public var letters: String {
            switch self {
            case .vi: "ви"
            case .ri: "ри"
            case .ti: "ти"
            case .mi: "ми"
            case .ten: "тен"
            case .den: "ден"
            case .en: "ен"
            case .other: "и"
            }
        }
    }

    /// `bgOrdinalSuffix(n)`.
    public static func bulgarianSuffix(_ n: Int) -> BulgarianSuffix {
        let whole = n.magnitude
        let lastTwo = whole % 100
        if (11...19).contains(lastTwo) { return .other }
        switch whole % 10 {
        case 1: return .vi
        case 2: return .ri
        case 3, 4: return .ti
        case 7, 8: return .mi
        case 0:
            if whole == 0 || lastTwo != 0 { return .other }
            if whole % 1000 != 0 { return .ten }
            return whole % 1_000_000 != 0 ? .den : .en
        default: return .other
        }
    }

    /// «12-и», with no grouping in the digits, as the web writes `{position}`.
    public static func bulgarian(_ n: Int) -> String {
        "\(n)-\(bulgarianSuffix(n).letters)"
    }

    /// "12th": the web's `selectordinal` (one/two/few/other) for English.
    public static func english(_ n: Int) -> String {
        let whole = n.magnitude
        let ending: String
        switch (whole % 10, whole % 100) {
        case (_, 11...13): ending = "th"
        case (1, _): ending = "st"
        case (2, _): ending = "nd"
        case (3, _): ending = "rd"
        default: ending = "th"
        }
        return "\(n)\(ending)"
    }

    /// The place in `language`: English for `en`, Bulgarian for anything else.
    public static func written(_ n: Int, language: AppLanguage.Code) -> String {
        language == .en ? english(n) : bulgarian(n)
    }
}
