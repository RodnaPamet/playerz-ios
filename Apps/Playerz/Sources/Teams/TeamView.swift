import PlayerzAPI
import SwiftUI

/// One saved team (projectZ#751, owner 2026-12-10): its half of the pitch with
/// the formation's positions, the bench, and the team chat. Its owner sets the
/// size, the formation and the kit, adds players to a «?» or the bench, and
/// taps a player for the number, the captain, a move or the bench; a player
/// in it sees the same and may leave.
struct TeamView: View {
    @Bindable var session: SessionModel
    /// The team is gone (deleted, or the person left): back to the list.
    let gone: () -> Void

    @State private var model: TeamModel
    @State private var editing: Components.Schemas.TeamPlayer?
    @State private var addingAt: AddTarget?
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmingDelete = false
    @State private var confirmingLeave = false

    /// Where «Добави играч» puts the player: a position, or the bench.
    struct AddTarget: Identifiable {
        let index: Int?
        let code: String?
        var id: Int { index ?? -1 }
    }

    init(teamId: String, session: SessionModel, gone: @escaping () -> Void) {
        self.session = session
        self.gone = gone
        _model = State(initialValue: TeamModel(teamId: teamId))
    }

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                ProgressView(String(localized: "common.loading"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                BrandEmptyState(systemImage: "wifi.exclamationmark", title: String(localized: "teams.failed")) {
                    Button(String(localized: "venues.retry"), action: retry)
                        .buttonStyle(.brandSecondary(fullWidth: false))
                }
            case .gone:
                BrandEmptyState(systemImage: "tshirt", title: String(localized: "teams.error.gone"))
            case .loaded:
                if let team = model.team { content(team) }
            }
        }
        .brandPage()
        .navigationTitle(model.team?.name ?? String(localized: "teams.title"))
        .brandHeader(.back(model.team?.name ?? String(localized: "teams.title"))) {
            if let team = model.team { headerMenu(team) }
        }
        .task { await model.load(session) }
        .brandSheet(item: $editing) { player in
            TeamPlayerSheet(
                player: player,
                setNumber: { n in change(player, number: n ?? 0) },
                setCaptain: { on in change(player, captain: on) },
                move: { model.moving = player },
                toBench: { change(player, bench: true) },
                remove: { remove(player) }
            )
        }
        .brandSheet(item: $addingAt) { target in
            TeamAddPlayerSheet(
                inTeam: Set(model.team?.players.compactMap(\.userId) ?? []),
                position: target.code.map(PositionText.long),
                session: session
            ) { userId, name in
                Task { await model.add(userId: userId, name: name, index: target.index, session) }
            }
        }
        .alert(String(localized: "teams.rename"), isPresented: $renaming) {
            TextField(String(localized: "teams.name"), text: $newName)
            Button(String(localized: "teams.rename.save"), action: rename)
            Button(String(localized: "common.cancel"), role: .cancel) {}
        }
        .confirmationDialog(String(localized: "teams.delete.confirm"), isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button(String(localized: "teams.delete"), role: .destructive, action: deleteTeam)
        } message: {
            Text(String(localized: "teams.delete.hint"))
        }
        .confirmationDialog(String(localized: "teams.leave.confirm"), isPresented: $confirmingLeave, titleVisibility: .visible) {
            Button(String(localized: "teams.leave"), role: .destructive, action: leaveTeam)
        }
    }

    private func content(_ team: Components.Schemas.Team) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                if team.canEdit { controls(team) }
                if let moving = model.moving {
                    Label(String(localized: "lineup.moving \(moving.name ?? "")"), systemImage: "arrow.up.and.down.and.arrow.left.and.right")
                        .font(.subheadline.weight(.semibold))
                }
                TeamPitchView(
                    team: team,
                    picture: { session.mediaURL($0) },
                    selected: model.moving?.memberId,
                    tap: tapAction(team),
                    drop: dropAction(team)
                )
                if team.canEdit {
                    Text(String(localized: "lineup.dragHint"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if let problem = model.problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Theme.Palette.danger)
                }
                bench(team)
                chat(team)
                if !team.canEdit {
                    Button(String(localized: "teams.leave"), role: .destructive) { confirmingLeave = true }
                        .buttonStyle(.brandSecondary)
                }
            }
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.bottom, Theme.Spacing.xl)
        }
        .refreshable { await model.load(session) }
    }

    /// Size, formation and kit, in one row of menus.
    private func controls(_ team: Components.Schemas.Team) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            Menu {
                ForEach([5, 8, 11], id: \.self) { n in
                    Button("\(n)×\(n)") { Task { await model.update(format: n, session) } }
                }
            } label: {
                Label("\(team.format.rawValue)×\(team.format.rawValue)", systemImage: "person.3")
            }
            Menu {
                ForEach(team.formations.additionalProperties["\(team.format.rawValue)"] ?? [], id: \.self) { f in
                    Button(f) { Task { await model.update(formation: f, session) } }
                }
            } label: {
                Label(team.formation, systemImage: "square.grid.3x3")
            }
            Spacer(minLength: 0)
            KitPicker(hex: team.kit, label: String(localized: "teams.kit")) { hex in
                Task { await model.update(kit: hex, session) }
            }
        }
        .font(.subheadline.weight(.semibold))
        .disabled(model.busy)
    }

    @ViewBuilder private func bench(_ team: Components.Schemas.Team) -> some View {
        CircleSection(String(localized: "teams.bench"), systemImage: "chair") {
            ForEach(model.bench) { player in
                Button {
                    benchTapped(player)
                } label: {
                    TeamBenchRow(player: player, kit: team.kit, session: session)
                }
                .buttonStyle(.plain)
                .disabled(!team.canEdit)
            }
            if model.bench.isEmpty {
                Text(String(localized: "teams.bench.empty"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if team.canEdit {
                Button {
                    addingAt = AddTarget(index: nil, code: nil)
                } label: {
                    Label(String(localized: "teams.add"), systemImage: "person.badge.plus")
                        .labelStyle(.brandPill)
                }
                .buttonStyle(.brandSecondary)
            }
        }
    }

    @ViewBuilder private func chat(_ team: Components.Schemas.Team) -> some View {
        if let chatId = team.chatId {
            Button {
                session.open(.conversation(chatId))
            } label: {
                Label(String(localized: "teams.chat"), systemImage: "bubble.left.and.bubble.right.fill")
                    .labelStyle(.brandPill)
            }
            .buttonStyle(.brandPrimary)
        } else {
            Label(String(localized: "teams.chat.later"), systemImage: "bubble.left.and.bubble.right")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func headerMenu(_ team: Components.Schemas.Team) -> some View {
        if team.canEdit {
            BrandHeaderMenuButton(label: String(localized: "messages.more")) {
                Button(String(localized: "teams.rename")) {
                    newName = team.name
                    renaming = true
                }
                Button(String(localized: "teams.delete"), role: .destructive) { confirmingDelete = true }
            }
        }
    }

    /// The owner drags a player onto another position; whoever stood there swaps.
    private func dropAction(_ team: Components.Schemas.Team) -> ((Components.Schemas.TeamPlayer, Components.Schemas.TeamPosition) -> Void)? {
        guard team.canEdit else { return nil }
        return { player, onto in
            model.moving = nil
            Task { await model.change(player.memberId, index: onto.index, session) }
        }
    }

    /// The owner's taps; nobody else's.
    private func tapAction(_ team: Components.Schemas.Team) -> ((Components.Schemas.TeamPosition) -> Void)? {
        guard team.canEdit else { return nil }
        return { position in tapped(position) }
    }

    private func tapped(_ position: Components.Schemas.TeamPosition) {
        if let moving = model.moving {
            model.moving = nil
            guard moving.memberId != position.memberId else { return }
            Task { await model.change(moving.memberId, index: position.index, session) }
            return
        }
        if let player = model.player(position.memberId) {
            editing = player
        } else {
            addingAt = AddTarget(index: position.index, code: position.code)
        }
    }

    /// A benched player: their sheet, which can place them.
    private func benchTapped(_ player: Components.Schemas.TeamPlayer) {
        model.moving = nil
        editing = player
    }

    private func change(_ player: Components.Schemas.TeamPlayer, bench: Bool? = nil, number: Int? = nil, captain: Bool? = nil) {
        Task { await model.change(player.memberId, bench: bench, number: number, captain: captain, session) }
    }

    private func remove(_ player: Components.Schemas.TeamPlayer) {
        Task { await model.remove(player.memberId, session) }
    }

    private func rename() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        Task { await model.update(name: String(name.prefix(40)), session) }
    }

    private func deleteTeam() {
        Task { if await model.delete(session) { gone() } }
    }

    private func leaveTeam() {
        Task { if await model.leave(session) { gone() } }
    }

    private func retry() {
        Task { await model.load(session) }
    }
}
