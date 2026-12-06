import SwiftUI

/// «Търси» in «Добави в играта»: anybody by name. Somebody the host knows is
/// added; anybody else is invited, and their place held until they answer.
struct AddToGameSearch: View {
    let model: AddToGameModel
    @Bindable var session: SessionModel
    let act: (AddToGameModel.Person) -> Void

    @State private var query = DebugLaunch.circleSearch ?? ""

    var body: some View {
        PlayerSearchField(query: $query)
            .padding(.horizontal, -Theme.Spacing.l)
            .task(id: query) { await model.search(query, session) }
        Text(String(localized: "addToGame.inviteNote"))
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.72))
        if query.trimmingCharacters(in: .whitespaces).count < 2 {
            EmptyView()
        } else if model.searchFailed {
            Text(String(localized: "messages.search.failed"))
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
        } else if model.searched && model.results.isEmpty {
            Text(String(localized: "messages.search.none"))
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
        } else {
            ForEach(model.results) { person in
                AddToGameRow(
                    person: person,
                    knows: model.knows(person.userId),
                    outcome: model.outcomes[person.userId],
                    working: model.working != nil,
                    session: session
                ) {
                    act(person)
                }
            }
        }
    }
}
