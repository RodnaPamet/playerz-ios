import PlayerzAPI
import SwiftUI

/// «Добави играч» to a saved team (projectZ#751): somebody from the close
/// circle, who joins the team chat too, or a name typed for somebody who is
/// not on playerz. On the tapped position, or the bench.
struct TeamAddPlayerSheet: View {
    /// The people already in the team: not offered again.
    let inTeam: Set<String>
    /// The position tapped, or nil for the bench.
    let position: String?
    @Bindable var session: SessionModel
    let add: (_ userId: String?, _ name: String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var circle: [Components.Schemas.CircleMember] = []
    @State private var loaded = false
    @State private var typed = ""

    private var offered: [Components.Schemas.CircleMember] { circle.filter { !inTeam.contains($0.userId) } }
    private var trimmed: String { typed.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        BrandDarkSheet(
            title: String(localized: "teams.add"),
            subtitle: position ?? String(localized: "teams.add.bench")
        ) {
            if !loaded {
                ProgressView().tint(.white).frame(maxWidth: .infinity)
            } else if offered.isEmpty {
                Text(String(localized: "teams.add.noCircle"))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
            } else {
                ForEach(offered, id: \.userId) { member in
                    BrandSheetRow(
                        title: member.name ?? String(localized: "messages.unnamed"),
                        subtitle: String(localized: "teams.add.fromCircle"),
                        systemImage: "person.crop.circle"
                    ) {
                        add(member.userId, nil)
                        dismiss()
                    }
                }
            }
            HStack(spacing: Theme.Spacing.s) {
                TextField(String(localized: "teams.add.typed"), text: $typed)
                    .textInputAutocapitalization(.words)
                    .foregroundStyle(.white)
                    .padding(Theme.Spacing.m)
                    .background(Theme.Palette.sheetRow, in: .rect(cornerRadius: Theme.Radius.row))
                    .onChange(of: typed) { _, now in
                        if now.count > 40 { typed = String(now.prefix(40)) }
                    }
                Button(String(localized: "teams.add.typedButton"), action: addTyped)
                    .buttonStyle(.brandPrimary(fullWidth: false))
                    .disabled(trimmed.isEmpty)
            }
            Text(String(localized: "teams.add.typedHint"))
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
        }
        .task { await loadCircle() }
    }

    private func loadCircle() async {
        if let client = await session.client(),
           let data = try? await client.getMyCircle().ok.body.json.data {
            circle = data.members
        }
        loaded = true
    }

    private func addTyped() {
        add(nil, trimmed)
        dismiss()
    }
}
