import SwiftUI

/// «Кръг» or «Скорошни» in «Добави в играта»: the people, or why there are none.
struct AddToGameList: View {
    let people: [AddToGameModel.Person]
    let loaded: Bool
    let empty: String
    let model: AddToGameModel
    @Bindable var session: SessionModel
    let act: (AddToGameModel.Person) -> Void

    var body: some View {
        if !loaded {
            ProgressView().frame(maxWidth: .infinity)
        } else if people.isEmpty {
            Text(empty)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
        } else {
            ForEach(people) { person in
                AddToGameRow(
                    person: person,
                    knows: true,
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
