import SwiftUI

/// «Свободно място» in «Добави в играта»: the place goes up in Игри, where
/// anybody may ask to join and the host answers.
struct AddToGameVacant: View {
    let post: () -> Void

    var body: some View {
        Text(String(localized: "addToGame.vacantText"))
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.85))
        Button(action: post) {
            Label(String(localized: "addToGame.postVacant"), systemImage: "person.fill.questionmark")
                .labelStyle(.brandPill)
        }
        .buttonStyle(.brandPrimary)
    }
}
