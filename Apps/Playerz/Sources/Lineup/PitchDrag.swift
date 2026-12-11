import SwiftUI

/// Dragging a player across a drawn pitch (owner 2026-12-11): the marker
/// follows the finger and, let go, lands on the nearest place within reach.
/// A short touch is still a tap.
struct PitchDrag: ViewModifier {
    let id: String
    let origin: CGPoint
    /// The places a marker can land on, by id, where they are drawn.
    let targets: [(id: String, point: CGPoint)]
    /// How near a place the finger must be let go.
    let reach: CGFloat
    @Binding var dragging: String?
    @Binding var offset: CGSize
    let dropped: (_ target: String) -> Void

    func body(content: Content) -> some View {
        content
            .offset(dragging == id ? offset : .zero)
            .zIndex(dragging == id ? 1 : 0)
            .highPriorityGesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        dragging = id
                        offset = value.translation
                    }
                    .onEnded { value in
                        let end = CGPoint(x: origin.x + value.translation.width, y: origin.y + value.translation.height)
                        let nearest = targets
                            .filter { $0.id != id }
                            .min { distance($0.point, end) < distance($1.point, end) }
                        dragging = nil
                        offset = .zero
                        if let nearest, distance(nearest.point, end) <= reach { dropped(nearest.id) }
                    }
            )
            .sensoryFeedback(.selection, trigger: dragging == id)
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }
}

/// `PitchDrag` only where dragging is allowed: anywhere else the marker is left alone.
struct DragIf: ViewModifier {
    let enabled: Bool
    let drag: PitchDrag

    func body(content: Content) -> some View {
        if enabled { content.modifier(drag) } else { content }
    }
}
