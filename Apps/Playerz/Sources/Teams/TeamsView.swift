import PlayerzAPI
import SwiftUI

/// Профил → «Отбори» (projectZ#751, owner 2026-12-10): the person's saved
/// teams, then the ones they play in. A row opens the team on Профил's
/// NavigationStack; «Нов отбор» makes one and opens it.
struct TeamsView: View {
    let model: TeamsModel
    @Bindable var session: SessionModel
    /// A new team, opened on Профил's NavigationStack.
    let open: (String) -> Void

    @State private var creating = false

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                ProgressView(String(localized: "common.loading"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                BrandEmptyState(systemImage: "wifi.exclamationmark", title: String(localized: "teams.failed")) {
                    Button(String(localized: "venues.retry"), action: retry)
                        .buttonStyle(.brandSecondary(fullWidth: false))
                }
            case .loaded where model.items.isEmpty:
                BrandEmptyState(
                    systemImage: "tshirt",
                    title: String(localized: "teams.empty.title"),
                    message: String(localized: "teams.empty.hint")
                ) {
                    newButton
                }
            case .loaded:
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                        newButton
                        if !model.mine.isEmpty {
                            CircleSection(String(localized: "teams.mine"), systemImage: "tshirt.fill") {
                                ForEach(model.mine, id: \.id) { TeamRow(team: $0) }
                            }
                        }
                        if !model.playingIn.isEmpty {
                            CircleSection(String(localized: "teams.playingIn"), systemImage: "figure.soccer") {
                                ForEach(model.playingIn, id: \.id) { TeamRow(team: $0) }
                            }
                        }
                    }
                    .padding(.horizontal, Theme.Spacing.l)
                    .padding(.bottom, Theme.Spacing.xl)
                }
                .refreshable { await model.load(session) }
            }
        }
        .task { await model.load(session) }
        .brandSheet(isPresented: $creating) {
            TeamCreateSheet(model: model, session: session, created: open)
        }
    }

    private var newButton: some View {
        Button {
            creating = true
        } label: {
            Label(String(localized: "teams.new"), systemImage: "plus")
                .labelStyle(.brandPill)
        }
        .buttonStyle(.brandPrimary)
    }

    private func retry() {
        Task { await model.load(session) }
    }
}
