import PlayerzAPI
import SwiftUI

/// One saved team on «Отбори»: its kit, its name, its size and players.
struct TeamRow: View {
    let team: Components.Schemas.TeamSummary

    var body: some View {
        NavigationLink(value: ProfileView.Route.team(team.id)) {
            HStack(spacing: Theme.Spacing.m) {
                TeamBadge(kit: team.kit)
                VStack(alignment: .leading, spacing: 2) {
                    Text(team.name)
                        .font(Theme.Typography.rowTitle)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    Text(TeamText.summary(format: team.format.rawValue, players: team.players))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if team.chatId != nil {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(String(localized: "teams.hasChat"))
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(Theme.Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .brandCardSurface()
        }
        .buttonStyle(.plain)
    }
}

/// A team's shirt: a circle in its kit with a shirt drawn in the ink that reads on it.
struct TeamBadge: View {
    let kit: String
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 40

    var body: some View {
        let colours = LineupKit(kit)
        Circle()
            .fill(colours.colour)
            .overlay(Image(systemName: "tshirt.fill").foregroundStyle(colours.ink))
            .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1))
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}
