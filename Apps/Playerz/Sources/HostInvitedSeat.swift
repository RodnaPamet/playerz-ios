import PlayerzAPI
import SwiftUI

/// A place held for a player invited by name (projectZ#742): their face,
/// dimmed, with a clock until they answer. Tapped, it offers to take the
/// invitation back.
struct HostInvitedSeat: View {
    let invited: Components.Schemas.InvitedPlayer
    let seat: CGFloat
    let picture: (String?) -> URL?
    let cancel: () -> Void

    @State private var confirming = false

    var body: some View {
        Button {
            confirming = true
        } label: {
            VStack(spacing: 4) {
                Circle()
                    .fill(Theme.Palette.onHeader.opacity(0.55))
                    .frame(width: seat, height: seat)
                    .overlay {
                        if let initial = invited.name?.first {
                            Text(String(initial).uppercased())
                                .font(.system(size: seat * 0.42, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.Palette.headerInk)
                        }
                    }
                    .overlay {
                        if let url = picture(invited.avatarUrl) {
                            AsyncImage(url: url) { image in
                                image.resizable().scaledToFill().opacity(0.6)
                            } placeholder: {
                                Color.clear
                            }
                            .frame(width: seat, height: seat)
                            .clipShape(.circle)
                        }
                    }
                    .overlay(Circle().strokeBorder(Theme.Palette.onHeader, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])))
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "clock.fill")
                            .font(.system(size: seat * 0.2, weight: .bold))
                            .foregroundStyle(Theme.Palette.headerInk)
                            .frame(width: seat * 0.36, height: seat * 0.36)
                            .background(Circle().fill(Theme.Palette.onHeader))
                    }
                Text(firstName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.Palette.onHeader)
                    .lineLimit(1)
                    .frame(maxWidth: seat + 16)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.brandCard)
        .accessibilityLabel(String(localized: "hostGame.seat.invited.label \(name)"))
        .accessibilityHint(String(localized: "hostGame.seat.invited.hint"))
        .confirmationDialog(
            String(localized: "hostGame.seat.invited.label \(name)"),
            isPresented: $confirming,
            titleVisibility: .visible
        ) {
            Button(String(localized: "hostGame.cancelInvite"), role: .destructive, action: cancel)
            Button(String(localized: "hostGame.cancel"), role: .cancel) {}
        }
    }

    private var firstName: String {
        name.split(separator: " ").first.map(String.init) ?? name
    }

    private var name: String {
        invited.name ?? String(localized: "games.organiserUnknown")
    }
}
