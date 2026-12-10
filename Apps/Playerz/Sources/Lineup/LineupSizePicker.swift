import SwiftUI

/// «За колко играчи е играта?» (projectZ#750): the sizes the pitch holds, as
/// big buttons. The first step of looking for players on a football booking.
struct LineupSizePicker: View {
    let formats: [Int]
    let busy: Bool
    let pick: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Text(String(localized: "lineup.size.title"))
                .font(Theme.Typography.rowTitle)
            Text(String(localized: "lineup.size.hint"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: Theme.Spacing.s) {
                ForEach(formats, id: \.self) { n in
                    Button {
                        pick(n)
                    } label: {
                        VStack(spacing: 2) {
                            Text("\(n)×\(n)").font(.title2.weight(.heavy))
                            Text(String(localized: "lineup.size.players \(n * 2)"))
                                .font(.caption)
                        }
                        .frame(maxWidth: .infinity, minHeight: 64)
                    }
                    .buttonStyle(.brandSecondary)
                    .disabled(busy)
                }
            }
        }
    }
}
