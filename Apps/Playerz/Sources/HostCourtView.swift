import PlayerzAPI
import SwiftUI

/// The court on «Търсене на играчи» when the booker hosts the game (owner
/// 2026-12-06): the reservation's players on their sides, then every place
/// still empty. A «+» on an empty place adds a friend or posts the place as
/// free in Игри; a free place, tapped, is taken back.
///
/// The places fill the left side first and then the right, as GameCourtView
/// does, so a doubles court shows its four corners.
struct HostCourtView: View {
    let sport: String
    let capacity: Int
    let players: [Components.Schemas.BookingPlayer]
    /// Places posted as free in Игри (drawn after the players).
    let vacant: Int
    /// Whether another place may still be posted as free.
    let canPostMore: Bool
    let picture: (String?) -> URL?
    let addFriend: () -> Void
    let postVacant: () -> Void
    let takeBack: () -> Void

    @ScaledMetric(relativeTo: .body) private var seatBase: CGFloat = 52
    @State private var askingAbout: Int?

    private enum Seat: Hashable {
        case player(Int)
        case vacant(Int)
        case empty(Int)
    }

    private var seats: [Seat] {
        let filled = players.count
        let total = max(capacity, filled + vacant)
        return (0..<total).map { i in
            if i < filled { return .player(i) }
            if i < filled + vacant { return .vacant(i) }
            return .empty(i)
        }
    }

    /// One column a side for singles and doubles, two for a team.
    private var columns: Int { seats.count <= 4 ? 1 : 2 }
    private var seat: CGFloat { min(seatBase, columns == 1 ? 80 : 56) }

    var body: some View {
        let all = seats
        let half = (all.count + 1) / 2
        HStack(spacing: 0) {
            side(Array(all.prefix(half)))
            side(Array(all.dropFirst(half)))
        }
        .padding(.vertical, Theme.Spacing.l)
        .frame(minHeight: seat * 2 + Theme.Spacing.l * 3)
        .background {
            SportPitchView(sport: sport)
                .overlay(Color.black.opacity(0.18))
                .clipShape(.rect(cornerRadius: Theme.Radius.tile))
        }
    }

    private func side(_ side: [Seat]) -> some View {
        let rows = stride(from: 0, to: side.count, by: columns)
            .map { Array(side[$0..<min($0 + columns, side.count)]) }
        // Two places a side sit at the corners: top and bottom.
        return VStack(spacing: Theme.Spacing.m) {
            ForEach(rows.indices, id: \.self) { row in
                if row > 0 && rows.count == 2 && columns == 1 { Spacer(minLength: Theme.Spacing.l) }
                HStack(spacing: Theme.Spacing.m) {
                    ForEach(rows[row], id: \.self) { seatView($0) }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func seatView(_ kind: Seat) -> some View {
        switch kind {
        case .player(let i):
            let p = players[i]
            VStack(spacing: 4) {
                portrait(p)
                    .overlay(alignment: .bottomTrailing) {
                        if p.isBooker { mark("star.fill") } else if p.isYou { mark("checkmark") }
                    }
                Text(firstName(p))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.Palette.onHeader)
                    .lineLimit(1)
                    .frame(maxWidth: seat + 16)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(p.isYou ? String(localized: "games.seat.you") : firstName(p))
        case .vacant:
            Button {
                takeBack()
            } label: {
                VStack(spacing: 4) {
                    Circle()
                        .fill(Theme.Palette.selectedFill)
                        .overlay(Circle().strokeBorder(Theme.Palette.selectedEdge, lineWidth: 1.5))
                        .frame(width: seat, height: seat)
                        .overlay { symbol("person.fill.questionmark", color: Theme.Palette.accentText) }
                    Text(String(localized: "hostGame.seat.vacant"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.Palette.onHeader)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.brandCard)
            .accessibilityLabel(String(localized: "hostGame.seat.vacant"))
            .accessibilityHint(String(localized: "hostGame.seat.vacant.hint"))
        case .empty(let i):
            Button {
                askingAbout = i
            } label: {
                VStack(spacing: 4) {
                    Circle()
                        .strokeBorder(Theme.Palette.onHeader, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        .background(Circle().fill(Color.black.opacity(0.25)))
                        .frame(width: seat, height: seat)
                        .overlay { symbol("plus", color: Theme.Palette.onHeader) }
                    // Keeps the rows level with the named seats.
                    Text(" ").font(.caption2)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.brandCard)
            .accessibilityLabel(String(localized: "hostGame.seat.empty"))
            .confirmationDialog(
                String(localized: "hostGame.seat.empty"),
                isPresented: Binding(get: { askingAbout == i }, set: { if !$0 { askingAbout = nil } }),
                titleVisibility: .visible
            ) {
                Button(String(localized: "hostGame.addFriend")) { addFriend() }
                if canPostMore {
                    Button(String(localized: "hostGame.postVacant")) { postVacant() }
                }
                Button(String(localized: "hostGame.cancel"), role: .cancel) {}
            }
        }
    }

    private func firstName(_ p: Components.Schemas.BookingPlayer) -> String {
        if p.isYou { return String(localized: "games.seat.you") }
        return p.name?.split(separator: " ").first.map(String.init) ?? String(localized: "games.organiserUnknown")
    }

    private func portrait(_ p: Components.Schemas.BookingPlayer) -> some View {
        Circle()
            .fill(Theme.Palette.onHeader)
            .frame(width: seat, height: seat)
            .overlay {
                if let initial = p.name?.first {
                    Text(String(initial).uppercased())
                        .font(.system(size: seat * 0.42, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.Palette.headerInk)
                } else {
                    symbol("person.fill", color: Theme.Palette.headerInk)
                }
            }
            .overlay {
                if let url = picture(p.avatarUrl) {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Color.clear
                    }
                    .frame(width: seat, height: seat)
                    .clipShape(.circle)
                }
            }
    }

    private func symbol(_ name: String, color: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: seat * 0.38, weight: .bold))
            .foregroundStyle(color)
    }

    private func mark(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: seat * 0.2, weight: .bold))
            .foregroundStyle(Theme.Palette.headerInk)
            .frame(width: seat * 0.36, height: seat * 0.36)
            .background(Circle().fill(Theme.Palette.accentFill))
            .overlay(Circle().strokeBorder(Theme.Palette.onHeader, lineWidth: 1.5))
    }
}
