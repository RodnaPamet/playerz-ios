import PlayerzAPI

/// What one marker on a drawn pitch shows, whether it stands on a booking's
/// lineup (projectZ#750) or a saved team (projectZ#751).
struct PitchMarker: Equatable {
    enum Kind: Equatable { case open, player, invited }

    let kind: Kind
    /// The position (`LineupMarker.code`).
    let code: String
    let number: Int?
    let captain: Bool
    let name: String?
    let avatarUrl: String?
    let isYou: Bool
    var askedByYou = false
    /// Asks waiting for a «?», for its host.
    var requests: Int?
}

extension PitchMarker {
    init(_ m: Components.Schemas.LineupMarker) {
        self.init(
            kind: m.kind == "OPEN" ? .open : m.kind == "INVITED" ? .invited : .player,
            code: m.code,
            number: m.number,
            captain: m.captain,
            name: m.person?.name,
            avatarUrl: m.person?.avatarUrl,
            isYou: m.person?.isYou ?? false,
            askedByYou: m.askedByYou,
            requests: m.requests
        )
    }

    /// A team's position: whoever stands there, or a «?».
    init(_ position: Components.Schemas.TeamPosition, _ player: Components.Schemas.TeamPlayer?) {
        self.init(
            kind: player == nil ? .open : .player,
            code: position.code,
            number: player?.number,
            captain: player?.captain ?? false,
            name: player?.name,
            avatarUrl: player?.avatarUrl,
            isYou: player?.isYou ?? false
        )
    }
}
