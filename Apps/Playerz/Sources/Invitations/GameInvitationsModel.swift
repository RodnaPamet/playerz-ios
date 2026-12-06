import Foundation
import Observation
import PlayerzAPI

/// The invitations to games waiting for the person's answer (projectZ#742):
/// a host who found them by name holds a place for them until they say yes
/// or no, or until the club's cutoff. Shown on top of «Резервации».
@MainActor
@Observable
final class GameInvitationsModel {
    private(set) var items: [Components.Schemas.MyGameInvitation] = []
    /// The invitation an answer is running for: its buttons wait.
    private(set) var busy: String?
    var problem: String?

    func load(_ session: SessionModel) async {
        guard let client = await session.client(),
              let fresh = try? await client.listMyGameInvitations().ok.body.json.data
        else { return }
        items = fresh
    }

    /// Answers whether the person is now on the game.
    @discardableResult
    func answer(
        _ invitation: Components.Schemas.MyGameInvitation,
        accept: Bool,
        _ session: SessionModel
    ) async -> Bool {
        guard let client = await session.client() else { return false }
        busy = invitation.invitationId
        problem = nil
        defer { busy = nil }
        let path = Operations.acceptGameInvitation.Input.Path(id: invitation.invitationId)
        do {
            let code: String?
            if accept {
                let response = try await client.acceptGameInvitation(path: path)
                code = apiErrorCode(response)
                if code == "PHONE_REQUIRED" { await session.notice(refusal: code) }
            } else {
                let response = try await client.declineGameInvitation(path: .init(id: invitation.invitationId))
                code = apiErrorCode(response)
            }
            if let code { problem = InvitationText.error(code) }
            await load(session)
            return accept && code == nil
        } catch {
            problem = InvitationText.error(nil)
            return false
        }
    }
}
