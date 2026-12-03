import PlayerzAPI
import SwiftUI

/// One drill (playerz-ios#130): the animation full width with play, pause
/// and «Бавно» (half speed); while it plays, the step it shows is marked in
/// «Стъпки» (the animation's cues). Then the level, the minutes, what is
/// needed and the partner; «Цел», «Стъпки», «Съвети», and «Безопасност»
/// when the drill has a safety note.
struct DrillDetailView: View {
    let item: TrainingDrill
    let sport: String

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// The poster until the drawing starts: at once, unless Reduce Motion is
    /// on (then only when asked).
    @State private var clock: DrillMotion.Clock
    /// The step the animation shows while it plays.
    @State private var step: Int?
    /// Set when the screen first shows: coming back to it (another tab and
    /// back) keeps a drawing the person paused paused.
    @State private var started = false

    private var drill: Components.Schemas.Drill { item.drill }

    init(item: TrainingDrill, sport: String) {
        self.item = item
        self.sport = sport
        _clock = State(initialValue: item.animation.map(DrillPlayback.still) ?? DrillMotion.Clock(at: 0, playing: false))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                if let animation = item.animation {
                    VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                        DrillStage(animation: animation, clock: clock, label: DrillText.animation(drill.title))
                            .clipShape(.rect(cornerRadius: Theme.Radius.card))
                        DrillControls(clock: $clock)
                    }
                }
                DrillFacts(drill: drill, sport: sport)
                StatsSection(String(localized: "training.goal"), systemImage: "scope") {
                    Text(drill.goal)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                StatsSection(String(localized: "training.steps"), systemImage: "list.number") {
                    DrillSteps(steps: drill.steps, current: step)
                }
                if !drill.tips.isEmpty {
                    StatsSection(String(localized: "training.tips"), systemImage: "lightbulb") {
                        DrillTips(tips: drill.tips)
                    }
                }
                if let safety = drill.safety {
                    StatsSection(String(localized: "training.safety"), systemImage: "exclamationmark.shield") {
                        Text(safety)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.bottom, Theme.Spacing.xl)
        }
        .brandPage()
        // Hidden with the system bar, but still what a pushed screen's back button says.
        .navigationTitle(drill.title)
        .brandHeader(.back(drill.title))
        .onAppear(perform: start)
        // Asleep while the app is in the background: nothing on screen to follow.
        .task(id: CueWatch(clock: clock, awake: scenePhase != .background)) { await followCues() }
        // Turned on while the drill plays: it stops where it is.
        .onChange(of: systemReduceMotion) { _, on in
            if on { clock.pause() }
        }
    }

    /// The drawing starts by itself unless Reduce Motion is on.
    private func start() {
        guard !started else { return }
        started = true
        if item.animation != nil, DrillPlayback.autoplays(reduceMotion: systemReduceMotion) {
            clock.play()
        }
    }

    /// The step on show while the animation plays, changed at each cue: the
    /// task sleeps until the next one, and starts again whenever the clock
    /// changes (play, pause, speed).
    private func followCues() async {
        guard let animation = item.animation, animation.cues?.isEmpty == false, clock.playing, scenePhase != .background else {
            step = nil
            return
        }
        let reduceMotion = DrillPlayback.reduceMotion(systemReduceMotion)
        while !Task.isCancelled {
            let now = Date.now
            let shown = DrillMotion.step(animation, at: clock.time(at: now))
            if shown != step {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { step = shown }
            }
            guard let wait = DrillMotion.untilNextCue(animation, after: clock.time(at: now)) else { return }
            try? await Task.sleep(for: .seconds(wait / clock.speed + 0.01))
        }
    }

    /// What the cue-following task restarts on: the clock (play, pause,
    /// speed) and whether the app is in the background.
    private struct CueWatch: Hashable {
        let clock: DrillMotion.Clock
        let awake: Bool
    }
}
