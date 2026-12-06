import PlayerzAPI
import SwiftUI

/// «Покани за игри» on top of «Предстоящи»: each invitation as a card, and
/// the refusal of the last answer, if there was one.
struct GameInvitationsSection: View {
    let model: GameInvitationsModel
    @Bindable var session: SessionModel
    /// After a yes: the game is one of the person's bookings now.
    let accepted: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            StatsSectionTitle(String(localized: "invitations.title"), systemImage: "envelope.open")
            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(Theme.Palette.danger)
            }
            ForEach(model.items, id: \.invitationId) { invitation in
                GameInvitationCard(
                    invitation: invitation,
                    session: session,
                    busy: model.busy == invitation.invitationId
                ) { yes in
                    answer(invitation, yes)
                }
            }
        }
    }

    private func answer(_ invitation: Components.Schemas.MyGameInvitation, _ yes: Bool) {
        Task {
            if await model.answer(invitation, accept: yes, session) { accepted() }
        }
    }
}
