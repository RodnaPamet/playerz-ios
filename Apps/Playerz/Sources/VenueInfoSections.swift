import PlayerzAPI
import SwiftUI

/// «Работно време» on a venue's page (projectZ#667): the week Monday first,
/// each day its hours or «Затворено», today at the venue marked in words as
/// well as weight. Nothing at all when the club has not given its hours.
/// Display only: what can be booked is each court's own hours, above.
struct VenueHoursSection: View {
    let days: [VenueWeek.Day]

    var body: some View {
        if !days.isEmpty {
            Section {
                ForEach(days) { VenueHoursRow(day: $0) }
            } header: {
                Text(String(localized: "venue.info.hours"))
            }
        }
    }
}

private struct VenueHoursRow: View {
    let day: VenueWeek.Day
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Side by side while it fits; at the largest sizes the hours go
        // under the day rather than squeezing either.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            Text(name)
                .fontWeight(day.isToday ? .semibold : .regular)
                .foregroundStyle(day.isToday ? Theme.Palette.accentText : Color.primary)
            if !typeSize.isAccessibilitySize { Spacer(minLength: Theme.Spacing.s) }
            Text(hours)
                .monospacedDigit()
                .fontWeight(day.isToday ? .semibold : .regular)
                .foregroundStyle(day.isClosed ? .secondary : .primary)
        }
        // One utterance, the range in words: «Вторник · днес, от 08:00 до
        // 22:00», not «08:00 тире 22:00». Today is said by «днес», so no
        // «избрано»: nothing here can be selected.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    /// «Понеделник», or «Вторник · днес».
    private var name: String {
        let weekday = VenueInfoText.weekday(day.dayOfWeek)
        return day.isToday ? "\(weekday) · \(String(localized: "venue.info.today"))" : weekday
    }

    private var hours: String {
        guard let open = day.open, let close = day.close else { return String(localized: "venue.info.closed") }
        return "\(open) – \(close)"
    }

    /// «Вторник · днес, от 08:00 до 22:00», or «…, Затворено».
    private var spoken: String {
        guard let open = day.open, let close = day.close else { return "\(name), \(String(localized: "venue.info.closed"))" }
        return "\(name), \(String(localized: "venue.info.range.spoken \(open) \(close)"))"
    }
}

/// «Удобства» on a venue's page (projectZ#667): what it has besides its
/// courts, each with its symbol, in the app's known order (the server's
/// `VENUE_AMENITIES` order). A code this build does not know is left out;
/// none known, or none sent, no section.
struct VenueAmenitiesSection: View {
    let codes: [String]?

    var body: some View {
        let shown = VenueAmenities.shown(codes)
        if !shown.isEmpty {
            Section {
                ForEach(shown, id: \.self) { AmenityRow(code: $0) }
            } header: {
                Text(String(localized: "venue.info.amenities"))
            }
        }
    }
}

private struct AmenityRow: View {
    let code: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the largest sizes the symbol goes above the words: beside them it
        // left room for half a word a line («Осветле-ние»).
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.m))
        layout {
            Image(systemName: VenueInfoText.amenitySymbol(code))
                .foregroundStyle(Theme.Palette.accentText)
                .frame(minWidth: typeSize.isAccessibilitySize ? nil : 28)
                .accessibilityHidden(true)
            Text(VenueInfoText.amenity(code))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The free-time chips on a club card (projectZ#667): up to three starts
/// on the venue's clock, «19:00», «утре 08:00». Not buttons: the card is the
/// way into the club, whose hours open on today with tomorrow one tap away.
/// With `nil` (the server did not work them out) nothing shows; with none
/// free today or tomorrow, one plain line says so.
struct FreeStartChips: View {
    let starts: [Date]?
    let timezone: String
    let now: Date

    var body: some View {
        let chips = FreeStarts.chips(starts, timezone: timezone, now: now)
        if !chips.isEmpty {
            ChipFlow {
                ForEach(chips) { chip in
                    Text(VenueInfoText.chip(chip))
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.Palette.success)
                        .padding(.horizontal, Theme.Spacing.m)
                        .padding(.vertical, 6)
                        .background(Theme.Palette.success.opacity(0.14), in: .capsule)
                }
            }
        } else if starts?.isEmpty == true {
            Text(String(localized: "venues.free.none"))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The words of a venue's hours, amenities and free times.
enum VenueInfoText {
    /// «Понеделник» for 1, in the app's language; 0 is Sunday, as the server counts.
    static func weekday(_ dayOfWeek: Int) -> String {
        let locale = AppLanguageChoice.chosen.withLock { $0.locale }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let symbols = calendar.standaloneWeekdaySymbols
        guard symbols.indices.contains(dayOfWeek) else { return "" }
        // Bulgarian names a weekday in lower case; a row starts with a capital, as on the web.
        return symbols[dayOfWeek].capitalized(with: locale)
    }

    /// «Паркинг» for PARKING. Only for the codes `VenueAmenities.known` keeps.
    static func amenity(_ code: String) -> String {
        localized(key: "venue.amenity.\(code)")
    }

    static func amenitySymbol(_ code: String) -> String {
        switch code {
        case "PARKING": "parkingsign"
        case "CHANGING_ROOMS": "hanger"
        case "SHOWERS": "shower"
        case "LOCKERS": "lock"
        case "FLOODLIGHTS": "lightbulb"
        case "EQUIPMENT_RENTAL": "tennis.racket"
        case "CAFE": "cup.and.saucer"
        case "ACCESSIBLE": "figure.roll"
        default: "checkmark"
        }
    }

    /// «19:00», or «утре 08:00».
    static func chip(_ start: FreeStarts.Start) -> String {
        start.isTomorrow ? String(localized: "venues.free.tomorrow \(start.time)") : start.time
    }

    /// What VoiceOver says of a card's free times: «Свободни часове: 19:00,
    /// 19:30, утре 08:00», the plain line with none, nothing when unknown.
    static func spoken(_ starts: [Date]?, timezone: String, now: Date) -> String? {
        let chips = FreeStarts.chips(starts, timezone: timezone, now: now)
        if !chips.isEmpty {
            return String(localized: "venues.free.spoken \(chips.map(chip).joined(separator: ", "))")
        }
        return starts?.isEmpty == true ? String(localized: "venues.free.none") : nil
    }
}
