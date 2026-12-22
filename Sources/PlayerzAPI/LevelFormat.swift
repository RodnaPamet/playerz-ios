import Foundation

/// A level on the 1–7 scale, one decimal, as the web shows it: its
/// `Intl.NumberFormat` rounds a half up (5,25 → «5,3»), where Foundation's
/// default rounds it to the even digit («5,2»). One rule for every level the
/// app shows, so a player sees the same number on the phone and the web.
public enum LevelFormat {
    public static func shown(_ level: Double, locale: Locale = .autoupdatingCurrent) -> String {
        level.formatted(
            .number
                .precision(.fractionLength(1))
                .rounded(rule: .toNearestOrAwayFromZero)
                .locale(locale)
        )
    }
}
