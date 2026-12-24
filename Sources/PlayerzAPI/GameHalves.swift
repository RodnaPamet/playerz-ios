import Foundation

/// The two halves of an open game with sides (projectZ#796, owner 2026-12-23):
/// «Отбор А» and «Отбор Б», who is on each, the free places, and what the
/// viewer may do about it.
///
///   a player on it   «Смени страната» while the other half has room
///   the booker       on everybody else: move them to the other half, or,
///                    once it is full, swap them with somebody on it
///   whoever asks     either half with a place, the one with more picked first
///
/// Nil for a game the server gives no sides: a singles, a sport not played in
/// teams, or an older server. Those look exactly as before.
///
/// The server checks the room again on every change (`SIDE_FULL`), so a
/// stale screen can only be told no.
public struct GameHalves: Equatable, Sendable {
    public typealias Side = Components.Schemas.GameSide
    public typealias Player = Components.Schemas.OpenGamePlayer

    public struct Half: Equatable, Sendable {
        public let side: Side
        /// Players on it now, the booker included when theirs.
        public let taken: Int
        /// How many more it holds: the room a player switching to it needs.
        public let free: Int
        /// How many more can join on it now.
        public let open: Int
        /// Who is on it, booker first; empty when the server does not name
        /// the players to this viewer (they see the counts).
        public let players: [Player]

        /// The most it holds: half the game, rounded up.
        public var limit: Int { taken + free }
    }

    public let a: Half
    public let b: Half
    /// What the game still takes, on either half.
    public let spotsLeft: Int
    /// The server names the players to this viewer: the booker, a player, or
    /// whoever asked (projectZ#668).
    public let named: Bool
    public let viewerIsBooker: Bool

    public init?(game: Components.Schemas.OpenGame) {
        self.init(
            sides: game.sides,
            players: game.players,
            spotsLeft: game.spotsLeft,
            viewerIsBooker: game.viewer?.isBooker == true
        )
    }

    public init?(
        sides: Components.Schemas.OpenGame.sidesPayload?,
        players: [Player]?,
        spotsLeft: Int,
        viewerIsBooker: Bool
    ) {
        guard let sides else { return nil }
        let placed = Self.placed(players ?? [])
        a = Half(side: .A, taken: sides.A.taken, free: max(sides.A.free, 0), open: max(sides.A.open, 0), players: placed.a)
        b = Half(side: .B, taken: sides.B.taken, free: max(sides.B.free, 0), open: max(sides.B.open, 0), players: placed.b)
        self.spotsLeft = max(spotsLeft, 0)
        named = players != nil
        self.viewerIsBooker = viewerIsBooker
    }

    public func half(_ side: Side) -> Half { side == .A ? a : b }

    public static func other(_ side: Side) -> Side { side == .A ? .B : .A }

    /// The half `player` is on, as this reading placed them.
    public func side(of player: Player) -> Side? {
        if let side = player.side { return side }
        if a.players.contains(player) { return .A }
        if b.players.contains(player) { return .B }
        return nil
    }

    /// In an odd game the halves' places add up to more than the game takes
    /// (2 and 2 in a game of 5 is one place, on either half): then one line
    /// says «Остава 1 място, за който и да е отбор» instead of each half's.
    public var either: Bool { a.open + b.open > spotsLeft }

    /// The free places a half's caption says, or nil when `either` says them.
    public func freeShown(_ side: Side) -> Int? { either ? nil : half(side).open }

    // ─── The viewer's own seat ───────────────────────────────────────

    /// The viewer on the game, the booker included.
    public var me: Player? { (a.players + b.players).first { $0.isYou } }

    public var mySide: Side? { me.flatMap { side(of: $0) } }

    public enum Switch: Equatable, Sendable {
        /// «Смени страната», to `to`.
        case can(to: Side)
        /// «Другият отбор е пълен.»
        case full
    }

    /// What the viewer's own seat offers; nil when they are not on the game.
    public var switchOffer: Switch? {
        guard let mine = mySide else { return nil }
        let other = Self.other(mine)
        return half(other).free > 0 ? .can(to: other) : .full
    }

    /// «Смени страната»: the caller themselves, so no `participantId`.
    public static func switchRequest(to side: Side) -> Components.Schemas.MoveSideRequest {
        .init(side: side)
    }

    // ─── The booker's menu ───────────────────────────────────────────

    public struct Action: Equatable, Sendable {
        public enum Kind: Equatable, Sendable {
            /// «Премести в отбор Б».
            case move(to: Side)
            /// «Отбор Б е пълен», shown and not offered: nobody to swap with.
            case full(Side)
            /// «Размени с Мария» (or «Размени с мен» for the booker's own seat).
            case swap(with: Player)
        }

        public let kind: Kind
        /// What `PUT /games/{id}/side` is sent; nil for a line that is not offered.
        public let request: Components.Schemas.MoveSideRequest?
    }

    /// The booker's menu on `player`: empty for anybody else's view, for the
    /// booker's own seat («Смени страната» is theirs), and for a seat the
    /// server gives no place id.
    public func bookerActions(for player: Player) -> [Action] {
        guard viewerIsBooker, !player.isYou, let id = player.participantId, let from = side(of: player) else {
            return []
        }
        let to = Self.other(from)
        let target = half(to)
        if target.free > 0 {
            return [Action(kind: .move(to: to), request: .init(side: to, participantId: id))]
        }
        if target.players.isEmpty { return [Action(kind: .full(to), request: nil)] }
        // Full: a swap keeps both halves' counts.
        return target.players.map { other in
            if let otherId = other.participantId {
                return Action(kind: .swap(with: other), request: .init(side: to, participantId: id, swapWith: otherId))
            }
            // The booker's own seat has no place id. Sent the other way round:
            // the booker (no `participantId`) swaps with `player`, who is on
            // `from`. The same swap, without a null the client cannot send.
            return Action(kind: .swap(with: other), request: .init(side: from, swapWith: id))
        }
    }

    // ─── Asking for a place ──────────────────────────────────────────

    public struct Choice: Equatable, Sendable {
        public let side: Side
        /// The places joining can take on it now.
        public let open: Int
        public var offered: Bool { open > 0 }
    }

    /// Both halves, a full one shown and not offered.
    public var choices: [Choice] { [a, b].map { Choice(side: $0.side, open: $0.open) } }

    /// The half picked at first: the one with more room, A on a tie; none
    /// when neither has any.
    public var suggested: Side? {
        if b.open > a.open { return .B }
        return a.open > 0 ? .A : nil
    }

    /// The ask's body: `side` only on a game with sides and never beside a
    /// lineup position, which decides the half itself (`SLOT_OTHER_SIDE`).
    public static func askBody(note: String?, slotId: String?, side: Side?) -> Components.Schemas.AskToJoinRequest {
        .init(note: note, slotId: slotId, side: slotId == nil ? side : nil)
    }

    // ─── Who is on which half ────────────────────────────────────────

    /// Each named player on their half. One the server gave no half (it
    /// writes every one down, so only a confused answer) goes where there is
    /// more room, A on a tie, as the server fills a missing one.
    private static func placed(_ players: [Player]) -> (a: [Player], b: [Player]) {
        var onA: [Player] = []
        var onB: [Player] = []
        for p in players {
            switch p.side {
            case .A: onA.append(p)
            case .B: onB.append(p)
            case nil: break
            }
        }
        for p in players where p.side == nil {
            if onB.count < onA.count { onB.append(p) } else { onA.append(p) }
        }
        return (onA, onB)
    }
}
