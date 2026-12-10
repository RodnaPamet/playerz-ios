import PlayerzAPI
import SwiftUI

/// One position on the pitch (projectZ#750): the player in the side's kit,
/// their picture or initials, the number, the captain's «К»; a «?» with the
/// position for a place still wanted; an invited player dimmed with a clock.
struct LineupMarkerView: View {
    let marker: Components.Schemas.LineupMarker
    let kit: LineupKit
    let side: CGFloat
    let picture: (String?) -> URL?
    /// The move in progress starts here: drawn lifted.
    var selected = false

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                switch marker.kind {
                case "OPEN":
                    Circle()
                        .fill(Color.black.opacity(0.25))
                        .overlay(Circle().strokeBorder(kit.colour, style: StrokeStyle(lineWidth: 2, dash: [4, 3])))
                        .overlay(
                            Text("?")
                                .font(.system(size: side * 0.48, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                        )
                default:
                    Circle()
                        .fill(kit.colour)
                        .overlay(face)
                        .overlay(Circle().strokeBorder(.white.opacity(0.9), lineWidth: 1.5))
                        .opacity(marker.kind == "INVITED" ? 0.6 : 1)
                }
            }
            .frame(width: side, height: side)
            .overlay(alignment: .topLeading) {
                if let n = marker.number { badge("\(n)", fill: kit.colour, ink: kit.ink) }
            }
            .overlay(alignment: .topTrailing) {
                if marker.captain { badge(String(localized: "lineup.captainMark"), fill: Theme.Palette.accentFill, ink: Theme.Palette.onAccent) }
            }
            .overlay(alignment: .bottomTrailing) {
                if marker.kind == "INVITED" {
                    corner("clock.fill")
                } else if marker.askedByYou {
                    corner("hand.raised.fill")
                } else if let n = marker.requests, n > 0, marker.kind == "OPEN" {
                    badge("\(n)", fill: Theme.Palette.accentFill, ink: Theme.Palette.onAccent)
                }
            }
            .scaleEffect(selected ? 1.15 : 1)
            .shadow(color: .black.opacity(selected ? 0.5 : 0.25), radius: selected ? 6 : 2, y: 1)

            Text(caption)
                .font(.system(size: max(9, side * 0.24), weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(maxWidth: side * 1.8)
                .shadow(color: .black.opacity(0.6), radius: 1)
        }
    }

    /// The first name, «Вие», or the position for a «?».
    private var caption: String {
        if marker.kind == "OPEN" { return PositionText.short(marker.code) }
        guard let person = marker.person else { return PositionText.short(marker.code) }
        if person.isYou { return String(localized: "games.seat.you") }
        return person.name?.split(separator: " ").first.map(String.init) ?? PositionText.short(marker.code)
    }

    @ViewBuilder private var face: some View {
        if let url = picture(marker.person?.avatarUrl) {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                initials
            }
            .clipShape(.circle)
            .padding(2)
        } else {
            initials
        }
    }

    private var initials: some View {
        Text(marker.person?.name.flatMap { $0.first }.map { String($0).uppercased() } ?? PositionText.short(marker.code))
            .font(.system(size: side * 0.38, weight: .bold, design: .rounded))
            .foregroundStyle(kit.ink)
            .minimumScaleFactor(0.5)
    }

    private func badge(_ text: String, fill: Color, ink: Color) -> some View {
        Text(text)
            .font(.system(size: max(8, side * 0.26), weight: .heavy, design: .rounded))
            .foregroundStyle(ink)
            .padding(.horizontal, 3)
            .frame(minWidth: side * 0.4, minHeight: side * 0.4)
            .background(fill, in: .capsule)
            .overlay(Capsule().strokeBorder(.white, lineWidth: 1))
            .offset(x: 0, y: -2)
    }

    private func corner(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: max(8, side * 0.22), weight: .bold))
            .foregroundStyle(Theme.Palette.headerInk)
            .frame(width: side * 0.4, height: side * 0.4)
            .background(Circle().fill(.white))
    }
}
