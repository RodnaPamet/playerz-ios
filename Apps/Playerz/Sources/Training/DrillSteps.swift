import SwiftUI

/// A drill's numbered steps. `current`, the step the animation shows while
/// it plays, is marked: the accent number, a quiet violet row, and the
/// selected trait for VoiceOver.
struct DrillSteps: View {
    let steps: [String]
    let current: Int?

    @Environment(\.accessibilityDifferentiateWithoutColor) private var withoutColor

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, text in
                let marked = index == current
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.m) {
                    Text(verbatim: "\(index + 1)")
                        .font(.subheadline.weight(.heavy))
                        .monospacedDigit()
                        .foregroundStyle(marked ? Theme.Palette.onAccent : Color.primary)
                        .frame(minWidth: 28, minHeight: 28)
                        .background(marked ? Theme.Palette.accentFill : Theme.Palette.chipIdle, in: .circle)
                    Text(text)
                        .font(.body)
                        // Not colour alone, when asked: the step on show is also bolder.
                        .fontWeight(marked && withoutColor ? .semibold : nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(Theme.Spacing.s)
                .background(marked ? Theme.Palette.selectedFill : .clear, in: .rect(cornerRadius: Theme.Radius.row))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.Radius.row)
                        .strokeBorder(marked ? Theme.Palette.selectedEdge : .clear, lineWidth: 1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(marked ? .isSelected : [])
            }
        }
    }
}
