import PlayerzAPI
import SwiftUI

/// A lineup on its pitch (projectZ#750): side A at the bottom, side B at the
/// top, each marker where its formation puts it. A tap on a marker is the
/// caller's to answer: the host arranges, a player in Игри asks for a «?».
struct LineupPitchView: View {
    let lineup: Components.Schemas.Lineup
    let picture: (String?) -> URL?
    /// The marker being moved, drawn lifted.
    var selected: String?
    let tap: ((Components.Schemas.LineupMarker) -> Void)?
    /// The host's: a player dragged onto another place (owner 2026-12-11).
    var drop: ((_ dragged: Components.Schemas.LineupMarker, _ onto: Components.Schemas.LineupMarker) -> Void)?

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @State private var dragging: String?
    @State private var dragOffset: CGSize = .zero

    /// Pitch width over height, as a real one stands.
    private let aspect: CGFloat = 0.72

    var body: some View {
        GeometryReader { geo in
            let field = geo.size
            // Where the drawn lines are: the canvas keeps a margin round them.
            let inset = CGRect(origin: .zero, size: field).insetBy(dx: field.width * 0.05, dy: field.height * 0.03)
            let place = { (m: Components.Schemas.LineupMarker) in
                CGPoint(x: inset.minX + inset.width * m.x, y: inset.maxY - inset.height * m.y)
            }
            ZStack(alignment: .topLeading) {
                LineupPitch()
                ForEach(lineup.markers, id: \.slotId) { marker in
                    let kit = LineupKit(marker.side == .A ? lineup.kitA : lineup.kitB)
                    let point = place(marker)
                    let face = LineupMarkerView(
                        marker: PitchMarker(marker),
                        kit: kit,
                        side: markerSide,
                        picture: picture,
                        selected: selected == marker.slotId
                    )
                    // Read-only, a plain marker: a disabled button would draw it dimmed.
                    Group {
                        if let tap {
                            Button { tap(marker) } label: { face }
                                .buttonStyle(.plain)
                        } else {
                            face
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(label(marker))
                    .accessibilityAddTraits(tap == nil ? [] : .isButton)
                    .modifier(DragIf(
                        enabled: drop != nil && marker.kind == "PLAYER",
                        drag: PitchDrag(
                            id: marker.slotId,
                            origin: point,
                            targets: lineup.markers.map { ($0.slotId, place($0)) },
                            reach: markerSide * 1.1,
                            dragging: $dragging,
                            offset: $dragOffset
                        ) { target in
                            if let onto = lineup.markers.first(where: { $0.slotId == target }) { drop?(marker, onto) }
                        }
                    ))
                    .position(point)
                }
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
        .clipShape(.rect(cornerRadius: Theme.Radius.tile))
    }

    /// Smaller as the game grows, larger with Dynamic Type, within reason.
    private var markerSide: CGFloat {
        let base: CGFloat = switch lineup.format.rawValue {
        case 5: 50
        case 8: 42
        default: 34
        }
        return min(base * scale, base * 1.3)
    }

    private func label(_ m: Components.Schemas.LineupMarker) -> String {
        let position = PositionText.long(m.code)
        switch m.kind {
        case "OPEN":
            return m.askedByYou
                ? String(localized: "lineup.a11y.askedByYou \(position)")
                : String(localized: "lineup.a11y.open \(position)")
        default:
            let name = m.person?.name ?? String(localized: "lineup.a11y.taken")
            return "\(position), \(name)"
        }
    }
}
