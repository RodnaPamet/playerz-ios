import PlayerzAPI
import SwiftUI

/// One invitation on «Резервации»: who invites, the game, until when to
/// answer, and «Приеми» / «Откажи», each half of the card.
struct GameInvitationCard: View {
    let invitation: Components.Schemas.MyGameInvitation
    @Bindable var session: SessionModel
    let busy: Bool
    let answer: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            HStack(spacing: Theme.Spacing.m) {
                BrandAvatar(name: invitation.inviter.name, url: session.mediaURL(invitation.inviter.avatarUrl))
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "invitations.from \(inviterName)"))
                        .font(Theme.Typography.rowTitle)
                    Text(GameText.sport(invitation.sport))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Label(
                    "\(GameText.day(invitation.startTs, timezone: invitation.timezone)) · \(GameText.hours(invitation.startTs, invitation.endTs, timezone: invitation.timezone))",
                    systemImage: "calendar"
                )
                Label("\(invitation.venueName) · \(invitation.courtName)", systemImage: "mappin.and.ellipse")
                Label(
                    String(localized: "invitations.players \(invitation.playersCount) \(invitation.capacity)"),
                    systemImage: "person.2"
                )
            }
            .font(.subheadline)
            Text(String(localized: "invitations.answerBy \(GameText.when(invitation.answerBy, timezone: invitation.timezone))"))
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack(spacing: Theme.Spacing.s) {
                Button(String(localized: "invitations.accept")) { answer(true) }
                    .buttonStyle(.brandPrimary)
                Button(String(localized: "invitations.decline")) { answer(false) }
                    .buttonStyle(.brandSecondary)
            }
            .disabled(busy)
        }
        .padding(Theme.Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCardSurface()
    }

    private var inviterName: String {
        invitation.inviter.name ?? String(localized: "games.organiserUnknown")
    }
}
