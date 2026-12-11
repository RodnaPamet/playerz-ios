import PlayerzAPI
import SwiftUI

/// A saved team on its half of the pitch (projectZ#751): its goal at the
/// bottom, the halfway line at the top, each player where the formation puts
/// them and a «?» where nobody stands yet. The same drawing and markers as a
/// booking's lineup, cut to one half.
struct TeamPitchView: View {
    let team: Components.Schemas.Team
    let picture: (String?) -> URL?
    /// The player being moved, drawn lifted.
    var selected: String?
    let tap: ((Components.Schemas.TeamPosition) -> Void)?
    /// The owner's: a player dragged onto another position (owner 2026-12-11).
    var drop: ((_ dragged: Components.Schemas.TeamPlayer, _ onto: Components.Schemas.TeamPosition) -> Void)?

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @State private var dragging: String?
    @State private var dragOffset: CGSize = .zero

    /// Width over height of the half shown.
    private let aspect: CGFloat = 1.0

    var body: some View {
        GeometryReader { geo in
            let shown = geo.size
            // The whole pitch is drawn twice as tall, its bottom half shown.
            let whole = CGRect(x: 0, y: -shown.height, width: shown.width, height: shown.height * 2)
            let inset = whole.insetBy(dx: whole.width * 0.05, dy: whole.height * 0.03)
            ZStack(alignment: .topLeading) {
                LineupPitch()
                    .frame(width: whole.width, height: whole.height)
                    .offset(y: whole.minY)
                let place = { (p: Components.Schemas.TeamPosition) in
                    CGPoint(x: inset.minX + inset.width * p.x, y: inset.maxY - inset.height * p.y)
                }
                ForEach(team.positions, id: \.index) { position in
                    let player = team.players.first { $0.memberId == position.memberId }
                    let face = LineupMarkerView(
                        marker: PitchMarker(position, player),
                        kit: LineupKit(team.kit),
                        side: markerSide,
                        picture: picture,
                        selected: selected != nil && selected == position.memberId
                    )
                    // Read-only, a plain marker: a disabled button would draw it dimmed.
                    Group {
                        if let tap {
                            Button { tap(position) } label: { face }
                                .buttonStyle(.plain)
                        } else {
                            face
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(label(position, player))
                    .accessibilityAddTraits(tap == nil ? [] : .isButton)
                    .modifier(DragIf(
                        enabled: drop != nil && player != nil,
                        drag: PitchDrag(
                            id: String(position.index),
                            origin: place(position),
                            targets: team.positions.map { (String($0.index), place($0)) },
                            reach: markerSide * 1.1,
                            dragging: $dragging,
                            offset: $dragOffset
                        ) { target in
                            if let player, let onto = team.positions.first(where: { String($0.index) == target }) {
                                drop?(player, onto)
                            }
                        }
                    ))
                    .position(place(position))
                }
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
        .clipShape(.rect(cornerRadius: Theme.Radius.tile))
    }

    /// One half holds fewer rows than a whole lineup: the markers can be larger.
    private var markerSide: CGFloat {
        let base: CGFloat = switch team.format.rawValue {
        case 5: 56
        case 8: 48
        default: 40
        }
        return min(base * scale, base * 1.3)
    }

    private func label(_ position: Components.Schemas.TeamPosition, _ player: Components.Schemas.TeamPlayer?) -> String {
        let where_ = PositionText.long(position.code)
        guard let player else { return String(localized: "teams.a11y.free \(where_)") }
        return "\(where_), \(player.name ?? String(localized: "messages.unnamed"))"
    }
}
