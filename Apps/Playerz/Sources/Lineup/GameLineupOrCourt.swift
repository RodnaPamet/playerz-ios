import PlayerzAPI
import SwiftUI

/// A game's picture in Игри: the host's lineup for football (projectZ#750),
/// where a «?» is a position to ask for, or the court with its seats.
struct GameLineupOrCourt: View {
    let game: Components.Schemas.OpenGame
    let lineup: Components.Schemas.Lineup?
    @Bindable var session: SessionModel
    let askFor: ((Components.Schemas.LineupMarker) -> Void)?
    let join: (() -> Void)?

    var body: some View {
        if let lineup {
            LineupPitchView(lineup: lineup, picture: { session.mediaURL($0) }, tap: askFor)
            if askFor != nil {
                Text(String(localized: "lineup.askHint"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } else {
            GameCourtView(
                seats: GameSeats(game: game, server: session.serverURL),
                sport: game.sport,
                organiserName: game.booker.firstName,
                organiserAvatar: GameText.picture(game.booker.avatarUrl, server: session.serverURL),
                large: true,
                join: join
            )
            .accessibilityHidden(true)
        }
    }
}
