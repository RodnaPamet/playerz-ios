import PlayerzAPI
import SwiftUI

/// One game (#510): its court and players, its facts, and what the caller can
/// do about it: ask for a place, take the request back, or leave before the
/// club's cutoff. A game with sides (projectZ#796) lists its two halves, with
/// «Смени страната» and the booker's moves.
struct GameDetailView: View {
    @State private var game: Components.Schemas.OpenGame
    @Bindable var session: SessionModel
    /// The list behind this screen re-reads after a change.
    let changed: () async -> Void

    init(
        game: Components.Schemas.OpenGame,
        session: SessionModel,
        changed: @escaping () async -> Void
    ) {
        _game = State(initialValue: game)
        self.session = session
        self.changed = changed
    }

    @State private var asking = false
    /// A football game's lineup (projectZ#750): its «?» positions are asked for.
    @State private var lineup: Components.Schemas.Lineup?
    /// The «?» tapped: the ask is for that position.
    @State private var askingFor: Components.Schemas.LineupMarker?
    @State private var busy = false
    @State private var problem: String?
    /// A move between the halves the server refused (projectZ#796).
    @State private var sidesProblem: String?

    @ScaledMetric(relativeTo: .body) private var faceSide: CGFloat = 44
    @Environment(\.dynamicTypeSize) private var typeSize

    /// At the accessibility sizes a pinned button would cover half the
    /// screen, so there it follows the court in the scrolling content.
    private var pinsAction: Bool { !typeSize.isAccessibilitySize }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                summary
                if !pinsAction { actionBar }
                SportStoryCard(sport: game.sport, session: session)
                players
                facts
                if let text = game.note, !text.isEmpty {
                    BrandContentCard {
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            Text(String(localized: "games.detail.note"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(text)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.bottom, Theme.Spacing.l)
        }
        .brandPage()
        // The screen the assistant is told about (#122).
        .assistantPage(.game(game.id))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if pinsAction {
                actionBar
                    .padding(.horizontal, Theme.Spacing.l)
                    .padding(.vertical, Theme.Spacing.m)
                    .background(Theme.Palette.page)
                    .overlay(alignment: .top) { divider }
            }
        }
        .navigationTitle(GameText.sport(game.sport))
        .brandHeader(.back(GameText.sport(game.sport)))
        // The bottom of this screen is its own button.
        .floatingTabBarHidden()
        .onChange(of: problem) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
        .onChange(of: sidesProblem) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
        .task(id: game.viewer?.request?.status) { await loadLineup() }
        .brandSheet(isPresented: $asking, detents: [.medium, .large]) {
            GameAskSheet(game: game, slot: askingFor, session: session) { outcome in
                asking = false
                askingFor = nil
                switch outcome {
                case .asked(let fresh):
                    game = fresh
                    problem = nil
                    Task { await changed() }
                case .refused(let text):
                    problem = text
                    Task { await changed() }
                case .cancelled:
                    break
                }
            }
        }
    }

    /// What a tap on a «?» does, while the caller may ask.
    private var askAction: ((Components.Schemas.LineupMarker) -> Void)? {
        guard game.callerMayAsk, !busy else { return nil }
        return { marker in askFor(marker) }
    }

    /// What the court's «+» does, while the caller may ask.
    private var joinAction: (() -> Void)? {
        guard game.callerMayAsk, !busy else { return nil }
        return { asking = true }
    }

    /// A «?» tapped: ask for that position.
    private func askFor(_ marker: Components.Schemas.LineupMarker) {
        guard marker.kind == "OPEN" else { return }
        askingFor = marker
        asking = true
    }

    /// Football only: the lineup, or none (the court then).
    private func loadLineup() async {
        guard game.sport == "FOOTBALL" || game.sport == "FOOTBALL5",
              let client = await session.client(),
              let fresh = try? await client.getGameLineup(path: .init(id: game.id)).ok.body.json.data
        else { return }
        lineup = fresh
    }

    // ─── When, the court, where ───────────────────────────────────────

    private var summary: some View {
        BrandContentCard {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    if game.viewer?.levelFits == true {
                        GameTag(text: String(localized: "games.levelFits"), systemImage: "checkmark.seal.fill")
                    }
                    // The day on the game's sport in its photo (owner
                    // 2026-11-13: "highlight each selected sport page").
                    SportBanner(
                        sport: game.sport,
                        title: GameText.day(game.startTs, timezone: game.timezone),
                        subtitle: "\(GameText.hours(game.startTs, game.endTs, timezone: game.timezone)) · \(GameText.duration(game.startTs, game.endTs))"
                    )
                }
                // One sentence for VoiceOver; the court's «+» is the button below.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(GameText.spoken(game))
                GameLineupOrCourt(
                    game: game,
                    lineup: lineup,
                    session: session,
                    askFor: askAction,
                    join: joinAction
                )
            }
        }
    }

    // ─── Играчи ───────────────────────────────────────────────────────

    private var players: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(String(localized: "games.detail.players"))
                    .font(Theme.Typography.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(String(localized: "games.players \(game.playersCount) \(game.capacity)"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            if let halves = GameHalves(game: game) {
                sides(halves)
            } else {
                plainPlayers
            }
        }
    }

    /// The organiser's row, as every list of players starts.
    private var organiserRow: some View {
        playerRow(
            initial: game.booker.firstName?.first,
            symbol: "person.fill",
            title: game.booker.firstName ?? String(localized: "games.organiserUnknown"),
            subtitle: organiserLine
        )
    }

    private var organiserLine: String {
        game.viewer?.isBooker == true
            ? String(localized: "games.yours")
            : String(localized: "games.detail.organiser")
    }

    /// A game without sides: as it has always been.
    private var plainPlayers: some View {
        BrandContentCard {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                organiserRow
                let others = max(game.playersCount - 1, 0)
                let named = Array((game.players ?? []).dropFirst())
                let callerPlays = named.isEmpty && game.viewer?.isPlaying == true && game.viewer?.isBooker != true && others > 0
                // Named to the booker, the players and whoever asked (projectZ#676).
                ForEach(named.indices, id: \.self) { i in
                    divider
                    playerRow(
                        initial: named[i].isYou ? nil : named[i].firstName?.first,
                        symbol: named[i].isYou ? "checkmark" : "person.fill",
                        title: named[i].isYou
                            ? String(localized: "games.seat.you")
                            : named[i].firstName ?? String(localized: "games.organiserUnknown"),
                        subtitle: named[i].level.map {
                            String(localized: "games.detail.level \(StatsText.level($0))")
                        }
                    )
                }
                if callerPlays {
                    divider
                    playerRow(symbol: "checkmark", title: String(localized: "games.seat.you"),
                              subtitle: GameText.status(.ACCEPTED))
                }
                // Those the server counts and does not name to this viewer.
                let unnamed = others - named.count - (callerPlays ? 1 : 0)
                if unnamed > 0 {
                    divider
                    playerRow(symbol: "person.2.fill",
                              title: String(localized: "games.detail.others \(unnamed)"))
                }
                if game.spotsLeft > 0 {
                    divider
                    playerRow(symbol: "plus", title: String(localized: "games.card.free \(game.spotsLeft)"), wanted: true)
                }
            }
        }
    }

    // ─── Отбор А / Отбор Б (projectZ#796) ─────────────────────────────

    /// The two halves: who is on each and the free places; «Смени страната»
    /// for the viewer's own seat; the booker's menu on everybody else. To a
    /// viewer the server does not name the players to, the counts.
    private func sides(_ halves: GameHalves) -> some View {
        BrandContentCard {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                if !halves.named {
                    organiserRow
                    divider
                }
                // Players change only until the start (`BOOKING_PLAYERS_CLOSED`).
                let movable = game.startTs > .now
                half(halves.a, of: halves, movable: movable)
                divider
                half(halves.b, of: halves, movable: movable)
                if halves.either, halves.spotsLeft > 0 {
                    Text(String(localized: "games.sides.either \(halves.spotsLeft)"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if movable { switchControl(halves) }
                if let sidesProblem {
                    Label(sidesProblem, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func half(_ half: GameHalves.Half, of halves: GameHalves, movable: Bool) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(GameText.sideName(half.side))
                    .font(Theme.Typography.rowTitle)
                Spacer()
                Text(String(localized: "games.players \(half.taken) \(half.limit)"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            // One heading says the half's name, its count and its free
            // places, so a half without named players is still announced.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(GameText.halfSpoken(halves, half.side))
            .accessibilityAddTraits(.isHeader)
            ForEach(half.players.indices, id: \.self) { i in
                sidePlayer(half.players[i], on: half.side, of: halves, movable: movable)
            }
            if let free = halves.freeShown(half.side), free > 0 {
                playerRow(symbol: "plus", title: String(localized: "games.card.free \(free)"), wanted: true)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func sidePlayer(_ p: GameHalves.Player, on side: GameHalves.Side, of halves: GameHalves, movable: Bool) -> some View {
        let name = p.isYou
            ? String(localized: "games.seat.you")
            : p.firstName ?? String(localized: "games.organiserUnknown")
        let actions = movable ? halves.bookerActions(for: p) : []
        return HStack(spacing: Theme.Spacing.s) {
            playerRow(
                initial: p.isYou ? nil : p.firstName?.first,
                symbol: p.isYou ? "checkmark" : "person.fill",
                title: name,
                subtitle: p.isBooker
                    ? organiserLine
                    : p.level.map { String(localized: "games.detail.level \(StatsText.level($0))") }
            )
            // Each player says their half.
            .accessibilityValue(GameText.sideName(side))
            Spacer(minLength: 0)
            if !actions.isEmpty {
                Menu {
                    ForEach(actions.indices, id: \.self) { i in
                        let action = actions[i]
                        Button(GameText.sideAction(action)) {
                            if let request = action.request { Task { await move(request) } }
                        }
                        .disabled(action.request == nil)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .frame(minWidth: Theme.minTarget, minHeight: Theme.minTarget)
                        .contentShape(.rect)
                }
                .disabled(busy)
                .accessibilityLabel(String(localized: "games.sides.menu \(name)"))
            }
        }
    }

    /// «Смени страната» while the other half has room; said when it has none.
    @ViewBuilder private func switchControl(_ halves: GameHalves) -> some View {
        switch halves.switchOffer {
        case .can(let to)?:
            Button(String(localized: "games.sides.switch")) {
                Task { await move(GameHalves.switchRequest(to: to)) }
            }
            .buttonStyle(.brandSecondary)
            .disabled(busy)
            .accessibilityHint(GameText.moveTo(to))
        case .full?:
            Text(String(localized: "games.sides.switchFull"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        case nil:
            EmptyView()
        }
    }

    /// `PUT /games/{id}/side`: the game answered with the halves as they are
    /// now. Refused, the screen reads them again, so it shows what stopped it.
    private func move(_ request: Components.Schemas.MoveSideRequest) async {
        guard let client = await session.client() else { return }
        busy = true
        sidesProblem = nil
        defer { busy = false }
        do {
            let response = try await client.moveGameSide(path: .init(id: game.id), body: .json(request))
            if case .ok(let ok) = response {
                game = try ok.body.json.data
                // A football lineup moves with its halves (projectZ#750).
                if lineup != nil { await loadLineup() }
                await changed()
            } else {
                sidesProblem = GameText.sideError(apiErrorCode(response))
                await reload()
            }
        } catch {
            sidesProblem = GameText.sideError(nil)
        }
    }

    private var divider: some View { Divider().overlay(Theme.Palette.hairline) }

    private func playerRow(
        initial: Character? = nil,
        symbol: String,
        title: String,
        subtitle: String? = nil,
        wanted: Bool = false
    ) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            Group {
                if let initial {
                    Text(String(initial).uppercased()).font(.headline)
                } else {
                    Image(systemName: symbol).font(.subheadline.weight(.bold))
                }
            }
            .foregroundStyle(wanted ? Theme.Palette.accentText : Color.primary)
            .frame(width: faceSide, height: faceSide)
            .background {
                if wanted {
                    Circle().strokeBorder(Theme.Palette.accentText, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                } else {
                    Circle().fill(Theme.Palette.chipIdle)
                }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.Typography.rowTitle)
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // ─── Къде, корт, ниво, срок ───────────────────────────────────────

    private var facts: some View {
        BrandContentCard {
            VStack(spacing: Theme.Spacing.m) {
                LabeledContent(String(localized: "games.detail.where"), value: "\(game.venue.name), \(CityText.shown(game.venue.cityNames))")
                divider
                LabeledContent(PlaceText.label(sport: game.sport), value: game.courtName)
                LabeledContent(String(localized: "games.detail.priceOf \(PlaceText.of(PlaceWord.of(game.sport)))"), value: GameText.money(game))
                divider
                LabeledContent(String(localized: "games.detail.level"),
                               value: GameText.level(min: game.levelMin, max: game.levelMax))
                divider
                // Asking runs until an hour before; leaving only until the
                // club's cutoff (owner 2026-12-09): two different times.
                LabeledContent(String(localized: "games.detail.joinUntil"),
                               value: GameText.when(game.playersUntil ?? game.cutoffAt, timezone: game.timezone))
                LabeledContent(String(localized: "games.detail.leaveUntil"),
                               value: GameText.when(game.cutoffAt, timezone: game.timezone))
            }
        }
    }

    // ─── The caller's part ────────────────────────────────────────────

    private var actionBar: some View {
        VStack(spacing: Theme.Spacing.s) {
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            action
            Text(String(localized: "games.detail.payAtClub"))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    /// None yet, a request, a place, or the organiser's own game.
    @ViewBuilder private var action: some View {
        let viewer = game.viewer
        if viewer?.isBooker == true {
            Label(String(localized: "games.yours"), systemImage: "star.fill")
                .font(Theme.Typography.rowTitle)
        } else if let request = viewer?.request, request.status == .PENDING || request.status == .ACCEPTED {
            requestLine(request.status)
            // Leaving is possible until the club's cutoff; waiting can be withdrawn any time.
            if request.status == .PENDING || game.cutoffAt > .now {
                Button(role: .destructive) {
                    Task { await withdraw(request.id) }
                } label: {
                    Text(request.status == .PENDING
                         ? String(localized: "games.withdraw")
                         : String(localized: "games.leave"))
                }
                .buttonStyle(.brandSecondary)
                .disabled(busy)
            }
        } else if game.open {
            if let request = viewer?.request { requestLine(request.status) }
            Button(String(localized: "games.ask")) { asking = true }
                .buttonStyle(.brandPrimary)
                .disabled(busy || !game.callerMayAsk)
        } else {
            Text(String(localized: "games.error.GAME_CLOSED"))
                .foregroundStyle(.secondary)
        }
    }

    private func requestLine(_ status: Components.Schemas.OpenGameRequestStatus) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Text(String(localized: "games.detail.request")).font(.subheadline)
                Spacer()
                GameStatusBadge(status: status)
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(String(localized: "games.detail.request")).font(.subheadline)
                GameStatusBadge(status: status)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private func withdraw(_ requestId: String) async {
        guard let client = await session.client() else { return }
        busy = true
        problem = nil
        defer { busy = false }
        do {
            let response = try await client.withdrawGameRequest(path: .init(id: requestId))
            if case .noContent = response {
                await reload()
                await changed()
            } else {
                problem = GameText.error(apiErrorCode(response))
            }
        } catch {
            problem = GameText.error(nil)
        }
    }

    private func reload() async {
        guard let client = await session.client() else { return }
        if let fresh = try? await client.getOpenGame(path: .init(id: game.id)).ok.body.json.data {
            game = fresh
        }
    }
}
