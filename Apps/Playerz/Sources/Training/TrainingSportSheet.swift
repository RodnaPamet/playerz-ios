import SwiftUI

/// «Тренировка»'s sport sheet: the sports with drills, which «Прогрес» may
/// not have. Picking one closes the sheet and loads its drills.
struct TrainingSportSheet: View {
    let model: DrillsModel
    @Binding var isPresented: Bool

    var body: some View {
        BrandDarkSheet(
            title: String(localized: "stats.sport.title"),
            subtitle: String(localized: "training.sport.subtitle")
        ) {
            ForEach(model.sports, id: \.self) { sport in
                BrandSheetRow(
                    title: GameText.sport(sport),
                    systemImage: GameSport.symbol(sport),
                    isSelected: model.sport == sport
                ) {
                    pick(sport)
                }
            }
        }
    }

    private func pick(_ sport: String) {
        isPresented = false
        model.picked = sport
    }
}
