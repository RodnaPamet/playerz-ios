#if DEBUG
import SwiftUI

/// DEBUG only (`PLAYERZ_HARNESS`, DebugLaunch): a screen in a state a real
/// account seldom shows, with made-up data and no server or sign-in, for a
/// screenshot (playerz-ios#54, #55). Not in a release build.
struct DebugHarness: View {
    let what: String

    var body: some View {
        switch what {
        case "home": HarnessHome()
        case "dispute": HarnessDispute()
        default: HarnessIdentity()
        }
    }
}

/// The shell on «Начало», signed out: `PLAYERZ_CLUBS` sets the club list.
private struct HarnessHome: View {
    @State private var session = SessionModel()
    @State private var tab: DebugLaunch.Tab = .play

    var body: some View {
        PlayerShell(session: session, tab: $tab)
    }
}

/// A played booking's result, waiting for this side, with «Оспори» open.
private struct HarnessDispute: View {
    @State private var rejecting = true
    @Environment(\.dynamicTypeSize) private var typeSize

    private var note: String {
        guard let note = DebugLaunch.note else { return "" }
        guard note == "long" else { return note }
        return String(repeating: "Резултатът не е верен. ", count: 24)
    }

    var body: some View {
        NavigationStack {
            List {
                Section(String(localized: "myBookings.result.heading")) {
                    Text(verbatim: "6:4, 3:6, 7:5")
                    Button(String(localized: "myBookings.result.confirm")) {}
                    Button(String(localized: "myBookings.result.reject"), role: .destructive) {
                        rejecting = true
                    }
                    .brandSheet(isPresented: $rejecting, detents: RejectResultSheet.detents(for: typeSize)) {
                        RejectResultSheet(note: note) { _ in rejecting = false }
                    }
                }
            }
            .brandPage()
            .navigationTitle(Text(verbatim: "Демо клуб"))
            .brandHeader(.back("Демо клуб"))
        }
    }
}

/// The card at the top of «Настройки» with a level for every sport, the
/// longest names among them, one provisional.
private struct HarnessIdentity: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    ProfileIdentityCard(
                        name: "Иван Петров",
                        email: "ivan-iosdemo@playerz.test",
                        avatarURL: nil,
                        levels: [
                            GameText.sport("PADEL") + " · " + RatingText.level(4, provisional: false),
                            GameText.sport("BEACH_VOLLEYBALL") + " · " + RatingText.level(3.5, provisional: true),
                            GameText.sport("TABLE_TENNIS") + " · " + RatingText.level(5.25, provisional: true),
                        ]
                    )
                    ProfileHubTiles(tiles: [
                        .init(id: "games", title: String(localized: "tab.games"), systemImage: "figure.tennis", count: 2, calm: true) {},
                        .init(id: "bookings", title: String(localized: "tab.bookings"), systemImage: "calendar", count: 1, calm: true) {},
                    ])
                }
                .padding(.horizontal, Theme.Spacing.l)
                .padding(.bottom, Theme.Spacing.l)
            }
            .defaultScrollAnchor(DebugLaunch.scrollEnd ? .bottom : .top)
            .brandPage()
            .navigationTitle(String(localized: "profile.settings"))
            .brandHeader(.back(String(localized: "profile.settings")))
        }
    }
}
#endif
