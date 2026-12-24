#if DEBUG
import PlayerzAPI
import SwiftUI
import UIKit

/// DEBUG only (`PLAYERZ_HARNESS`, DebugLaunch): a screen in a state a real
/// account seldom shows, with made-up data and no server or sign-in, for a
/// screenshot (playerz-ios#54, #55). Not in a release build.
struct DebugHarness: View {
    let what: String

    var body: some View {
        switch what {
        case "home": HarnessHome()
        case "dispute": HarnessDispute()
        case "venueinfo": HarnessVenueInfo()
        case "picture": HarnessPicture()
        case "playerCard": HarnessPlayerCard()
        case "ranking": HarnessRanking()
        case "sides": HarnessSides()
        default: HarnessIdentity()
        }
    }
}

/// The shell on «Начало», signed out: `PLAYERZ_CLUBS` sets the club list.
private struct HarnessHome: View {
    @State private var session = SessionModel()
    @State private var tab: DebugLaunch.Tab = .play

    var body: some View {
        PlayerShell(session: session, tab: $tab)
    }
}

/// A played booking's result, waiting for this side, with «Оспори» open.
private struct HarnessDispute: View {
    @State private var rejecting = true
    @Environment(\.dynamicTypeSize) private var typeSize

    private var note: String {
        guard let note = DebugLaunch.note else { return "" }
        guard note == "long" else { return note }
        return String(repeating: "Резултатът не е верен. ", count: 24)
    }

    var body: some View {
        NavigationStack {
            List {
                Section(String(localized: "myBookings.result.heading")) {
                    Text(verbatim: "6:4, 3:6, 7:5")
                    Button(String(localized: "myBookings.result.confirm")) {}
                    Button(String(localized: "myBookings.result.reject"), role: .destructive) {
                        rejecting = true
                    }
                    .brandSheet(isPresented: $rejecting, detents: RejectResultSheet.detents(for: typeSize)) {
                        RejectResultSheet(note: note) { _ in rejecting = false }
                    }
                }
            }
            .brandPage()
            .navigationTitle(Text(verbatim: "Демо клуб"))
            .brandHeader(.back("Демо клуб"))
        }
    }
}

/// A club's card with its free times, then the venue page's «Работно време»
/// and «Удобства» (projectZ#667), one unknown amenity among them left out.
private struct HarnessVenueInfo: View {
    private static let zone = "Europe/Sofia"

    /// The next two half hours from now, and tomorrow 08:00, at the venue.
    private static var starts: [Date] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        let now = Date()
        let half = (now.timeIntervalSince1970 / 1800).rounded(.up) * 1800
        let first = Date(timeIntervalSince1970: half + 1800)
        let tomorrow = calendar.date(
            bySettingHour: 8, minute: 0, second: 0,
            of: calendar.date(byAdding: .day, value: 1, to: now) ?? now
        ) ?? now
        return [first, first.addingTimeInterval(1800), tomorrow]
    }

    private var row: VenueListModel.Row {
        VenueListModel.Row(
            id: "harness", name: "Демо клуб", city: "София", country: "BG",
            fromPriceCents: 2400, currency: "EUR", distanceKm: nil,
            sports: ["TENNIS", "PADEL"], avgRating: 4.6, reviewCount: 18,
            cover: nil, clubLogoUrl: nil, lat: 42.69, lng: 23.32,
            freeStarts: Self.starts, timezone: Self.zone
        )
    }

    private var hours: [Components.Schemas.VenueOpeningDay] {
        (1...5).map { .init(dayOfWeek: $0, open: "08:00", close: "22:00") }
            + [.init(dayOfWeek: 6, open: "09:00", close: "24:00")]
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    Section {
                        VenueCard(row: row, serverURL: "https://playerz.test")
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    Group {
                        VenueHoursSection(days: VenueWeek.days(hours, timezone: Self.zone)).id("hours")
                        VenueAmenitiesSection(codes: ["SHOWERS", "SAUNA", "PARKING", "FLOODLIGHTS", "CAFE", "ACCESSIBLE"])
                    }
                    .brandListRow()
                    Color.clear.frame(height: 1).listRowBackground(Color.clear).id("end")
                }
                // `PLAYERZ_SCROLL_END=1` opens at the end, `PLAYERZ_VENUE_AT=hours` at the week.
                .task {
                    guard DebugLaunch.scrollEnd || DebugLaunch.venueAt != nil else { return }
                    try? await Task.sleep(for: .milliseconds(300))
                    if let at = DebugLaunch.venueAt { proxy.scrollTo(at, anchor: .top) } else { proxy.scrollTo("end", anchor: .bottom) }
                }
            }
            .brandPage()
            .navigationTitle(Text(verbatim: "Демо клуб"))
            .brandHeader(.back("Демо клуб"))
        }
    }
}

/// The card at the top of «Настройки» with a level for every sport, the
/// longest names among them, one provisional.
private struct HarnessIdentity: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    ProfileIdentityCard(
                        name: "Иван Петров",
                        email: "ivan-iosdemo@playerz.test",
                        avatarURL: nil,
                        levels: [
                            GameText.sport("PADEL") + " · " + RatingText.level(4, provisional: false),
                            GameText.sport("BEACH_VOLLEYBALL") + " · " + RatingText.level(3.5, provisional: true),
                            GameText.sport("TABLE_TENNIS") + " · " + RatingText.level(5.25, provisional: true),
                        ]
                    )
                    ProfileHubTiles(tiles: [
                        .init(id: "games", title: String(localized: "tab.games"), systemImage: "figure.tennis", count: 2, calm: true) {},
                        .init(id: "bookings", title: String(localized: "tab.bookings"), systemImage: "calendar", count: 1, calm: true) {},
                    ])
                }
                .padding(.horizontal, Theme.Spacing.l)
                .padding(.bottom, Theme.Spacing.l)
            }
            .defaultScrollAnchor(DebugLaunch.scrollEnd ? .bottom : .top)
            .brandPage()
            .navigationTitle(String(localized: "profile.settings"))
            .brandHeader(.back(String(localized: "profile.settings")))
        }
    }
}

/// The card at the top of «Настройки» with its picture as the button that
/// changes it (projectZ#668), in the state `PLAYERZ_PICTURE` names: `none`
/// (the initials), `set`, `uploading`, `refused`, `menu` (the choice open),
/// `remove` (asked before removing). Nothing is sent.
private struct HarnessPicture: View {
    @State private var session = SessionModel()
    @State private var model = ProfilePictureModel()

    private var state: String { DebugLaunch.picture ?? "set" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        ProfileIdentityCard(
                            name: "Иван Петров",
                            email: "ivan-iosdemo@playerz.test",
                            levels: [GameText.sport("PADEL") + " · " + RatingText.level(4, provisional: false)]
                        ) {
                            ProfilePictureButton(
                                name: "Иван Петров", avatarUrl: nil, url: nil,
                                model: model, session: session
                            ) { _ in }
                        }
                        ProfilePictureLine(model: model)
                    }
                    ProfileHubTiles(tiles: [
                        .init(id: "games", title: String(localized: "tab.games"), systemImage: "figure.tennis", count: 2, calm: true) {},
                        .init(id: "bookings", title: String(localized: "tab.bookings"), systemImage: "calendar", count: 1, calm: true) {},
                    ])
                }
                .padding(.horizontal, Theme.Spacing.l)
                .padding(.bottom, Theme.Spacing.l)
            }
            .brandPage()
            .navigationTitle(String(localized: "profile.settings"))
            .brandHeader(.back(String(localized: "profile.settings")))
        }
        .task {
            switch state {
            case "none": model.show(nil, busy: false, line: nil)
            case "uploading": model.show(Self.photo, busy: true, line: (String(localized: "profile.picture.uploading"), false))
            case "refused": model.show(nil, busy: false, line: (ProfilePictureModel.text(.unreadable), true))
            default: model.show(Self.photo, busy: false, line: nil)
            }
        }
    }

    /// A made-up photo: a court-green square with a player on it.
    static let photo: UIImage = {
        let side = 256.0
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let colors = [UIColor(red: 0.16, green: 0.45, blue: 0.33, alpha: 1).cgColor,
                          UIColor(red: 0.55, green: 0.78, blue: 0.42, alpha: 1).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                context.cgContext.drawLinearGradient(
                    gradient, start: .zero, end: CGPoint(x: side, y: side), options: []
                )
            }
            let symbol = UIImage(systemName: "figure.tennis", withConfiguration: UIImage.SymbolConfiguration(pointSize: 150, weight: .bold))?
                .withTintColor(.white, renderingMode: .alwaysOriginal)
            symbol?.draw(in: CGRect(x: 48, y: 40, width: 160, height: 176))
        }
    }()
}

/// A player's card with a picture, and the band's menu that reports it
/// (projectZ#668); `PLAYERZ_OPEN=report` opens the report sheet. Nothing is sent.
private struct HarnessPlayerCard: View {
    @State private var session = SessionModel()

    var body: some View {
        NavigationStack {
            PlayerCardView(
                preview: .init(
                    userId: "u-harness",
                    name: "Мария Георгиева",
                    avatarUrl: "/media/avatars/u-harness/upload-0.webp",
                    sports: [.init(sport: "PADEL", level: 4, rating: nil), .init(sport: "TENNIS", level: 3, rating: nil)]
                ),
                session: session
            )
        }
    }
}

/// «Прогрес»'s national place in each state (playerz-ios#155): ranked, too
/// few results, a hidden level. `PLAYERZ_OPEN=list` opens the ranking, with
/// a place skipped for a block and the caller's row marked.
private struct HarnessRanking: View {
    @State private var session = SessionModel()
    @State private var listing = DebugLaunch.open == "list"

    private typealias Standing = Components.Schemas.NationalStanding
    private static let states: [Standing] = [
        .init(sport: "TENNIS", position: 12, total: 120, level: 4.3, matchesPlayed: 14, absent: nil),
        .init(sport: "PADEL", position: nil, total: 48, level: 3.9, matchesPlayed: 3, absent: "FEW_RESULTS"),
        .init(sport: "TENNIS", position: nil, total: 120, level: 4.3, matchesPlayed: 9, absent: "HIDDEN"),
    ]

    private static let names: [String] = ["Ана", "Борис", "Цвета", "Димитър", "Елена", "Филип", "Георги", "Мария", "Иван", "Йоана"]

    private var model: NationalRankingModel {
        // The fourth is in a block with the caller: 1, 2, 3, 5…
        let places: [Int] = (1...11).filter { $0 != 4 }
        let rows: [NationalRankingModel.Row] = places.map(Self.row)
        return NationalRankingModel(sport: "TENNIS", rows: rows, total: 120, nextCursor: nil)
    }

    private static func row(_ place: Int) -> NationalRankingModel.Row {
        let name: String? = place == 7 ? nil : names[(place - 1) % names.count]
        let level: Double = 6.4 - Double(place) * 0.2
        return NationalRankingModel.Row(
            position: place,
            userId: "u-\(place)",
            firstName: name,
            avatarUrl: nil,
            level: level,
            matchesPlayed: 30 - place,
            isYou: place == 7
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    ForEach(Array(Self.states.enumerated()), id: \.offset) { _, national in
                        StatsSection(String(localized: "stats.national.title"), systemImage: "flag.fill") {
                            NationalPlaceCard(national: national, openRanking: { listing = true }, openSetting: {})
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.l)
            }
            .brandPage()
            .navigationTitle(String(localized: "profile.title"))
            .brandHeader(.title(String(localized: "profile.title")))
            .navigationDestination(isPresented: $listing) {
                NationalRankingView(model: model, session: session)
            }
        }
    }
}

/// A padel game for four with two halves (projectZ#796), `PLAYERZ_SIDES`
/// choosing who looks: `booker` (both halves full, the menu swaps), `player`
/// (on «Отбор А», with room on «Отбор Б»), `browser` (the counts only),
/// `either` (a game of five, the last place on either half) or `ask` (the
/// ask sheet over the card). Nothing is sent.
private struct HarnessSides: View {
    @State private var session = SessionModel()
    @State private var asking = DebugLaunch.sides == "ask"

    private static func person(_ name: String, _ side: String, id: String?, booker: Bool = false, you: Bool = false) -> String {
        let pid = id.map { "\"\($0)\"" } ?? "null"
        return #"{"firstName":"\#(name)","avatarUrl":null,"level":4,"isBooker":\#(booker),"isYou":\#(you),"side":"\#(side)","participantId":\#(pid)}"#
    }

    private static var game: Components.Schemas.OpenGame {
        let state = DebugLaunch.sides ?? "booker"
        var players: String
        var sides: String
        var viewer: String
        var counts = (capacity: 4, players: 4, spots: 0)
        switch state {
        case "player":
            players = "[" + [person("Иван", "A", id: nil, booker: true), person("Вие", "A", id: "p1", you: true), person("Петър", "B", id: "p2")].joined(separator: ",") + "]"
            sides = #"{"A":{"taken":2,"free":0,"open":0},"B":{"taken":1,"free":1,"open":1}}"#
            viewer = #"{"isBooker":false,"isPlaying":true,"bookingId":"b","request":{"id":"r","status":"ACCEPTED"},"levelFits":null}"#
            counts = (4, 3, 1)
        case "browser", "ask":
            players = "null"
            sides = #"{"A":{"taken":2,"free":0,"open":0},"B":{"taken":1,"free":1,"open":1}}"#
            viewer = #"{"isBooker":false,"isPlaying":false,"bookingId":null,"request":null,"levelFits":null}"#
            counts = (4, 3, 1)
        case "either":
            players = "[" + [person("Иван", "A", id: nil, booker: true, you: true), person("Мария", "A", id: "p1"), person("Петър", "B", id: "p2"), person("Елена", "B", id: "p3")].joined(separator: ",") + "]"
            sides = #"{"A":{"taken":2,"free":1,"open":1},"B":{"taken":2,"free":1,"open":1}}"#
            viewer = #"{"isBooker":true,"isPlaying":true,"bookingId":"b","request":null,"levelFits":null}"#
            counts = (6, 4, 1)
        default:
            players = "[" + [person("Иван", "A", id: nil, booker: true, you: true), person("Мария", "A", id: "p1"), person("Петър", "B", id: "p2"), person("Елена", "B", id: "p3")].joined(separator: ",") + "]"
            sides = #"{"A":{"taken":2,"free":0,"open":0},"B":{"taken":2,"free":0,"open":0}}"#
            viewer = #"{"isBooker":true,"isPlaying":true,"bookingId":"b","request":null,"levelFits":null}"#
        }
        let start = Date().addingTimeInterval(2 * 86_400)
        let iso = { (d: Date) in d.formatted(.iso8601) }
        let json = #"{"id":"g-harness","sport":"PADEL","resourceType":"COURT","courtName":"Корт 1","isIndoor":true,"venue":{"id":"v","slug":"demo","name":"Демо клуб","city":"Sofia","cityKey":null,"cityNames":{"bg":"София","en":"Sofia"},"logoUrl":null},"courtPrice":{"totalCents":3600,"currency":"EUR"},"players":\#(players),"sides":\#(sides),"startTs":"\#(iso(start))","endTs":"\#(iso(start.addingTimeInterval(5400)))","timezone":"Europe/Sofia","cutoffAt":"\#(iso(start.addingTimeInterval(-86_400)))","capacity":\#(counts.capacity),"playersCount":\#(counts.players),"spotsLeft":\#(counts.spots),"open":\#(counts.spots > 0),"levelMin":null,"levelMax":null,"note":null,"booker":{"firstName":"Иван","avatarUrl":null},"viewer":\#(viewer)}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        // Made up here, so a failure is this file's mistake.
        return try! decoder.decode(Components.Schemas.OpenGame.self, from: Data(json.utf8))
    }

    var body: some View {
        let game = Self.game
        NavigationStack {
            if DebugLaunch.sides == "ask" {
                ScrollView {
                    GameCard(game: game, server: session.serverURL, open: {}, join: { asking = true })
                        .padding(Theme.Spacing.l)
                }
                .brandPage()
                .brandSheet(isPresented: $asking, detents: [.large]) {
                    GameAskSheet(game: game, session: session) { _ in asking = false }
                }
            } else {
                GameDetailView(game: game, session: session, changed: {})
            }
        }
    }
}
#endif
