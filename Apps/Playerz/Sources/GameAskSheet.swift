import PlayerzAPI
import SwiftUI

/// «Да поискаме ли място?»: a note for the organiser, and the request itself.
/// The same sheet from a card's «+» and from the game's screen. On a game
/// with sides (projectZ#796) the player picks a half first.
struct GameAskSheet: View {
    enum Outcome {
        /// The game as the server answered it, the caller's request in it.
        case asked(Components.Schemas.OpenGame)
        /// What went wrong, in the user's words.
        case refused(String)
        case cancelled
    }

    let game: Components.Schemas.OpenGame
    /// A football game's free position the player tapped (projectZ#750).
    var slot: Components.Schemas.LineupMarker?
    @Bindable var session: SessionModel
    let finished: (Outcome) -> Void

    @State private var note = ""
    @State private var busy = false
    /// The half tapped; until then the one with more room (projectZ#796).
    @State private var picked: Components.Schemas.GameSide?

    /// A game with sides offers its halves; a lineup position decides the
    /// half itself, so asking for one offers nothing more.
    private var halves: GameHalves? { slot == nil ? GameHalves(game: game) : nil }

    private var side: Components.Schemas.GameSide? { picked ?? halves?.suggested }

    /// The server's limit, after it sanitises the note (#376).
    private let noteMax = 280

    var body: some View {
        BrandDarkSheet(
            title: String(localized: "games.askTitle"),
            subtitle: slot.map { String(localized: "lineup.askFor \(PositionText.long($0.code))") }
                ?? String(localized: "games.askWhere \(game.venue.name) \(GameText.when(game.startTs, timezone: game.timezone))")
        ) {
            if let halves { sidePicker(halves) }
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                Text(String(localized: "games.noteLabel"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.Palette.onHeader)
                TextField(String(localized: "games.notePlaceholder"), text: $note, axis: .vertical)
                    .lineLimit(3...6)
                    .foregroundStyle(Theme.Palette.onHeader)
                    .padding(Theme.Spacing.m)
                    .background(Theme.Palette.sheetRow, in: .rect(cornerRadius: Theme.Radius.row))
                    .accessibilityLabel(String(localized: "games.noteLabel"))
                // Over the limit: a warning sign as well as brighter text.
                HStack(spacing: Theme.Spacing.xs) {
                    if note.count > noteMax {
                        Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
                    }
                    Text(GameText.noteHint(left: noteMax - note.count))
                }
                .font(.footnote)
                .foregroundStyle(.white.opacity(note.count > noteMax ? 1 : 0.72))
            }
            // Past the club's cutoff an accepted player cannot drop out (owner
            // 2026-12-09): said before they ask, not after.
            if game.cutoffAt < .now {
                Label(String(localized: "games.askLate"), systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.Palette.onHeader)
            }
            Button(String(localized: "games.send")) { Task { await ask() } }
                .buttonStyle(.brandPrimary)
                .disabled(busy || note.count > noteMax)
                .padding(.top, Theme.Spacing.s)
            Button(String(localized: "games.back")) { finished(.cancelled) }
                .buttonStyle(.brandSecondary)
        }
    }

    /// «В кой отбор искате да играете?»: both halves, a full one not offered.
    private func sidePicker(_ halves: GameHalves) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            Text(String(localized: "games.sides.pick"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.Palette.onHeader)
                .accessibilityAddTraits(.isHeader)
            ForEach(halves.choices, id: \.side) { choice in
                BrandSheetRow(
                    title: GameText.sideName(choice.side),
                    subtitle: choice.offered
                        ? String(localized: "games.sides.places \(choice.open)")
                        : String(localized: "games.sides.full"),
                    systemImage: "person.2.fill",
                    isSelected: side == choice.side
                ) {
                    picked = choice.side
                }
                .disabled(!choice.offered || busy)
                .opacity(choice.offered ? 1 : 0.6)
            }
            Text(String(localized: "games.sides.pickHint"))
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.72))
        }
    }

    private func ask() async {
        guard let client = await session.client() else { return }
        busy = true
        defer { busy = false }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let response = try await client.askToJoinGame(
                path: .init(id: game.id),
                body: .json(GameHalves.askBody(
                    note: trimmed.isEmpty ? nil : trimmed,
                    slotId: slot?.slotId,
                    side: halves == nil ? nil : side
                ))
            )
            switch response {
            case .ok(let ok):
                finished(.asked(try ok.body.json.data))
            case .created(let created):
                finished(.asked(try created.body.json.data))
            default:
                let code = apiErrorCode(response)
                session.notice(refusal: code)
                finished(.refused(GameText.error(code)))
            }
        } catch {
            finished(.refused(GameText.error(nil)))
        }
    }
}
