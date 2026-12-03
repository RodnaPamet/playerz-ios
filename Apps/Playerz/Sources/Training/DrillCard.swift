import PlayerzAPI
import SwiftUI

/// One drill as the owner's mockup sets it: the looping animation on the
/// left, about 45 % of the card, the title and «8 мин · лесно» on the right,
/// and «С партньор» on a drill for two. At the accessibility sizes the
/// animation goes on top, full width. VoiceOver reads the card as one
/// element: the title, then the level, the minutes and the partner.
struct DrillCard: View {
    let item: TrainingDrill
    let sport: String

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // One layout that changes, not two branches: the animation keeps its
        // place in the loop when the text size crosses into the accessibility sizes.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.m))
            : AnyLayout(DrillCardRow(spacing: Theme.Spacing.m))
        layout {
            DrillCardStage(item: item, sport: sport)
            DrillCardWords(drill: item.drill)
        }
        .padding(Theme.Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCardSurface()
        .contentShape(.rect(cornerRadius: Theme.Radius.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.drill.title)
        .accessibilityValue(DrillText.spoken(item.drill))
    }
}
