import Foundation

/// What a venue has besides its courts (projectZ#667): the codes a club ticks
/// in the club admin, which the app names in its own words.
///
/// The set is open: `VenueAmenity` reaches the client as a `String`
/// (scripts/spec_for_swift.py, `OPEN_ENUMS`), and a code this build has never
/// seen is left out rather than shown raw or failing the page. A test keeps
/// `known` equal to the spec's `x-known-values`.
public enum VenueAmenities {
    public static let known: [String] = [
        "PARKING", "CHANGING_ROOMS", "SHOWERS", "LOCKERS",
        "FLOODLIGHTS", "EQUIPMENT_RENTAL", "CAFE", "ACCESSIBLE",
    ]

    /// The codes to show: known ones only, once each, in the app's known
    /// order (the server's `VENUE_AMENITIES` order). None for `nil`: a server
    /// not yet sending the key (projectZ#667) reads as none ticked.
    public static func shown(_ codes: [String]?) -> [String] {
        let have = Set(codes ?? [])
        return known.filter(have.contains)
    }
}

/// A venue's week as its page lists it (projectZ#667): Monday first, every
/// day, a day the club did not list closed, and today at the VENUE marked.
public enum VenueWeek {
    public struct Day: Equatable, Sendable, Identifiable {
        /// 0 = Sunday … 6 = Saturday, as the server counts.
        public let dayOfWeek: Int
        /// `HH:MM` on the venue's clock; nil when the venue is closed that day.
        public let open: String?
        public let close: String?
        public let isToday: Bool

        public var id: Int { dayOfWeek }
        public var isClosed: Bool { open == nil }
    }

    /// Monday first. 0 = Sunday, as the server and `Calendar` count (less one).
    public static let mondayFirst = [1, 2, 3, 4, 5, 6, 0]

    /// The seven days, or none when the club has not given its hours: an
    /// empty list means "not given", never "closed every day", and so does
    /// `nil`, a server not yet sending the key (projectZ#667).
    public static func days(
        _ hours: [Components.Schemas.VenueOpeningDay]?,
        timezone: String,
        now: Date = Date()
    ) -> [Day] {
        guard let hours, !hours.isEmpty else { return [] }
        var byDay: [Int: Components.Schemas.VenueOpeningDay] = [:]
        // One entry per day; were a day sent twice, the first stands.
        for day in hours where byDay[day.dayOfWeek] == nil { byDay[day.dayOfWeek] = day }
        let today = weekday(now, timezone: timezone)
        return mondayFirst.map { dayOfWeek in
            let given = byDay[dayOfWeek]
            return Day(dayOfWeek: dayOfWeek, open: given?.open, close: given?.close, isToday: dayOfWeek == today)
        }
    }

    /// The day of the week at the venue, 0 = Sunday: the device's own day is
    /// wrong for anybody not on the venue's clock around midnight.
    public static func weekday(_ date: Date, timezone: String) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timezone) ?? TimeZone(identifier: "Europe/Sofia") ?? .gmt
        return calendar.component(.weekday, from: date) - 1
    }
}

/// The free-time chips on a club card (projectZ#667): the next starts the
/// server found, on the venue's clock, «19:00» for today and tomorrow's
/// marked as such.
public enum FreeStarts {
    public struct Start: Equatable, Sendable, Identifiable {
        public let date: Date
        /// «19:00» on the venue's clock, the same in every language.
        public let time: String
        public let isTomorrow: Bool

        public var id: Date { date }
    }

    /// At most `limit`, soonest first. One that has begun is gone (a list read
    /// an hour ago still carries it), and one past tomorrow at the venue is
    /// not shown: the server never sends one, and a card would have no
    /// words for it.
    public static func chips(
        _ starts: [Date]?,
        timezone: String,
        now: Date = Date(),
        limit: Int = 3
    ) -> [Start] {
        guard let starts else { return [] }
        let zone = TimeZone(identifier: timezone) ?? TimeZone(identifier: "Europe/Sofia") ?? .gmt
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let today = calendar.startOfDay(for: now)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
              let after = calendar.date(byAdding: .day, value: 2, to: today)
        else { return [] }

        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = zone
        // Fixed: «19:00» everywhere, not «7:00 PM» on a phone set to 12 hours.
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"

        return Array(
            Set(starts)
                .filter { $0 > now && $0 < after }
                .sorted()
                .prefix(max(0, limit))
                .map { Start(date: $0, time: formatter.string(from: $0), isTomorrow: $0 >= tomorrow) }
        )
    }
}
