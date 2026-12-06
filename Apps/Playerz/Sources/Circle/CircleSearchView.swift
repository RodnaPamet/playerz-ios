import PlayerzAPI
import SwiftUI

/// «Добави в кръга»: find a player by name and ask them. Each row says where
/// the person stands with them already.
struct CircleSearchView: View {
    let model: CircleModel
    @Bindable var session: SessionModel

    @State private var query = DebugLaunch.circleSearch ?? ""
    @State private var results: [Components.Schemas.PlayerCard] = []
    @State private var searched = false
    @State private var failed = false

    /// The server searches from this many letters on.
    private let minLetters = 2

    var body: some View {
        content
            .brandPage()
            .navigationTitle(String(localized: "circle.search.title"))
            .brandChipBar { PlayerSearchField(query: $query) }
            .brandHeader(.back(String(localized: "circle.search.title")))
            // Each row's button reads the circle: opened straight from a link
            // or a launch, «Кръг» has not loaded it yet.
            .task { if model.phase != .loaded { await model.load(session) } }
            .task(id: query) { await search() }
    }

    @ViewBuilder private var content: some View {
        if query.count < minLetters {
            BrandEmptyState(systemImage: "magnifyingglass", title: String(localized: "messages.search.hint \(minLetters)"))
        } else if failed {
            BrandEmptyState(systemImage: "wifi.exclamationmark", title: String(localized: "messages.search.failed"))
        } else if searched && results.isEmpty {
            BrandEmptyState(
                systemImage: "person.fill.questionmark",
                title: String(localized: "messages.search.none"),
                message: String(localized: "messages.search.noneHint")
            )
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    if let problem = model.problem {
                        Label(problem, systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(Theme.Palette.danger)
                    }
                    ForEach(results, id: \.userId) { card in
                        CirclePersonRow(name: card.name, avatarUrl: card.avatarUrl, userId: card.userId, session: session) {
                            CircleStateButton(state: model.state(of: card.userId), compact: true) { action in
                                Task { await perform(action, on: card.userId) }
                            }
                            .disabled(model.busy == card.userId)
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.l)
                .padding(.bottom, Theme.Spacing.xl)
            }
        }
    }

    private func perform(_ action: CircleStateButton.Action, on userId: String) async {
        switch action {
        case .ask: await model.ask(userId, session)
        case let .accept(id):
            if let r = model.incoming.first(where: { $0.requestId == id }) { await model.accept(r, session) }
        case let .cancel(id):
            if let r = model.outgoing.first(where: { $0.requestId == id }) { await model.end(r, session) }
        case .remove: await model.remove(userId, session)
        }
    }

    /// Debounced by `task(id:)`: a new letter cancels the wait for the last.
    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= minLetters else {
            results = []
            searched = false
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled, let client = await session.client() else { return }
        do {
            results = try await client.searchPlayers(query: .init(q: q)).ok.body.json.data
            failed = false
        } catch {
            if !Task.isCancelled { failed = true }
        }
        searched = true
    }
}
