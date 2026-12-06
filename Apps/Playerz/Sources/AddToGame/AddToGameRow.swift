import SwiftUI

/// One person in «Добави в играта»: picture, name, and «Добави» or «Покани»,
/// or what came of it.
struct AddToGameRow: View {
    let person: AddToGameModel.Person
    let knows: Bool
    let outcome: AddToGameModel.Outcome?
    let working: Bool
    @Bindable var session: SessionModel
    let act: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the accessibility sizes the button goes under the name instead of cutting it.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.s))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.m))
        layout {
            HStack(spacing: Theme.Spacing.m) {
                if !typeSize.isAccessibilitySize {
                    BrandAvatar(name: person.name, url: session.mediaURL(person.avatarUrl))
                }
                Text(person.name ?? String(localized: "messages.unnamed"))
                    .font(Theme.Typography.rowTitle)
                    .foregroundStyle(.white)
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            switch outcome {
            case .added:
                Label(String(localized: "myBookings.players.added"), systemImage: "checkmark.circle.fill")
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .foregroundStyle(Theme.Palette.accentFill)
                    .frame(minWidth: Theme.minTarget, minHeight: Theme.minTarget)
            case .invited:
                Label(String(localized: "addToGame.invited"), systemImage: "clock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.Palette.accentText)
                    .frame(minHeight: Theme.minTarget)
            case .none:
                Button(knows ? String(localized: "addToGame.add") : String(localized: "addToGame.invite"), action: act)
                    .buttonStyle(.brandSecondary(fullWidth: false))
                    .fixedSize()
                    .disabled(working)
            }
        }
        .padding(Theme.Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Palette.sheetRow, in: .rect(cornerRadius: Theme.Radius.row))
    }
}
