import PlayerzAPI
import SwiftUI

/// A member of the circle: their card on a tap, and «Махни от кръга» behind
/// «…», asked once more before it goes.
struct CircleMemberRow: View {
    let member: Components.Schemas.CircleMember
    @Bindable var session: SessionModel
    let remove: () -> Void

    @State private var confirming = false

    var body: some View {
        CirclePersonRow(name: member.name, avatarUrl: member.avatarUrl, userId: member.userId, session: session) {
            Menu(String(localized: "circle.more \(member.name ?? "")"), systemImage: "ellipsis") {
                Button(String(localized: "circle.remove"), systemImage: "person.badge.minus", role: .destructive) {
                    confirming = true
                }
            }
            .labelStyle(.iconOnly)
            .frame(minWidth: Theme.minTarget, minHeight: Theme.minTarget)
            .contentShape(.rect)
            .confirmationDialog(
                String(localized: "circle.remove.confirm \(member.name ?? "")"),
                isPresented: $confirming,
                titleVisibility: .visible
            ) {
                Button(String(localized: "circle.remove"), role: .destructive, action: remove)
                Button(String(localized: "common.cancel"), role: .cancel) {}
            }
        }
    }
}
