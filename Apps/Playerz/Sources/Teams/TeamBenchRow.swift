import PlayerzAPI
import SwiftUI

/// A player on a saved team's bench (projectZ#751): picture or initials in the
/// kit, the name, the number; a typed name says it is not on playerz.
struct TeamBenchRow: View {
    let player: Components.Schemas.TeamPlayer
    let kit: String
    @Bindable var session: SessionModel

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            BrandAvatar(name: player.name, url: session.mediaURL(player.avatarUrl))
            VStack(alignment: .leading, spacing: 2) {
                Text(player.isYou ? String(localized: "games.seat.you") : (player.name ?? String(localized: "messages.unnamed")))
                    .font(Theme.Typography.rowTitle)
                    .foregroundStyle(.primary)
                if player.typed {
                    Text(String(localized: "teams.typed"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if player.captain {
                Text(String(localized: "lineup.captainMark"))
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(Theme.Palette.onAccent)
                    .padding(.horizontal, 6)
                    .background(Theme.Palette.accentFill, in: .capsule)
            }
            if let n = player.number {
                Text("\(n)")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(LineupKit(kit).ink)
                    .frame(minWidth: 32, minHeight: 32)
                    .background(LineupKit(kit).colour, in: .circle)
            }
        }
        .padding(Theme.Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .brandCardSurface()
    }
}
