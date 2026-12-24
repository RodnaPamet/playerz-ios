import PlayerzAPI
import SwiftUI

/// The player's place in the sport's national ranking (playerz-ios#155,
/// projectZ#795), on «Прогрес» under the banner, as the web's
/// `NationalPlace`: «12-и в България · тенис» and of how many, or «Не сте в
/// класирането · тенис» and why: a hidden level, with the way to the switch
/// that shows it, or «Имате 3 от 5 резултата.». The ranking is one tap away.
///
/// An account that does not play (`NOT_PLAYING`: a club's) gets no card at
/// all (`NationalPlaceText.isShown`).
struct NationalPlaceCard: View {
    let national: Components.Schemas.NationalStanding
    let openRanking: () -> Void
    let openSetting: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                if let position = national.position {
                    Text(NationalPlaceText.place(position, sport: national.sport))
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(Theme.Palette.accentText)
                    Text(String(localized: "stats.national.of \(national.total)"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text(String(localized: "stats.national.out \(NationalPlaceText.sportWord(national.sport))"))
                        .font(Theme.Typography.rowTitle)
                    if national.absent == "FEW_RESULTS" {
                        Text(String(localized: "stats.national.few \(national.matchesPlayed) \(NationalPlaceText.minResults)"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // The place and of how many, read as one: «12-и в България · тенис, от 120 играчи».
            .accessibilityElement(children: .combine)

            if national.position == nil, national.absent == "HIDDEN" {
                // To the switch that shows the level («Класиране» in «Настройки»).
                Button(action: openSetting) {
                    Text(String(localized: "stats.national.hidden"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.Palette.accentText)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: Theme.minTarget, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }

            Divider().overlay(Theme.Palette.hairline)

            Button(action: openRanking) {
                HStack {
                    Text(String(localized: "stats.national.open")).font(.subheadline.weight(.semibold))
                    Spacer(minLength: Theme.Spacing.s)
                    // At the accessibility sizes the words need the width:
                    // beside the chevron «класирането» broke inside the word.
                    if !typeSize.isAccessibilitySize {
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                }
                .foregroundStyle(Theme.Palette.accentText)
                .frame(minHeight: Theme.minTarget)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("stats.national.open")
        }
    }
}

/// The words of the national place (playerz-ios#155).
enum NationalPlaceText {
    /// Counted results before a player is ranked (the server's
    /// `NATIONAL_MIN_RESULTS`, owner 2026-12-23: "5 or more").
    static let minResults = 5

    /// The card shows for every answer but an account that does not play:
    /// the owner's «NOT_PLAYING shows nothing».
    static func isShown(_ national: Components.Schemas.NationalStanding) -> Bool {
        national.position != nil || national.absent != "NOT_PLAYING"
    }

    /// «12-и в България · тенис», "12th in Bulgaria · tennis".
    static func place(_ position: Int, sport: String) -> String {
        String(localized: "stats.national.place \(ordinal(position)) \(sportWord(sport))")
    }

    /// «12-и» or "12th", in the app's language (`PlaceOrdinal`, the web's rule).
    static func ordinal(_ position: Int) -> String {
        PlaceOrdinal.written(position, language: AppLanguageChoice.current)
    }

    /// The sport in lower case, as inside the owner's sentence: «тенис».
    static func sportWord(_ sport: String) -> String {
        let locale = AppLanguageChoice.chosen.withLock { $0.locale }
        return GameText.sport(sport).lowercased(with: locale)
    }
}
