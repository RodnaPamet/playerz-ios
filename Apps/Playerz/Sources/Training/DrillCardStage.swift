import PlayerzAPI
import SwiftUI

/// A card's animation, looping (`DrillLoop`); for a drill whose animation
/// cannot be drawn, the stage's colour with the sport's symbol.
struct DrillCardStage: View {
    let item: TrainingDrill
    let sport: String

    var body: some View {
        Group {
            if let animation = item.animation {
                DrillLoop(animation: animation, label: DrillText.animation(item.drill.title))
            } else {
                Color(hex: DrillMotion.Colors.stage)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay {
                        Image(systemName: GameSport.symbol(sport))
                            .font(.title2)
                            .foregroundStyle(Theme.Palette.muted)
                    }
            }
        }
        .clipShape(.rect(cornerRadius: Theme.Radius.tile))
    }
}
