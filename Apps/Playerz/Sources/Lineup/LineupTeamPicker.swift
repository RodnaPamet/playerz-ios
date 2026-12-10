import PlayerzAPI
import SwiftUI

/// «Наредете от отбор» (projectZ#757): the person's saved teams; one picked
/// becomes side A of the booking's lineup.
struct LineupTeamPicker: View {
    @Bindable var session: SessionModel
    let pick: (Components.Schemas.TeamSummary) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var teams: [Components.Schemas.TeamSummary] = []
    @State private var loaded = false

    var body: some View {
        BrandDarkSheet(
            title: String(localized: "lineup.fromTeam"),
            subtitle: String(localized: "lineup.fromTeam.hint")
        ) {
            if !loaded {
                ProgressView().tint(.white).frame(maxWidth: .infinity)
            } else if teams.isEmpty {
                Text(String(localized: "lineup.fromTeam.none"))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
            } else {
                ForEach(teams, id: \.id) { team in
                    BrandSheetRow(
                        title: team.name,
                        subtitle: TeamText.summary(format: team.format.rawValue, players: team.players),
                        systemImage: "tshirt"
                    ) {
                        pick(team)
                        dismiss()
                    }
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        if let client = await session.client(),
           let list = try? await client.listTeams().ok.body.json.data {
            teams = list.items
        }
        loaded = true
    }
}
