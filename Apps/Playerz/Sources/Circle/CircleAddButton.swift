import SwiftUI

/// «Добави играч»: the search to add, on Профил's NavigationStack.
struct CircleAddButton: View {
    var body: some View {
        NavigationLink(value: ProfileView.Route.circleSearch) {
            Label(String(localized: "circle.add"), systemImage: "person.badge.plus")
                .labelStyle(.brandPill)
        }
        .buttonStyle(.brandPrimary)
    }
}
