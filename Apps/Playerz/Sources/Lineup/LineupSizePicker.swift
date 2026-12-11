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
                        // One line each, whatever the width: «11×11» wrapped (owner 2026-12-11).
                        VStack(spacing: 0) {
                            Text("\(n)×\(n)")
                                .font(.headline.weight(.heavy))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text(String(localized: "lineup.size.players \(n * 2)"))
                                .font(.caption2)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(Theme.Palette.accentText)
                        .padding(.horizontal, Theme.Spacing.s)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Capsule().strokeBorder(Theme.Palette.accentText, lineWidth: 1.5))
                        .contentShape(.capsule)
                    }
                    // Not the brand pill: its 24 pt sides left «11×11» no room in a third of the row.
                    .buttonStyle(.plain)
                    .disabled(busy)
                }
            }
        }
    }
}
