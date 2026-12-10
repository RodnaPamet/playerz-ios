import PlayerzAPI
import SwiftUI

/// The owner's sheet for one player of a saved team (projectZ#751): the
/// number, the captain's mark, moving them, the bench, or off the team.
struct TeamPlayerSheet: View {
    let player: Components.Schemas.TeamPlayer
    let setNumber: (Int?) -> Void
    let setCaptain: (Bool) -> Void
    let move: () -> Void
    let toBench: () -> Void
    let remove: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var number: String
    @State private var captain: Bool

    init(
        player: Components.Schemas.TeamPlayer,
        setNumber: @escaping (Int?) -> Void,
        setCaptain: @escaping (Bool) -> Void,
        move: @escaping () -> Void,
        toBench: @escaping () -> Void,
        remove: @escaping () -> Void
    ) {
        self.player = player
        self.setNumber = setNumber
        self.setCaptain = setCaptain
        self.move = move
        self.toBench = toBench
        self.remove = remove
        _number = State(initialValue: player.number.map(String.init) ?? "")
        _captain = State(initialValue: player.captain)
    }

    var body: some View {
        BrandDarkSheet(
            title: player.name ?? String(localized: "messages.unnamed"),
            subtitle: player.code.map(PositionText.long) ?? String(localized: "teams.bench")
        ) {
            HStack(spacing: Theme.Spacing.m) {
                Text(String(localized: "lineup.number"))
                    .foregroundStyle(.white)
                Spacer()
                TextField("—", text: $number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 64)
                    .onChange(of: number) { _, typed in
                        number = String(typed.filter(\.isNumber).prefix(2))
                    }
            }
            .padding(Theme.Spacing.m)
            .background(Theme.Palette.sheetRow, in: .rect(cornerRadius: Theme.Radius.row))

            Toggle(String(localized: "lineup.captain"), isOn: $captain)
                .tint(Theme.Palette.accentFill)
                .foregroundStyle(.white)
                .padding(Theme.Spacing.m)
                .background(Theme.Palette.sheetRow, in: .rect(cornerRadius: Theme.Radius.row))
                .onChange(of: captain) { _, on in captainChanged(on) }

            Button(player.index == nil ? String(localized: "teams.place") : String(localized: "lineup.move"), action: startMove)
                .buttonStyle(.brandSecondary)
            if player.index != nil {
                Button(String(localized: "teams.toBench"), action: bench)
                    .buttonStyle(.brandSecondary)
            }
            if !player.isYou {
                Button(String(localized: "teams.remove"), role: .destructive, action: removeIt)
                    .buttonStyle(.brandSecondary)
            }
            Button(String(localized: "common.done"), action: done)
                .buttonStyle(.brandPrimary)
                .padding(.top, Theme.Spacing.s)
        }
    }

    private func captainChanged(_ on: Bool) {
        setCaptain(on)
        dismiss()
    }

    private func startMove() {
        move()
        dismiss()
    }

    private func bench() {
        toBench()
        dismiss()
    }

    private func removeIt() {
        remove()
        dismiss()
    }

    /// The number as typed: 1–99 sets it, empty takes it off.
    private func done() {
        let typed = Int(number)
        if typed != player.number { setNumber(typed.flatMap { (1...99).contains($0) ? $0 : nil }) }
        dismiss()
    }
}
