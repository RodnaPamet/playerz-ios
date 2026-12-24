import PlayerzAPI
import SwiftUI

/// «Класиране» in Профил (playerz-ios#18), the web's `MyRatingsSection`: each
/// sport's level as others see it, and what only the player sees: the
/// engine's points and the confirmed matches behind them. Only while the
/// ranking module is on.
///
/// Under them «Показвай нивото ми» (projectZ#576, the web's
/// `RatingVisibilityRow`): where «Прогрес» sends a player whose hidden level
/// keeps them out of the national ranking (playerz-ios#155).
struct MyRatingsSection: View {
    @Bindable var session: SessionModel
    /// Changed by the screen to have the levels read again.
    var reload = 0

    @State private var ratings: Components.Schemas.MyRatings?
    /// The switch, as the server last said; a change is written back.
    @State private var visible = true
    @State private var saveFailed = false
    /// A `PATCH /me` is out: a flip meanwhile is written when it is back.
    @State private var saving = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // One group, so a modifier on the section (`brandListRow`) reaches both.
        Group {
            levels
            if ratings != nil {
                visibility
            }
        }
    }

    /// «Показвай нивото ми», saved at once (`PATCH /me`); a refusal puts the
    /// switch back and says so.
    private var visibility: some View {
        Section {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Toggle(isOn: $visible) {
                    Text(String(localized: "profile.ratings.visible")).font(Theme.Typography.rowTitle)
                }
                .tint(Theme.Palette.controlOn)
                .accessibilityIdentifier("profile.ratings.visible")
                Text(String(localized: "profile.ratings.visibleHint"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, Theme.Spacing.xs)
            if saveFailed {
                Label(String(localized: "profile.ratings.visibleFailed"), systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(Theme.Palette.danger)
            }
        }
        // Only a change from what the server said is written, one at a time.
        .onChange(of: visible) { _, on in
            if !saving, let ratings, ratings._public != on {
                saving = true
                Task { await save() }
            }
        }
    }

    private var levels: some View {
        // No header: the band over the screen already says «Класиране».
        Section {
            if let ratings {
                if ratings.items.isEmpty {
                    Text(String(localized: "profile.ratings.none")).foregroundStyle(.secondary)
                }
                ForEach(ratings.items, id: \.sport) { rating in
                    row(rating)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        } footer: {
            if let ratings {
                Text(ratings._public ? String(localized: "profile.ratings.hint") : String(localized: "profile.ratings.hintHidden"))
            }
        }
        .task(id: reload) { await load() }
    }

    /// The sport's tile, then its name, the level and the points under it:
    /// one column, so the level («Ниво 4,0 (неокончателно)») is never squeezed
    /// beside the name.
    private func row(_ rating: Components.Schemas.MyRatings.itemsPayloadPayload) -> some View {
        HStack(alignment: .top, spacing: Theme.Spacing.m) {
            // At the accessibility sizes the words need the width: the tile
            // says nothing the sport's name does not.
            if !typeSize.isAccessibilitySize {
                Image(systemName: GameSport.symbol(rating.sport))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.Palette.accentText)
                    .frame(minWidth: Theme.minTarget, minHeight: Theme.minTarget)
                    .background(Theme.Palette.chipIdle, in: .rect(cornerRadius: Theme.Radius.tile))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(GameText.sport(rating.sport)).font(Theme.Typography.rowTitle)
                Text(RatingText.level(rating.level, provisional: rating.provisional))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.Palette.accentText)
                Text(points(rating)).font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Theme.Spacing.xs)
        .accessibilityElement(children: .combine)
    }

    private func points(_ rating: Components.Schemas.MyRatings.itemsPayloadPayload) -> String {
        guard let points = rating.points else { return String(localized: "profile.ratings.noMatches") }
        let shown = points.formatted(.number.precision(.fractionLength(0...1)))
        return String(localized: "profile.ratings.points \(shown) \(rating.matchesPlayed)")
    }

    private func load() async {
        guard let client = await session.client() else { return }
        if let fresh = try? await client.getMyRatings().ok.body.json.data { show(fresh) }
    }

    private func show(_ fresh: Components.Schemas.MyRatings) {
        ratings = fresh
        visible = fresh._public
    }

    /// Writes the switch until the server has what it shows: it may be
    /// flipped again while a save is out. `ratings._public` follows each save
    /// at once, so a reload that fails does not leave it behind.
    private func save() async {
        defer { saving = false }
        while let saved = ratings?._public, visible != saved {
            let on = visible
            saveFailed = false
            guard let client = await session.client(),
                  (try? await client.updateMe(body: .json(.init(ratingPublic: on))).ok) != nil
            else {
                saveFailed = true
                visible = saved
                return
            }
            ratings?._public = on
        }
        // The levels' footer follows the switch.
        await load()
    }
}
