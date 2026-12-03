import PlayerzAPI
import SwiftUI

/// A card's animation: it loops by itself from the poster on, and holds the
/// poster under Reduce Motion (no autoplay anywhere).
struct DrillLoop: View {
    let animation: DrillMotion.Animation
    let label: String

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var looping: DrillMotion.Clock

    init(animation: DrillMotion.Animation, label: String) {
        self.animation = animation
        self.label = label
        _looping = State(initialValue: DrillMotion.Clock(at: animation.posterTime, playing: true))
    }

    private var clock: DrillMotion.Clock {
        DrillPlayback.autoplays(reduceMotion: systemReduceMotion) ? looping : DrillPlayback.still(animation)
    }

    var body: some View {
        // Sixty frames a second is plenty on a card, on a 120 Hz screen too.
        DrillStage(animation: animation, clock: clock, label: label, minimumInterval: 1.0 / 60)
    }
}
