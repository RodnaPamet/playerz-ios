import SwiftUI

/// One player on «Кръг» or its search: picture and name, opening their card,
/// and the row's own buttons at the end, or under the name when `stacked`
/// (a request's two buttons, each the half of the row).
struct CirclePersonRow<Actions: View>: View {
    let name: String?
    let avatarUrl: String?
    let userId: String
    @Bindable var session: SessionModel
    var stacked = false
    @ViewBuilder let actions: Actions

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the accessibility sizes the buttons go under the name instead of cutting it.
        let layout = stacked || typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.s))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.m))
        layout {
            NavigationLink(value: ProfileView.Route.player(userId)) {
                HStack(spacing: Theme.Spacing.m) {
                    if !typeSize.isAccessibilitySize {
                        BrandAvatar(name: name, url: session.mediaURL(avatarUrl))
                    }
                    Text(name ?? String(localized: "messages.unnamed"))
                        .font(Theme.Typography.rowTitle)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // Beside the name, the buttons keep their width and the name wraps.
            HStack(spacing: Theme.Spacing.s) { actions }
                .fixedSize(horizontal: !(stacked || typeSize.isAccessibilitySize), vertical: false)
        }
        .padding(Theme.Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCardSurface()
    }
}
