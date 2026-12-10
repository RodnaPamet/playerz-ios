import PlayerzAPI
import SwiftUI

/// The host's sheet for one player on the lineup (projectZ#750): the shirt
/// number, the captain's mark, moving them to another position, or freeing
/// this one.
struct LineupSlotSheet: View {
    let marker: Components.Schemas.LineupMarker
    let setNumber: (Int?) -> Void
    let setCaptain: (Bool) -> Void
    let move: () -> Void
    let free: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var number: String
    @State private var captain: Bool

    init(
        marker: Components.Schemas.LineupMarker,
        setNumber: @escaping (Int?) -> Void,
        setCaptain: @escaping (Bool) -> Void,
        move: @escaping () -> Void,
        free: @escaping () -> Void
    ) {
        self.marker = marker
        self.setNumber = setNumber
        self.setCaptain = setCaptain
        self.move = move
        self.free = free
        _number = State(initialValue: marker.number.map(String.init) ?? "")
        _captain = State(initialValue: marker.captain)
    }

    var body: some View {
        BrandDarkSheet(
            title: marker.person?.name ?? String(localized: "messages.unnamed"),
            subtitle: PositionText.long(marker.code)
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

            Button(String(localized: "lineup.move"), action: startMove)
                .buttonStyle(.brandSecondary)
            Button(String(localized: "lineup.free"), role: .destructive, action: freeIt)
                .buttonStyle(.brandSecondary)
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

    private func freeIt() {
        free()
        dismiss()
    }

    /// The number as typed: 1–99 sets it, empty takes it off.
    private func done() {
        let typed = Int(number)
        if typed != marker.number { setNumber(typed.flatMap { (1...99).contains($0) ? $0 : nil }) }
        dismiss()
    }
}
