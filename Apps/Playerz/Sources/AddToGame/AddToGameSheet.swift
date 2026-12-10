import PlayerzAPI
import SwiftUI

/// The «+» on an empty place of the hosted game (owner 2026-12-06,
/// playerz-ios#134): pick from the close circle, from the people played with
/// lately (games others hosted too), or by name, or post the place as free
/// in Игри.
///
/// A circle member or a co-player goes on the booking at once. A player found
/// by name who is neither gets an invitation (projectZ#742): their place is
/// held until they answer.
struct AddToGameSheet: View {
    let bookingId: String
    let freePlaces: Int
    /// Whether one more place may be posted as free in Игри.
    let canPostVacant: Bool
    @Bindable var session: SessionModel
    let postVacant: () -> Void
    /// Somebody went on the booking (not an invitation): a lineup puts them
    /// on the position the host tapped (projectZ#750).
    var onAdded: ((String) -> Void)?

    enum Tab: Hashable { case circle, recent, search, vacant }

    @Environment(\.dismiss) private var dismiss
    @State private var tab: Tab = Self.firstTab

    /// «Кръг», or a DEBUG launch's tab (`PLAYERZ_ADD_TO_GAME`). A function, not
    /// a `switch` in the initializer: Xcode 27's `@State` macro refuses that.
    private static var firstTab: Tab {
        switch DebugLaunch.addToGame {
        case "recent": .recent
        case "search": .search
        case "vacant": .vacant
        default: .circle
        }
    }
    @State private var model = AddToGameModel()

    var body: some View {
        BrandDarkSheet(
            title: String(localized: "addToGame.title"),
            subtitle: String(localized: "addToGame.subtitle \(max(0, freePlaces - model.placed))")
        ) {
            BrandChipRow {
                BrandChip(String(localized: "addToGame.tab.circle"), isSelected: tab == .circle) { tab = .circle }
                BrandChip(String(localized: "addToGame.tab.recent"), isSelected: tab == .recent) { tab = .recent }
                BrandChip(String(localized: "addToGame.tab.search"), isSelected: tab == .search) { tab = .search }
                if canPostVacant {
                    BrandChip(String(localized: "addToGame.tab.vacant"), isSelected: tab == .vacant) { tab = .vacant }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(String(localized: "addToGame.tabs"))
            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(Theme.Palette.danger)
            }
            switch tab {
            case .circle:
                AddToGameList(
                    people: model.circle,
                    loaded: model.loaded,
                    empty: String(localized: "addToGame.circleEmpty"),
                    model: model,
                    session: session,
                    act: add
                )
            case .recent:
                AddToGameList(
                    people: model.recent,
                    loaded: model.loaded,
                    empty: String(localized: "myBookings.players.recentEmpty"),
                    model: model,
                    session: session,
                    act: add
                )
            case .search:
                AddToGameSearch(model: model, session: session, act: add)
            case .vacant:
                AddToGameVacant(post: post)
            }
            Button(String(localized: "common.done"), action: close)
                .buttonStyle(.brandSecondary)
                .padding(.top, Theme.Spacing.s)
        }
        .task {
            model.onAdded = onAdded
            await model.load(bookingId: bookingId, session)
        }
    }

    private func add(_ person: AddToGameModel.Person) {
        Task { await model.place(person, bookingId: bookingId, session) }
    }

    private func post() {
        postVacant()
        dismiss()
    }

    private func close() {
        dismiss()
    }
}
