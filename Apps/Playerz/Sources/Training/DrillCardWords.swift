import PlayerzAPI
import SwiftUI

/// A card's words: the title, «8 мин · лесно», and «С партньор» on a drill for two.
struct DrillCardWords: View {
    let drill: Components.Schemas.Drill

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(drill.title)
                .font(Theme.Typography.rowTitle)
                .foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)
            Text(DrillText.meta(drill))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if drill.partner {
                BrandBadge(DrillText.partner)
                    .padding(.top, 2)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
