import PlayerzAPI
import SwiftUI

/// «Начало»: what to do as large tiles, the player's next booking, then the
/// clubs as cards under their cover, narrowed by the chips and «Филтри».
struct VenueListView: View {
    @Bindable var session: SessionModel
    @State private var model = VenueListModel()
    @State private var debugClub: String? = DebugLaunch.club
    @State private var debugVenue: String? = DebugLaunch.venue
    @State private var debugSportPage: String? = DebugLaunch.sportPage
    /// «Треньори» on show: from the header's pill, «Създай», or a DEBUG launch.
    @State private var showingCoaches = DebugLaunch.coaches
    @State private var showingTournaments = false
    /// The clubs on a map instead of the list (owner 2026-11-13).
    @State private var showingMap = DebugLaunch.home == "map"
    /// The slider's value while it moves; read on release.
    @State private var draftRadius: Double?
    /// «Създай игра» in one flow (owner 2026-11-13).
    @State private var showingNewGame = DebugLaunch.home == "newGame"
    @State private var filtering = DebugLaunch.home == "filters"
    /// Changed to start the stack again from the club list.
    @State private var stackID = 0
    @State private var debugCoach: String? = DebugLaunch.coach
    /// «Резервирай корт» asked for the clubs: scroll there once the page is up.
    @State private var clubsWanted = ["clubs", "map", "near"].contains(DebugLaunch.home ?? "")
    /// The soonest upcoming booking; nil with none, or while unread.
    @State private var nextBooking: Components.Schemas.MyBooking?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let clubsAnchor = "clubs"

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Theme.Spacing.l) {
                        HomeActionGrid(modules: session.modules, heroSport: model.filters.sport, run: run)
                        if let nextBooking {
                            NavigationLink {
                                BookingDetailView(bookingId: nextBooking.id, session: session)
                            } label: {
                                HomeNextBookingCard(booking: nextBooking)
                            }
                            .buttonStyle(.brandCard)
                        }
                        clubsHeader
                            .id(Self.clubsAnchor)
                        if let sport = model.filters.sport {
                            SportBanner(
                                sport: sport,
                                title: GameText.sport(sport),
                                subtitle: String(localized: "venues.sportBanner \(PlaceText.plural(PlaceWord.of(sport)))")
                            )
                            SportStoryCard(sport: sport, session: session)
                        }
                        clubs
                        sportsSection
                    }
                    .padding(.horizontal, Theme.Spacing.l)
                    .padding(.bottom, Theme.Spacing.l)
                }
                // DEBUG only (`PLAYERZ_SCROLL_END=1`): open at the end, for a screenshot.
                .defaultScrollAnchor(DebugLaunch.scrollEnd ? .bottom : .top)
                .refreshable {
                    await model.load(session, quiet: true)
                    await loadNextBooking()
                }
                // Not while the clubs are still being read: there is nothing
                // under the title to scroll up yet.
                .onChange(of: clubsWanted && model.phase != .loading, initial: true) { _, ready in
                    guard ready else { return }
                    clubsWanted = false
                    // A turn later: on a stack just rebuilt the rows are not laid out yet.
                    Task {
                        withAnimation(reduceMotion ? nil : .snappy) {
                            proxy.scrollTo(Self.clubsAnchor, anchor: .top)
                        }
                    }
                }
            }
            .navigationDestination(item: $debugClub) { slug in
                ClubView(slug: slug, session: session)
            }
            .navigationDestination(item: $debugVenue) { id in
                VenueDetailView(venueId: id, session: session)
            }
            .navigationDestination(item: $debugSportPage) { sport in
                SportClubsView(sport: sport, session: session)
            }
            .brandPage()
            .navigationDestination(isPresented: $showingCoaches) {
                CoachesView(session: session)
            }
            .navigationDestination(isPresented: $showingNewGame) {
                NewGameView(session: session)
            }
            .navigationDestination(item: $debugCoach) { slug in
                CoachView(slug: slug, session: session)
            }
            // «Турнири» as «Открий» lists them, for the tile here.
            .navigationDestination(isPresented: $showingTournaments) {
                TournamentsList(session: session)
                    .brandPage()
                    .brandHeader(.back(String(localized: "games.tab.tournaments")))
            }
            .navigationDestination(for: TournamentRoute.self) { route in
                TournamentDetailView(id: route.id, session: session)
            }
            // Hidden with the system bar, but still what a pushed screen's back button says.
            .navigationTitle(String(localized: "tab.home"))
            .brandHeader(.wordmark) {
                // «Треньори» (#19), while the coaches module is on.
                if session.modules.coaches {
                    BrandHeaderPill(title: String(localized: "coaches.title"), systemImage: "figure.tennis") {
                        showingCoaches = true
                    }
                }
            } actions: {
                BrandHeaderActions(session: session)
            }
        }
        .id(stackID)
        .task {
            await model.load(session)
            await loadNextBooking()
        }
        // Back on this tab: a court booked or cancelled elsewhere changes the card.
        .onShellTabReturn { await loadNextBooking() }
        // «Създай» asked for the club list or «Треньори»; `initial`, for a
        // request made before this tab was first opened.
        .onChange(of: session.homeRequest, initial: true) { _, request in
            guard let request else { return }
            session.homeRequest = nil
            debugClub = nil
            debugVenue = nil
            debugCoach = nil
            showingTournaments = false
            showingCoaches = request == .coaches && session.modules.coaches
            showingNewGame = request == .newGame
            clubsWanted = request == .clubs
            if case let .sport(sport) = request {
                // The fact of the week's push: the clubs with that sport.
                clubsWanted = true
                Task { await model.apply(VenueFilters(sport: sport), session: session) }
            }
            stackID += 1
        }
        .brandSheet(isPresented: $filtering) {
            VenueFilterSheet(
                filters: model.filters, cities: model.cities, sports: model.sports
            ) { chosen in
                filtering = false
                Task { await model.apply(chosen, session: session) }
            }
        }
    }

    private func run(_ action: HomeActionGrid.Action) {
        switch action {
        case .court: clubsWanted = true
        case .createGame: showingNewGame = true
        case .findGames: session.requestedTab = .games
        case .lesson: showingCoaches = true
        case .tournaments: showingTournaments = true
        }
    }

    private func loadNextBooking() async {
        guard let client = await session.client() else { return }
        // The first of Предстоящи, from the one summary call (projectZ#677).
        guard let summary = try? await client.getMySummary().ok.body.json.data else { return }
        nextBooking = summary.nextBooking
    }

    // MARK: Clubs

    /// «Клубове» and what narrows them. In the page, not pinned under the
    /// header: the tiles above are not clubs, and the chips do not act on them.
    private var clubsHeader: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack {
                Text(String(localized: "venues.title"))
                    .font(Theme.Typography.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Theme.Spacing.s)
                // At the largest text the buttons would cover most of the chip row.
                if typeSize.isAccessibilitySize { mapButton; filterButton }
            }
            BrandChipRow {
                filterChips
            } trailing: {
                if !typeSize.isAccessibilitySize {
                    HStack(spacing: 0) { mapButton; filterButton }
                }
            }
            // The row brings its own side margin; the page has one already.
            .padding(.horizontal, -Theme.Spacing.l)
            if model.mode == .near { radiusSlider }
        }
    }

    /// «Карта» / «Списък»: the same clubs, on a map or as cards.
    private var mapButton: some View {
        Button {
            showingMap.toggle()
        } label: {
            Image(systemName: showingMap ? "list.bullet" : "map")
                .font(.title3.weight(.semibold))
                .foregroundStyle(showingMap ? Theme.Palette.accentText : Color.primary)
                .frame(minWidth: Theme.minTarget, minHeight: Theme.minTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: showingMap ? "venues.list" : "venues.map"))
    }

    /// «В радиус 25 км», 1–100 (owner 2026-11-13): the list follows on release.
    private var radiusSlider: some View {
        let shown = Int((draftRadius ?? Double(model.radiusKm)).rounded())
        return VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(String(localized: "venues.radius \(shown)"))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
            Slider(
                value: Binding(get: { draftRadius ?? Double(model.radiusKm) }, set: { draftRadius = $0 }),
                in: 1...100,
                step: 1
            ) {
                Text(String(localized: "venues.radius \(shown)"))
            } minimumValueLabel: {
                Text(verbatim: "1")
            } maximumValueLabel: {
                Text(verbatim: "100")
            } onEditingChanged: { editing in
                guard !editing, let km = draftRadius else { return }
                Task {
                    await model.setRadius(Int(km.rounded()), session: session)
                    draftRadius = nil
                }
            }
            .tint(Theme.Palette.accentText)
            .accessibilityValue(String(localized: "venues.radius \(shown)"))
        }
    }

    private var filterButton: some View {
        BrandFilterButton(label: String(localized: "venues.filters"), count: model.activeFilterCount) {
            filtering = true
        }
    }

    @ViewBuilder private var filterChips: some View {
        BrandChip(
            String(localized: "venues.all"),
            isSelected: model.mode == .all && model.activeFilterCount == 0
        ) {
            Task { await model.showEverything(session) }
        }
        BrandChip(String(localized: "venues.nearMe"), systemImage: "location", isSelected: model.mode == .near) {
            Task { await model.setMode(.near, session: session) }
        }
        BrandChip(String(localized: "favourites.chip"), systemImage: "heart", isSelected: model.mode == .favourites) {
            Task { await model.setMode(.favourites, session: session) }
        }
        // What is on, by name; the sheet changes it.
        if let city = model.cityName {
            BrandChip(city, systemImage: "mappin", isSelected: true) { filtering = true }
        }
        if let sport = model.filters.sport {
            BrandChip(GameText.sport(sport), isSelected: true) { filtering = true }
        }
        if let indoor = model.filters.indoor {
            BrandChip(
                String(localized: indoor ? "venues.filter.indoor" : "venues.filter.outdoor"),
                isSelected: true
            ) { filtering = true }
        }
    }

    @ViewBuilder private var clubs: some View {
        switch model.phase {
        case .loading:
            ProgressView(String(localized: "common.loading")).frame(maxWidth: .infinity).padding(.vertical, Theme.Spacing.xl)
        case .locating:
            ProgressView(String(localized: "venues.locating")).frame(maxWidth: .infinity).padding(.vertical, Theme.Spacing.xl)
        case .failed:
            BrandEmptyState(systemImage: "wifi.exclamationmark", title: String(localized: "venues.failed")) {
                Button(String(localized: "venues.retry")) {
                    Task { await model.load(session) }
                }
                .buttonStyle(.brandSecondary(fullWidth: false))
            }
            // Under the tiles, in the page's own scroll view.
            .inline()
        case .locationDenied:
            BrandEmptyState(
                systemImage: "location.slash",
                title: String(localized: "venues.nearMe"),
                message: String(localized: "venues.noLocation")
            )
            .inline()
        case .loaded where model.rows.isEmpty:
            BrandEmptyState(
                systemImage: model.mode == .favourites ? "heart" : "figure.tennis",
                title: emptyTitle,
                // What to do, in plain type under the title: as part of the
                // title it was two sentences in the display face.
                message: model.mode == .favourites ? String(localized: "favourites.emptyHint") : nil
            ) {
                // None with these filters: the way back is here, not in a
                // chip row that has scrolled «Всички» out of view.
                if model.mode != .favourites, model.activeFilterCount > 0 {
                    Button(String(localized: "venues.filters.clearAll")) {
                        Task { await model.apply(VenueFilters(), session: session) }
                    }
                    .buttonStyle(.brandSecondary(fullWidth: false))
                }
            }
            .inline()
        case .loaded where showingMap:
            ClubsMapView(rows: model.mapRows) { row in
                NavigationLink {
                    VenueDetailView(venueId: row.id, session: session)
                } label: {
                    VenueCard(row: row, serverURL: session.serverURL)
                }
                .buttonStyle(.brandCard)
            }
            .task(id: "\(model.mode)|\(model.filters)|\(model.rows.count)") { await model.loadMap(session) }
        case .loaded where typeSize.isAccessibilitySize:
            // At the largest text a card is taller than the screen: one under
            // another, as before, rather than sideways.
            ForEach(model.rows) { row in clubCard(row) }
        case .loaded:
            CardCarousel(rows: model.rows) { row in clubCard(row) }
        }
    }

    /// «Спортове» under the clubs (owner 2026-11-13): the way in from the
    /// other end — a sport, then its clubs, then the hour.
    @ViewBuilder private var sportsSection: some View {
        if !model.sports.isEmpty, !showingMap {
            Text(String(localized: "sports.title"))
                .font(Theme.Typography.sectionTitle)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Theme.Spacing.s)
            let items = model.sports.map(SportItem.init)
            if typeSize.isAccessibilitySize {
                ForEach(items) { sportCard($0.id) }
            } else {
                CardCarousel(rows: items) { sportCard($0.id) }
            }
        }
    }

    private func sportCard(_ sport: String) -> some View {
        NavigationLink {
            SportClubsView(sport: sport, session: session)
        } label: {
            SportCard(sport: sport, clubs: model.rows.filter { $0.sports.contains(sport) }.count)
        }
        .buttonStyle(.brandCard)
    }

    /// One club's card: it opens the club; the heart is its own button.
    private func clubCard(_ row: VenueListModel.Row) -> some View {
        NavigationLink {
            VenueDetailView(venueId: row.id, session: session)
        } label: {
            VenueCard(row: row, serverURL: session.serverURL)
        }
        .buttonStyle(.brandCard)
        // Outside the link, so a tap on the heart is not a tap on the card.
        .overlay(alignment: .topTrailing) {
            FavouriteHeart(isOn: model.favouriteIds.contains(row.id)) {
                Task { await model.toggleFavourite(row.id, session: session) }
            }
            .padding(Theme.Spacing.m)
        }
        .onAppear {
            if row.id == model.rows.last?.id { Task { await model.loadMore(session) } }
            // Read ahead, so the club opens at once (owner 2026-11-13).
            Task { await VenueDetailCache.shared.prefetch(session, venueId: row.id) }
        }
    }

    private var emptyTitle: String {
        if model.mode == .favourites { return String(localized: "favourites.empty") }
        if model.activeFilterCount > 0 { return String(localized: "venues.noMatch") }
        return model.mode == .near ? String(localized: "venues.noneNearby \(model.radiusKm)") : String(localized: "venues.empty")
    }
}

/// One club: its cover (the club's photo, or a drawn band while it has none),
/// its initial, its name, where it is, and what is known of it as chips;
/// under them its next free times (projectZ#667), which drop off as they pass.
struct VenueCard: View {
    let row: VenueListModel.Row
    let serverURL: String

    var body: some View {
        // Each minute: a free time that has begun leaves the card.
        TimelineView(.everyMinute) { context in
            card(now: context.date)
        }
    }

    private func card(now: Date) -> some View {
        BrandCoverCard(coverHeight: 132) {
            VenueCover(photo: row.cover, seed: row.id, serverURL: serverURL, sport: row.sports.first)
        } logo: {
            VenueLogoTile(name: row.name, logoURL: row.clubLogoUrl.flatMap { mediaURL($0, serverURL: serverURL) })
        } content: {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(row.name)
                    .font(Theme.Typography.cardTitle)
                    .foregroundStyle(Color.primary)
                    // The whole name: in the lazy stack it was cut to one
                    // line with "…" at the accessibility sizes.
                    .fixedSize(horizontal: false, vertical: true)
                // A separate "·" Text is read as its own fragment by VoiceOver and
                // wraps badly at large sizes. One string instead.
                Label(placeLine, systemImage: "mappin.and.ellipse")
                    .labelStyle(.titleAndIcon)
                    .font(Theme.Typography.cardSubtitle)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                VenueCardTags(price: priceLine, pricePlain: row.fromPriceCents == nil, rating: rating, sports: row.sports)
                    .padding(.top, Theme.Spacing.xs)
                FreeStartChips(starts: row.freeStarts, timezone: row.timezone, now: now)
            }
            .multilineTextAlignment(.leading)
        }
        // One utterance per club. Left alone, VoiceOver reads each chip as a
        // fragment, and a bare "4,5 (12)" says nothing.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(now: now))
    }

    private var rating: (shown: String, spoken: String)? {
        VenueFacts.rating(row.avgRating, count: row.reviewCount)
    }

    private func spoken(now: Date) -> String {
        let free = VenueInfoText.spoken(row.freeStarts, timezone: row.timezone, now: now)
        return ([row.name, placeLine] + [priceLine, rating?.spoken].compactMap { $0 } + VenueFacts.sports(row.sports)
            + [free].compactMap { $0 })
            .joined(separator: ", ")
    }

    private var placeLine: String {
        // Every club so far is in Bulgaria: «София», not «София, BG».
        let place = row.country == "BG" ? row.city : [row.city, row.country].joined(separator: ", ")
        guard let km = row.distanceKm else { return place }
        let distance = String(
            format: String(localized: "venues.distance"),
            km.formatted(.number.precision(.fractionLength(1)))
        )
        return "\(place) · \(distance)"
    }

    /// A null `fromPriceCents` means the club has no bookable court. NOT
    /// zero: the server's DTO comment is explicit that 0 would render as "free".
    private var priceLine: String? {
        guard let cents = row.fromPriceCents else {
            return String(localized: "venues.noPrice")
        }
        return VenueFacts.price(fromCents: cents, currency: row.currency)
    }
}

/// Cards side by side, one a swipe (owner 2026-11-13: "make this club
/// section swipable right and left"), nearly the page's full width between
/// its margins, as the club cards were before, with only a sliver of the
/// next card in view (owner: "peek in just a bit - minimal"), and a dot per
/// card under them: the clubs, the sports.
struct CardCarousel<Item: Identifiable, Card: View>: View where Item.ID == String {
    let rows: [Item]
    @ViewBuilder let card: (Item) -> Card

    @State private var current: String?

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.Spacing.m) {
                    ForEach(rows) { row in
                        card(row)
                            // The width between the page's margins (already
                            // without them), less a sliver of the next card.
                            .containerRelativeFrame(.horizontal) { width, _ in
                                rows.count > 1 ? width - Theme.Spacing.m : width
                            }
                            .id(row.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, Theme.Spacing.l, for: .scrollContent)
            // The page's own side margin is already around this section.
            .padding(.horizontal, -Theme.Spacing.l)

            if rows.count > 1 {
                HStack(spacing: 6) {
                    ForEach(rows.prefix(12)) { row in
                        Circle()
                            .fill(row.id == (current ?? rows.first?.id) ? Theme.Palette.accentText : Theme.Palette.hairline)
                            .frame(width: 7, height: 7)
                    }
                }
                .accessibilityHidden(true)
            }
        }
    }
}

/// A sport in the «Спортове» carousel, in the club card's form (owner
/// 2026-11-14: "both need to be the form of Clubs"): its photo as the
/// cover, its court drawn in the tile, its name, and how many clubs have it.
private struct SportCard: View {
    let sport: String
    /// Among the clubs read so far.
    let clubs: Int

    var body: some View {
        BrandCoverCard(coverHeight: 132) {
            SportBackdrop(sport: sport, scrim: 0.25)
        } logo: {
            SportPitchView(sport: sport)
                .padding(8)
                .background(Theme.Palette.sheetRow)
        } content: {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(GameText.sport(sport))
                    .font(Theme.Typography.cardTitle)
                    .foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Label(
                    String(localized: "sports.card.subtitle \(PlaceText.plural(PlaceWord.of(sport)))"),
                    systemImage: "sportscourt"
                )
                .font(Theme.Typography.cardSubtitle)
                .foregroundStyle(.secondary)
                if clubs > 0 {
                    ChipFlow {
                        VenueFactChip(text: String(localized: "sports.clubCount \(clubs)"))
                    }
                    .padding(.top, Theme.Spacing.xs)
                }
            }
            .multilineTextAlignment(.leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([GameText.sport(sport), clubs > 0 ? String(localized: "sports.clubCount \(clubs)") : nil].compactMap { $0 }.joined(separator: ", "))
    }
}

/// A sport in the «Спортове» carousel.
struct SportItem: Identifiable {
    let id: String
}

