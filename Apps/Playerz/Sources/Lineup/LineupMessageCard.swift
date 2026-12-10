import PlayerzAPI
import SwiftUI

/// A lineup the host posted into the game chat (projectZ#750): the pitch as it
/// is NOW, read again each time the card appears, so a place filled since the
/// post shows filled. A tap opens the game's page.
struct LineupMessageCard: View {
    let bookingId: String
    @Bindable var session: SessionModel

    @State private var lineup: Components.Schemas.Lineup?
    @State private var failed = false

    var body: some View {
        Button {
            session.open(.booking(bookingId))
        } label: {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                if let lineup {
                    Label(title(lineup), systemImage: "sportscourt")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    LineupPitchView(lineup: lineup, picture: { session.mediaURL($0) }, tap: nil)
                        .frame(maxWidth: 260)
                } else if failed {
                    Label(String(localized: "lineup.card.unavailable"), systemImage: "sportscourt")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ProgressView().frame(width: 260, height: 120)
                }
            }
            .padding(Theme.Spacing.s)
            .background(Theme.Palette.card, in: .rect(cornerRadius: Theme.Radius.row))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.row).strokeBorder(Theme.Palette.hairline, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(localized: "lineup.card.hint"))
        .task { await load() }
    }

    private func title(_ l: Components.Schemas.Lineup) -> String {
        l.open == 0
            ? String(localized: "lineup.card.full \(l.format.rawValue)")
            : String(localized: "lineup.card.open \(l.format.rawValue) \(l.open)")
    }

    private func load() async {
        guard let client = await session.client(),
              let state = try? await client.getBookingLineup(path: .init(id: bookingId)).ok.body.json.data,
              let lineup = state.lineup
        else {
            failed = lineup == nil
            return
        }
        self.lineup = lineup
    }
}
