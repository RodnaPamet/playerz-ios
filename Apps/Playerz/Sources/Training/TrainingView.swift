import PlayerzAPI
import SwiftUI

/// «Профил» → «Тренировка» (playerz-ios#130, owner 2026-12-03): the drills
/// of the sport on the header pill, as cards in the server's order. A card
/// opens the drill (`DrillDetailView`) on Профил's NavigationStack.
struct TrainingView: View {
    let model: DrillsModel
    let session: SessionModel
    /// The sport «Прогрес» shows, which the chip follows until a sport is
    /// picked on it; `statsReady` false while that is not known yet.
    let statsSport: String?
    let statsReady: Bool

    /// Bumped by «Опитай пак»: the read runs again in the same `.task`, so a
    /// sport picked meanwhile cancels it like any other read.
    @State private var attempt = 0

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                ProgressView(String(localized: "common.loading"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                BrandEmptyState(systemImage: "wifi.exclamationmark", title: String(localized: "training.failed")) {
                    Button(String(localized: "venues.retry"), action: retry)
                        .buttonStyle(.brandSecondary(fullWidth: false))
                }
            case .loaded where model.drills.isEmpty:
                BrandEmptyState(
                    systemImage: "figure.run",
                    title: String(localized: "training.empty.title"),
                    message: String(localized: "training.empty.hint")
                )
            case .loaded:
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                        StatsSectionTitle(String(localized: "training.title"), systemImage: "figure.run")
                        LazyVStack(spacing: Theme.Spacing.m) {
                            ForEach(model.drills) { item in
                                NavigationLink(value: ProfileView.Route.drill(item.id)) {
                                    DrillCard(item: item, sport: model.sport ?? "")
                                }
                                .buttonStyle(.brandCard)
                            }
                        }
                    }
                    .padding(.horizontal, Theme.Spacing.l)
                    .padding(.bottom, Theme.Spacing.xl)
                }
            }
        }
        // Once «Прогрес» knows its sport, again when a sport is picked here,
        // when the app's language changes (the texts come from the server in
        // it), and on «Опитай пак».
        .task(id: loadKey) {
            if statsReady { await model.load(statsSport: statsSport, session) }
        }
    }

    private var loadKey: String? {
        guard statsReady else { return nil }
        return "\(statsSport ?? "-")|\(model.picked ?? "-")|\(session.language.rawValue)|\(attempt)"
    }

    private func retry() {
        attempt += 1
    }
}
