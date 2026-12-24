import PlayerzAPI
import SwiftUI

/// «Класиране в България» for one sport (playerz-ios#155, projectZ#795), as
/// the web's /rankings/{sport}: each ranked player's place, first name,
/// picture, level and matches, the caller's own row marked. The next page
/// comes when the last row is on screen; if it fails, «Още» asks again.
///
/// Opened from «Прогрес», only while the ranking module is on.
struct NationalRankingView: View {
    @Bindable var session: SessionModel
    @State private var model: NationalRankingModel

    init(sport: String, session: SessionModel) {
        self.session = session
        _model = State(initialValue: NationalRankingModel(sport: sport))
    }

    #if DEBUG
    /// DebugHarness: a list already in.
    init(model: NationalRankingModel, session: SessionModel) {
        self.session = session
        _model = State(initialValue: model)
    }
    #endif

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                ProgressView(String(localized: "common.loading"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                BrandEmptyState(systemImage: "wifi.exclamationmark", title: String(localized: "rankings.failed")) {
                    Button(String(localized: "venues.retry")) { Task { await model.load(session) } }
                        .buttonStyle(.brandSecondary(fullWidth: false))
                }
            case .loaded where model.rows.isEmpty:
                BrandEmptyState(
                    systemImage: "chart.bar",
                    title: String(localized: "rankings.empty"),
                    message: String(localized: "rankings.emptyHint \(NationalPlaceText.minResults)")
                )
            case .loaded:
                list
            }
        }
        .brandPage()
        // Hidden with the system bar; still what VoiceOver calls the screen.
        .navigationTitle(String(localized: "rankings.title"))
        .brandHeader(.back(String(localized: "rankings.title")))
        .task {
            if model.phase != .loaded { await model.load(session) }
        }
    }

    private var list: some View {
        List {
            Section {
                ForEach(model.rows, id: \.userId) { row in
                    NationalRankingRow(row: row, total: model.total, session: session)
                        .listRowBackground(row.isYou ? Theme.Palette.selectedFill : Theme.Palette.card)
                        .onAppear {
                            if row.userId == model.rows.last?.userId, !model.moreFailed {
                                Task { await model.loadMore(session) }
                            }
                        }
                }
                if model.nextCursor != nil {
                    more.listRowBackground(Theme.Palette.card)
                }
            } header: {
                Text(verbatim: GameText.sport(model.sport) + " · "
                    + String(localized: "rankings.total \(model.total)"))
            } footer: {
                Text(String(localized: "rankings.hint"))
            }
            .listRowSeparatorTint(Theme.Palette.hairline)
        }
        .refreshable { await model.load(session) }
    }

    /// The end of what is loaded: the next page on its way, or «Още» after a failure.
    @ViewBuilder private var more: some View {
        if model.moreFailed {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                Label(String(localized: "rankings.moreFailed"), systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(Theme.Palette.danger)
                Button(String(localized: "rankings.more")) { Task { await model.loadMore(session) } }
                    .buttonStyle(.brandSecondary(fullWidth: false))
            }
            .padding(.vertical, Theme.Spacing.xs)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: Theme.minTarget)
                .accessibilityLabel(String(localized: "common.loading"))
        }
    }
}

/// One place: the number, the picture, the first name and matches, the level.
///
/// VoiceOver reads the row's own place («Място 4 от 120»), not its index in
/// the list: someone in a block with the caller is left out and keeps their
/// place, so the numbers may skip (1, 2, 4).
struct NationalRankingRow: View {
    let row: NationalRankingModel.Row
    let total: Int
    let session: SessionModel

    /// Grows with the text, so the place keeps its circle round around larger digits.
    @ScaledMetric(relativeTo: .subheadline) private var placeSide: CGFloat = 32
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // The place and the level on one line, the name under them
                // with the row's width, as the club leaderboard does.
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    HStack {
                        place
                        Spacer(minLength: Theme.Spacing.s)
                        level
                    }
                    who
                }
            } else {
                HStack(spacing: Theme.Spacing.m) {
                    place
                    BrandAvatar(name: row.firstName ?? name, url: session.mediaURL(row.avatarUrl), side: 36)
                    who
                    Spacer(minLength: Theme.Spacing.s)
                    level
                }
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(row.isYou ? .isSelected : [])
    }

    private var name: String {
        row.isYou ? String(localized: "rankings.you") : (row.firstName ?? String(localized: "stats.unnamed"))
    }

    private var matches: String {
        String(localized: "club.leaderboard.matches \(row.matchesPlayed)")
    }

    /// «Място 4 от 120: Мария, Ниво 4,3, 6 мача».
    private var spoken: String {
        String(localized: "rankings.row \(row.position) \(total) \(name) \(RatingText.level(row.level, provisional: false)) \(matches)")
    }

    // The first three on the accent, the rest on the chip grey, as the club's board.
    private var place: some View {
        Text(row.position.formatted())
            .font(.subheadline.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(row.position <= 3 ? Theme.Palette.onAccent : Color.primary)
            .frame(minWidth: placeSide, minHeight: placeSide)
            .padding(.horizontal, row.position >= 100 ? Theme.Spacing.xs : 0)
            .background(row.position <= 3 ? Theme.Palette.accentFill : Theme.Palette.chipIdle, in: .capsule)
    }

    private var who: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(row.isYou ? Theme.Typography.rowTitle.weight(.heavy) : Theme.Typography.rowTitle)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            Text(matches)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var level: some View {
        Text(StatsText.level(row.level))
            .font(Theme.Typography.cardTitle)
            .monospacedDigit()
            .foregroundStyle(Theme.Palette.accentText)
    }
}
