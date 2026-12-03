import PlayerzAPI
import SwiftUI

/// A drill's animation (playerz-ios#130): `DrillDrawing` in a Canvas, 16:9,
/// on the dark stage in both themes. A TimelineView draws a new frame only
/// while the clock plays, the stage is on screen and the app is active;
/// otherwise it holds the frame on show. VoiceOver reads it as one image.
struct DrillStage: View {
    let animation: DrillMotion.Animation
    let clock: DrillMotion.Clock
    /// «Анимация: <title>».
    let label: String
    /// The shortest time between frames; nil is the display's own pace.
    var minimumInterval: Double?

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.displayScale) private var displayScale
    /// Inside the scroll view's visible part.
    @State private var onScreen = true
    /// Between onAppear and onDisappear: a screen pushed over it hides it.
    @State private var shown = false

    private var running: Bool {
        clock.playing && onScreen && shown && scenePhase == .active
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: minimumInterval, paused: !running)) { context in
            let frame = animation.frame(at: clock.time(at: context.date))
            Canvas(opaque: true) { gc, size in
                DrillDrawing(animation: animation, frame: frame, size: size, displayScale: displayScale).draw(in: &gc)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .onGeometryChange(for: Bool.self) { proxy in
            guard let visible = proxy.bounds(of: .scrollView) else { return true }
            return visible.intersects(CGRect(origin: .zero, size: proxy.size))
        } action: { onScreen = $0 }
        .onAppear { shown = true }
        .onDisappear { shown = false }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isImage)
    }
}
