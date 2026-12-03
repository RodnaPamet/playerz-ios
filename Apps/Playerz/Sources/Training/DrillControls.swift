import PlayerzAPI
import SwiftUI

/// Play or pause, and «Бавно»: the drill's animation at half speed. Chips,
/// on as many lines as the text size needs.
struct DrillControls: View {
    @Binding var clock: DrillMotion.Clock

    var body: some View {
        ChipFlow {
            BrandChip(
                String(localized: clock.playing ? "training.pause" : "training.play"),
                systemImage: clock.playing ? "pause.fill" : "play.fill",
                isSelected: false,
                action: playOrPause
            )
            BrandChip(String(localized: "training.slow"), systemImage: "tortoise", isSelected: clock.speed < 1, action: toggleSlow)
        }
    }

    private func playOrPause() {
        if clock.playing { clock.pause() } else { clock.play() }
    }

    private func toggleSlow() {
        clock.setSpeed(clock.speed < 1 ? 1 : 0.5)
    }
}
