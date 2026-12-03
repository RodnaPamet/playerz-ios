import PlayerzAPI
import SwiftUI

/// A drill's level · minutes · what it needs · the partner, as small
/// capsules (SF Symbols and words). VoiceOver reads them as one sentence.
struct DrillFacts: View {
    let drill: Components.Schemas.Drill
    let sport: String

    var body: some View {
        ChipFlow {
            VenueFactChip(text: DrillText.chip(DrillText.level(drill.level)), systemImage: DrillText.levelSymbol(drill.level))
            VenueFactChip(text: DrillText.minutes(drill.minutes), systemImage: "clock")
            ForEach(Drills.shownEquipment(drill.equipment), id: \.self) { item in
                VenueFactChip(
                    text: DrillText.chip(DrillText.equipment(item)),
                    systemImage: DrillText.equipmentSymbol(item, sport: sport)
                )
            }
            if drill.partner {
                VenueFactChip(text: DrillText.partner, systemImage: "person.2.fill")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DrillText.facts(drill))
    }
}
