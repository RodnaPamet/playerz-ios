import SwiftUI

/// The one circle button for a player: ask, cancel the request, accept
/// theirs, or (in the circle already) remove them, behind a menu.
struct CircleStateButton: View {
    enum Action { case ask, accept(String), cancel(String), remove }

    let state: CircleState
    /// A row's small button, or the card's full-width one.
    var compact = false
    let act: (Action) -> Void

    var body: some View {
        switch state {
        // A row's one action is the accent; on the card «Пиши» is, and this is outlined.
        case .none where compact:
            Button(String(localized: "circle.state.askShort")) { act(.ask) }
                .buttonStyle(.brandPrimary(fullWidth: false))
        case .none:
            Button { act(.ask) } label: {
                pill(String(localized: "circle.state.ask"), systemImage: "person.badge.plus")
            }
            .buttonStyle(.brandSecondary)
        case let .incoming(id):
            Button(String(localized: "circle.accept")) { act(.accept(id)) }
                .buttonStyle(.brandPrimary(fullWidth: !compact))
        case let .requested(id):
            Menu {
                Button(String(localized: "circle.cancelRequest"), role: .destructive) { act(.cancel(id)) }
            } label: {
                pill(
                    compact ? String(localized: "circle.state.requestedShort") : String(localized: "circle.state.requested"),
                    systemImage: "paperplane"
                )
            }
            .buttonStyle(.brandSecondary(fullWidth: !compact))
        case .member:
            Menu {
                Button(String(localized: "circle.remove"), systemImage: "person.badge.minus", role: .destructive) {
                    act(.remove)
                }
            } label: {
                pill(
                    compact ? String(localized: "circle.state.memberShort") : String(localized: "circle.state.member"),
                    systemImage: "checkmark"
                )
            }
            .buttonStyle(.brandSecondary(fullWidth: !compact))
        }
    }

    /// The card's label carries the icon; a row's has no room for it.
    @ViewBuilder private func pill(_ title: String, systemImage: String) -> some View {
        if compact {
            Text(title)
        } else {
            Label(title, systemImage: systemImage).labelStyle(.brandPill)
        }
    }
}
