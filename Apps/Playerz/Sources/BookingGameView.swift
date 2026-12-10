import PlayerzAPI
import SwiftUI

/// Open play on one of the caller's bookings (#510): the booker opens, changes
/// or closes the game and answers each request; anyone else on the booking
/// sees their own request.
///
/// The booker hosts it on the court (owner 2026-12-06): the reservation's
/// sport, club and hour on top, its players drawn on the court, and a «+» on
/// every empty place: «Добави в играта» adds from the circle or the recent
/// players, invites anybody found by name (their place held, projectZ#742), or
/// posts the place as free in Игри. The places posted are the spots the game
/// asks for.
struct BookingGameView: View {
    let bookingId: String
    @Bindable var session: SessionModel

    @State private var game: Components.Schemas.BookingGame?
    /// The reservation, for its sport, club and hour.
    @State private var booking: Components.Schemas.MyBookingDetail?
    /// Who is on the booking already, the court's capacity, the invite links.
    @State private var standing: Components.Schemas.BookingParticipants?
    @State private var inviting = DebugLaunch.addToGame != nil
    /// A football booking's lineup (projectZ#750), in place of the court.
    @State private var lineup = LineupModel()
    /// The «?» the host tapped: whoever they add goes there.
    @State private var addingAt: Components.Schemas.LineupMarker?
    @State private var failed = false
    @State private var busy = false
    @State private var problem: String?

    // The form, filled from the game when there is one. `spots` is the places
    // posted as free on the court: none until the booker taps a «+».
    @State private var spots = 0
    @State private var levelMin: Int?
    @State private var levelMax: Int?
    @State private var note = ""

    var body: some View {
        Group {
            if let game {
                form(game)
            } else if failed {
                BrandEmptyState(systemImage: "wifi.exclamationmark", title: String(localized: "bookingGame.failed")) {
                    Button(String(localized: "venues.retry")) { Task { await load() } }
                        .buttonStyle(.brandSecondary(fullWidth: false))
                }
            } else {
                ProgressView(String(localized: "common.loading"))
            }
        }
        .brandPage()
        // Hidden with the system bar; still what VoiceOver calls the screen.
        .navigationTitle(String(localized: "bookingGame.title"))
        .brandHeader(.back(String(localized: "bookingGame.title")))
        .task { await load() }
        .brandSheet(isPresented: $inviting, detents: [.medium, .large], onDismiss: { Task { await load() } }) {
            AddToGameSheet(
                bookingId: bookingId,
                freePlaces: max(0, (standing?.spotsLeft ?? 0) - spots),
                // A football «?» is the free place itself: nothing to post.
                canPostVacant: canPostMore && !lineup.football,
                session: session,
                postVacant: postVacant,
                onAdded: placeAdded
            )
        }
        .onChange(of: problem) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
    }

    @ViewBuilder private func form(_ g: Components.Schemas.BookingGame) -> some View {
        List {
            if let problem {
                Section { Text(problem).foregroundStyle(Theme.Palette.danger) }
                    .brandListRow()
            }
            if g.viewerRole == .PARTICIPANT {
                Section {
                    if let mine = g.myRequest {
                        LabeledContent(String(localized: "games.detail.request"), value: GameText.status(mine.status))
                    } else {
                        Text(String(localized: "bookingGame.participant"))
                    }
                }
                .brandListRow()
                // A football game's lineup, to see where everybody stands.
                if lineup.lineup != nil {
                    LineupHostSection(
                        bookingId: bookingId,
                        model: lineup,
                        session: session,
                        canEdit: false,
                        addAt: { _ in }
                    )
                }
            } else {
                bookerSections(g)
            }
        }
        .refreshable { await load() }
    }

    @ViewBuilder private func bookerSections(_ g: Components.Schemas.BookingGame) -> some View {
        let looking = g.canOpen && g.maxSpots > 0
        // A server before 2026-12-09 sends neither: its deadline was the cutoff.
        let until = g.playersUntil ?? g.cutoffAt
        Section {
            if let open = g.game, open.open {
                Text(String(localized: "games.spotsLeft \(open.spotsLeft)"))
            } else if looking {
                Text(String(localized: "bookingGame.intro"))
            } else {
                // Why not, instead of an intro with nothing under it (owner 2026-12-09).
                Text(BookingGameText.closed(g.closedReason, until: GameText.when(until, timezone: "Europe/Sofia")))
            }
        } footer: {
            if looking || g.game?.open == true {
                Text(String(localized: "bookingGame.until \(GameText.when(until, timezone: "Europe/Sofia"))"))
            }
        }
        .brandListRow()
        // The court stays while friends can still be added (until the start),
        // even when Игри has closed; only posting free places needs `looking`.
        if looking || g.canAddPlayers == true {
            if let booking {
                Section {
                    LabeledContent(String(localized: "hostGame.sport"), value: GameText.sport(g.sport))
                    LabeledContent(String(localized: "hostGame.club"), value: "\(booking.venue.name) · \(booking.resource.name)")
                    LabeledContent(
                        String(localized: "hostGame.when"),
                        value: "\(GameText.day(booking.startTs, timezone: booking.venue.timezone)) · \(GameText.hours(booking.startTs, booking.endTs, timezone: booking.venue.timezone))"
                    )
                }
                .brandListRow()
            }
            if lineup.football {
                LineupHostSection(
                    bookingId: bookingId,
                    model: lineup,
                    session: session,
                    canEdit: g.canAddPlayers == true || looking,
                    addAt: { marker in
                        addingAt = marker
                        inviting = true
                    }
                )
            } else if let standing {
                Section {
                    HostCourtView(
                        sport: g.sport,
                        capacity: standing.capacity,
                        players: standing.players,
                        invited: standing.invited ?? [],
                        vacant: spots,
                        picture: { session.mediaURL($0) },
                        add: { inviting = true },
                        takeBack: { spots = max(spots - 1, 0) },
                        cancelInvite: { invite in Task { await cancel(invite) } }
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } footer: {
                    Text(!looking
                         ? String(localized: "hostGame.hintFriendsOnly")
                         : spots == 0
                         ? String(localized: "hostGame.hint")
                         : String(localized: "bookingGame.spots \(spots)"))
                }
            }
        }
        if looking {
            Section {
                Picker(String(localized: "bookingGame.levelMin"), selection: $levelMin) {
                    Text(String(localized: "games.level.any")).tag(Int?.none)
                    ForEach(1...7, id: \.self) { Text("\($0)").tag(Optional($0)) }
                }
                Picker(String(localized: "bookingGame.levelMax"), selection: $levelMax) {
                    Text(String(localized: "games.level.any")).tag(Int?.none)
                    ForEach(1...7, id: \.self) { Text("\($0)").tag(Optional($0)) }
                }
                TextField(String(localized: "bookingGame.note"), text: $note, axis: .vertical)
                    .lineLimit(2...4)
            }
            .brandListRow()
            // The form's one action: the accent pill under its fields, on the page.
            Section {
                Button(g.game?.open == true
                       ? String(localized: "bookingGame.save")
                       : String(localized: "bookingGame.open")) {
                    Task { await open() }
                }
                .buttonStyle(.brandPrimary)
                .disabled(busy || postSpots(g) < 1 || note.count > 280 || !levelsInOrder)
            }
            .bareListRow()
        }
        if g.game?.open == true {
            Section {
                Button(String(localized: "bookingGame.stop"), role: .destructive) {
                    Task { await close() }
                }
                .foregroundStyle(Theme.Palette.danger)
                .disabled(busy)
            }
            .brandListRow()
        }
        // The game's chat (#376): the booker and everyone accepted.
        if session.modules.messaging, let chatId = g.chatId {
            Section {
                NavigationLink(String(localized: "bookingGame.chat")) {
                    ConversationView(conversationId: chatId, session: session)
                }
            }
            .brandListRow()
        }
        Section(String(localized: "bookingGame.requests")) {
            if g.requests.isEmpty {
                Text(String(localized: "bookingGame.noRequests")).foregroundStyle(.secondary)
            }
            ForEach(g.requests, id: \.id) { request in
                RequestRow(request: request, busy: busy) { accept in
                    Task { await answer(request.id, accept: accept) }
                }
            }
        }
        .brandListRow()
    }

    /// The places that may be posted: what the server allows, and no more than
    /// the court has left after the players on it and the places held for
    /// invitations.
    private func maxVacant(_ g: Components.Schemas.BookingGame, _ s: Components.Schemas.BookingParticipants) -> Int {
        max(0, min(g.maxSpots, s.capacity - s.players.count - (s.invited?.count ?? 0)))
    }

    private var canPostMore: Bool {
        guard let game, let standing, game.canOpen else { return false }
        return spots < maxVacant(game, standing)
    }

    private func postVacant() {
        guard let game, let standing else { return }
        spots = min(spots + 1, maxVacant(game, standing))
    }

    /// Takes an invitation back: its place is free again.
    private func cancel(_ invite: Components.Schemas.InvitedPlayer) async {
        guard let client = await session.client() else { return }
        let response = try? await client.cancelGameInvitation(
            path: .init(id: bookingId, invitationId: invite.invitationId)
        )
        if case .ok = response {
            problem = nil
        } else {
            problem = InvitationText.error(response.flatMap { apiErrorCode($0) })
        }
        await load()
    }

    /// The places the game asks Игри for: on a football lineup its «?»
    /// positions (owner 2026-12-10), else the ones posted on the court.
    private func postSpots(_ g: Components.Schemas.BookingGame) -> Int {
        guard let l = lineup.lineup else { return spots }
        return max(0, min(l.open, g.maxSpots))
    }

    /// Somebody added from «Добави в играта» goes on the «?» the host tapped.
    private func placeAdded(_ userId: String) {
        guard let marker = addingAt else { return }
        addingAt = nil
        Task { await lineup.setSlot(bookingId: bookingId, slotId: marker.slotId, userId: userId, session) }
    }

    private var levelsInOrder: Bool {
        guard let lo = levelMin, let hi = levelMax else { return true }
        return lo <= hi
    }

    private func load() async {
        guard let client = await session.client() else {
            failed = true
            return
        }
        do {
            async let gameRead = client.getBookingGame(path: .init(id: bookingId)).ok.body.json.data
            async let standingRead = try? client.listBookingParticipants(path: .init(id: bookingId)).ok.body.json.data
            async let bookingRead = try? client.getMyBooking(path: .init(id: bookingId)).ok.body.json.data
            async let lineupRead: Void = lineup.load(bookingId: bookingId, session)
            let fresh = try await gameRead
            await lineupRead
            standing = await standingRead ?? standing
            booking = await bookingRead ?? booking
            show(fresh)
            failed = false
        } catch {
            failed = game == nil
        }
    }

    /// The game as the server has it now, and the form from it.
    private func show(_ fresh: Components.Schemas.BookingGame) {
        game = fresh
        if let open = fresh.game, open.open {
            spots = max(0, min(open.spotsLeft, fresh.maxSpots))
            levelMin = open.levelMin
            levelMax = open.levelMax
            note = open.note ?? ""
        } else {
            spots = max(0, min(spots, fresh.maxSpots))
        }
    }

    private func open() async {
        guard let client = await session.client() else { return }
        await act {
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
            let response = try await client.openBookingGame(
                path: .init(id: bookingId),
                body: .json(.init(
                    spots: game.map(postSpots) ?? spots,
                    levelMin: levelMin,
                    levelMax: levelMax,
                    note: trimmed.isEmpty ? nil : trimmed
                ))
            )
            if case .ok(let ok) = response { return try ok.body.json.data }
            throw Refused(code: apiErrorCode(response))
        }
    }

    private func close() async {
        guard let client = await session.client() else { return }
        await act {
            let response = try await client.closeBookingGame(path: .init(id: bookingId))
            if case .ok(let ok) = response { return try ok.body.json.data }
            throw Refused(code: apiErrorCode(response))
        }
    }

    private func answer(_ requestId: String, accept: Bool) async {
        guard let client = await session.client() else { return }
        await act {
            if accept {
                let response = try await client.acceptGameRequest(
                    path: .init(id: bookingId, requestId: requestId)
                )
                if case .ok(let ok) = response { return try ok.body.json.data }
                throw Refused(code: apiErrorCode(response))
            }
            let response = try await client.declineGameRequest(
                path: .init(id: bookingId, requestId: requestId)
            )
            if case .ok(let ok) = response { return try ok.body.json.data }
            throw Refused(code: apiErrorCode(response))
        }
    }

    private struct Refused: Error { let code: String? }

    /// One change: busy while it runs, the game as it comes back, or the refusal.
    private func act(_ change: () async throws -> Components.Schemas.BookingGame) async {
        busy = true
        problem = nil
        defer { busy = false }
        do {
            show(try await change())
        } catch let refused as Refused {
            problem = GameText.error(refused.code)
            await load()
        } catch {
            problem = GameText.error(nil)
        }
    }
}

/// One request to join, as the booker sees it: who, their levels, the note.
private struct RequestRow: View {
    let request: Components.Schemas.OpenGameJoinRequest
    let busy: Bool
    let answer: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(request.player.name ?? String(localized: "games.organiserUnknown")).font(Theme.Typography.rowTitle)
                if !request.player.sports.isEmpty {
                    Text(request.player.sports
                        .map { "\(GameText.sport($0.sport)) \($0.level)" }
                        .joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let note = request.note, !note.isEmpty {
                    Text(note).font(.subheadline)
                }
                Text(GameText.status(request.status)).font(.caption.weight(.semibold))
            }
            .accessibilityElement(children: .combine)
            if request.status == .PENDING {
                HStack {
                    Button(String(localized: "bookingGame.accept")) { answer(true) }
                        .buttonStyle(.brandPrimary(fullWidth: false))
                    Button(String(localized: "bookingGame.decline")) { answer(false) }
                        .buttonStyle(.brandSecondary(fullWidth: false))
                }
                .disabled(busy)
            }
        }
    }
}
