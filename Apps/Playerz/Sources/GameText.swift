import Foundation
import PlayerzAPI

/// The words Игри puts on screen (#510), as the web says them (#376).
enum GameText {
    /// A sport in the web's words; one added on the server after this build
    /// shows as the server wrote it (#34).
    static func sport(_ sport: String) -> String {
        let key = "sport.\(sport)"
        let text = localized(key: key)
        return text == key ? sport : text
    }

    /// Under a note: «Остават 12 знака.», or past the limit «12 знака над
    /// лимита.», not «Остават -12 знака.».
    static func noteHint(left: Int) -> String {
        left < 0
            ? String(localized: "games.noteOver \(-left)")
            : String(localized: "games.noteHint \(left)")
    }

    static func status(_ status: Components.Schemas.OpenGameRequestStatus) -> String {
        localized(key: "games.status.\(status.rawValue)")
    }

    /// The level wish, which is a wish and not a rule (#376).
    static func level(min: Int?, max: Int?) -> String {
        switch (min, max) {
        case (nil, nil):
            String(localized: "games.level.any")
        case let (lo?, hi?) where lo == hi:
            String(localized: "games.level.one \(lo)")
        case let (lo?, hi?):
            String(localized: "games.level.range \(lo) \(hi)")
        case let (lo?, nil):
            String(localized: "games.level.from \(lo)")
        case let (nil, hi?):
            String(localized: "games.level.to \(hi)")
        }
    }

    /// «пт, 17 окт., 19:00», on the VENUE's clock: a game at a Sofia club is at
    /// 19:00 for everyone, wherever the phone thinks it is.
    static func when(_ date: Date, timezone: String) -> String {
        date.formatted(
            Date.FormatStyle(timeZone: TimeZone(identifier: timezone) ?? .current)
                .weekday(.abbreviated).day().month(.abbreviated)
                .hour(.twoDigits(amPM: .omitted)).minute()
        )
    }

    /// «съб, 14 ное», the day at the venue.
    static func day(_ date: Date, timezone: String) -> String {
        date.formatted(
            Date.FormatStyle(timeZone: TimeZone(identifier: timezone) ?? .current)
                .weekday(.abbreviated).day().month(.abbreviated)
        )
    }

    /// «18:00 – 19:30», on the venue's clock.
    static func hours(_ start: Date, _ end: Date, timezone: String) -> String {
        let style = Date.FormatStyle(timeZone: TimeZone(identifier: timezone) ?? .current)
            .hour(.twoDigits(amPM: .omitted)).minute()
        return "\(start.formatted(style)) – \(end.formatted(style))"
    }

    /// «90 мин», from the booking's own start and end.
    static func duration(_ start: Date, _ end: Date) -> String {
        String(localized: "games.minutes \(Int((end.timeIntervalSince(start) / 60).rounded()))")
    }

    /// The game as one sentence, for VoiceOver.
    /// «Корт 1 · София · Закрит»: the court, the city, and indoor when it is.
    static func courtLine(_ game: Components.Schemas.OpenGame) -> String {
        var parts = [game.courtName, CityText.shown(game.venue.cityNames)]
        if game.isIndoor { parts.append(String(localized: "games.indoor")) }
        return parts.joined(separator: " · ")
    }

    /// «Корт: 36,00 €»: the booking's total, not a share (owner 2026-11-12).
    static func courtPrice(_ game: Components.Schemas.OpenGame) -> String {
        String(localized: "games.placePrice \(PlaceText.label(sport: game.sport)) \(money(game))")
    }

    /// «36,00 €», the booking's total.
    static func money(_ game: Components.Schemas.OpenGame) -> String {
        (Decimal(game.courtPrice.totalCents) / 100).formatted(
            .currency(code: game.courtPrice.currency).locale(Locale(identifier: "bg_BG"))
        )
    }

    static func spoken(_ game: Components.Schemas.OpenGame, status: Components.Schemas.OpenGameRequestStatus? = nil) -> String {
        var parts = [
            sport(game.sport),
            when(game.startTs, timezone: game.timezone),
            duration(game.startTs, game.endTs),
            "\(game.venue.name), \(courtLine(game))",
            courtPrice(game),
        ]
        if let name = game.booker.firstName, !name.isEmpty {
            parts.append(String(localized: "games.card.organisedBy \(name)"))
        }
        // The others by name, when the server names them to this viewer.
        let others = (game.players ?? []).dropFirst().filter { !$0.isYou }.compactMap(\.firstName).filter { !$0.isEmpty }
        if !others.isEmpty {
            parts.append(String(localized: "games.card.with \(others.formatted(.list(type: .and)))"))
        }
        parts.append(String(localized: "games.card.playersSpoken \(game.playersCount) \(game.capacity)"))
        if game.spotsLeft > 0 { parts.append(String(localized: "games.card.free \(game.spotsLeft)")) }
        // A game with sides (projectZ#796): each half's count, and the viewer's own.
        if let halves = GameHalves(game: game) {
            for half in [halves.a, halves.b] {
                parts.append(String(localized: "games.sides.spoken \(sideName(half.side)) \(half.taken) \(half.limit)"))
            }
            if let mine = halves.mySide { parts.append(youOn(mine)) }
        }
        parts.append(level(min: game.levelMin, max: game.levelMax))
        if game.viewer?.levelFits == true { parts.append(String(localized: "games.levelFits")) }
        if game.viewer?.isBooker == true { parts.append(String(localized: "games.yours")) }
        if let status { parts.append(self.status(status)) }
        return parts.joined(separator: ", ")
    }

    /// A picture's address; a relative one is read from the server it came from.
    static func picture(_ address: String?, server: String) -> URL? {
        guard let address, !address.isEmpty else { return nil }
        return URL(string: address, relativeTo: URL(string: server))?.absoluteURL
    }

    /// A day on the filter's strip: «Днес», «Утре», then «съб, 14 ное».
    static func filterDay(_ day: VenueDay, zone: String = "Europe/Sofia") -> String {
        if day.isToday { return String(localized: "venue.today") }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .current
        if calendar.isDateInTomorrow(day.start) { return String(localized: "games.filter.tomorrow") }
        return self.day(day.start, timezone: zone)
    }

    /// A refusal the server named, in the user's words; the generic line for
    /// anything else.
    static func error(_ code: String?) -> String {
        // The phone step opens over the screen (#11); this says why.
        if code == "PHONE_REQUIRED" { return String(localized: "phone.required.title") }
        let known: Set<String> = [
            "GAME_FULL", "GAME_CLOSED", "GAME_NOT_FOUND", "OPEN_PLAY_CUTOFF_PASSED",
            "ASK_DECLINED", "ALREADY_PLAYING", "PLAYER_ACCOUNT_REQUIRED", "NO_SHOW_BLOCKED",
            "PHONE_REQUIRED", "RATE_LIMITED", "REQUEST_NOT_PENDING", "SPOTS_UNAVAILABLE",
            "NOTE_TOO_LONG",
            // Asking for a half (projectZ#796).
            "SIDE_FULL", "NO_SIDES", "SLOT_OTHER_SIDE",
        ]
        guard let code, known.contains(code) else { return String(localized: "games.error.generic") }
        return localized(key: "games.error.\(code)")
    }

    // ─── The two halves (projectZ#796) ───────────────────────────────

    /// «Отбор А», «Отбор Б».
    static func sideName(_ side: Components.Schemas.GameSide) -> String {
        switch side {
        case .A: String(localized: "games.sides.A")
        case .B: String(localized: "games.sides.B")
        }
    }

    /// «Вие сте в отбор А».
    static func youOn(_ side: Components.Schemas.GameSide) -> String {
        switch side {
        case .A: String(localized: "games.sides.youOnA")
        case .B: String(localized: "games.sides.youOnB")
        }
    }

    /// A half's heading as VoiceOver reads it: its name, its count and its
    /// free places, «Отбор А, 1 от 2, 1 свободно място».
    static func halfSpoken(_ halves: GameHalves, _ side: Components.Schemas.GameSide) -> String {
        let half = halves.half(side)
        let counted = "\(sideName(side)), \(String(localized: "games.players \(half.taken) \(half.limit)"))"
        guard let free = halves.freeShown(side), free > 0 else { return counted }
        return "\(counted), \(String(localized: "games.card.free \(free)"))"
    }

    /// «Премести в отбор Б»: the booker's menu line, and what «Смени
    /// страната» does.
    static func moveTo(_ side: Components.Schemas.GameSide) -> String {
        switch side {
        case .A: String(localized: "games.sides.moveToA")
        case .B: String(localized: "games.sides.moveToB")
        }
    }

    /// The booker's menu line for `action`.
    static func sideAction(_ action: GameHalves.Action) -> String {
        switch action.kind {
        case .move(to: let side): moveTo(side)
        case .full(.A): String(localized: "games.sides.fullA")
        case .full(.B): String(localized: "games.sides.fullB")
        case .swap(let other) where other.isYou: String(localized: "games.sides.swapWithMe")
        case .swap(let other):
            String(localized: "games.sides.swapWith \(other.firstName ?? String(localized: "games.organiserUnknown"))")
        }
    }

    /// A refused move between the halves; what the ask shares comes from `error`.
    static func sideError(_ code: String?) -> String {
        let own: Set<String> = ["NOT_ON_SIDE", "NOT_BOOKER", "PLAYER_NOT_FOUND", "BOOKING_PLAYERS_CLOSED"]
        if let code, own.contains(code) { return localized(key: "games.sides.error.\(code)") }
        // Moves have their own limit, 30 in 10 minutes: not the asks' daily one.
        if code == "RATE_LIMITED" { return String(localized: "games.sides.error.RATE_LIMITED") }
        return error(code)
    }
}
