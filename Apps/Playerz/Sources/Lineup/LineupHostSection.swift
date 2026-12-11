import PlayerzAPI
import SwiftUI

/// A football booking's lineup on «Търсене на играчи» (projectZ#750, owner
/// 2026-12-10): first the size, then both halves on the pitch. The host taps a
/// «?» to add a player there, taps a player for the number, the captain, a
/// move or freeing the place; anybody else on the booking sees it.
struct LineupHostSection: View {
    let bookingId: String
    let model: LineupModel
    @Bindable var session: SessionModel
    /// The booker, while players can still be added (until the start).
    let canEdit: Bool
    /// A «?» the host tapped: add somebody there.
    let addAt: (Components.Schemas.LineupMarker) -> Void

    @State private var editing: Components.Schemas.LineupMarker?
    @State private var pickingTeam = false

    var body: some View {
        if let lineup = model.lineup {
            Section {
                if canEdit { controls(lineup) }
                if let moving = model.moving {
                    Label(String(localized: "lineup.moving \(moving.person?.name ?? "")"), systemImage: "arrow.up.and.down.and.arrow.left.and.right")
                        .font(.subheadline.weight(.semibold))
                }
                LineupPitchView(
                    lineup: lineup,
                    picture: { session.mediaURL($0) },
                    selected: model.moving?.slotId,
                    tap: tapAction,
                    drop: dropAction
                )
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                Text(footer(lineup))
            }
            .brandSheet(item: $editing) { marker in
                LineupSlotSheet(
                    marker: marker,
                    setNumber: { n in change(marker, number: n ?? 0) },
                    setCaptain: { on in change(marker, captain: on) },
                    move: { model.moving = marker },
                    free: { change(marker, free: true) }
                )
            }
            if canEdit {
                Section {
                    Button {
                        pickingTeam = true
                    } label: {
                        Label(String(localized: "lineup.fromTeam"), systemImage: "tshirt")
                    }
                    .disabled(model.busy)
                    if !model.notOnBooking.isEmpty {
                        Text(String(localized: "lineup.fromTeam.missing \(model.notOnBooking.formatted(.list(type: .and)))"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Button(action: share) {
                        Label(String(localized: "lineup.share"), systemImage: "bubble.left.and.text.bubble.right")
                    }
                    .disabled(model.busy)
                } footer: {
                    Text(String(localized: "lineup.share.hint"))
                }
                .brandSheet(isPresented: $pickingTeam) {
                    LineupTeamPicker(session: session) { team in
                        Task { await model.fromTeam(bookingId: bookingId, teamId: team.id, session) }
                    }
                }
            }
        } else if model.football && canEdit {
            Section {
                LineupSizePicker(formats: model.formats, busy: model.busy) { n in
                    Task { await model.save(bookingId: bookingId, format: n, session) }
                }
            }
            .brandListRow()
        }
        if let problem = model.problem {
            Section { Text(problem).foregroundStyle(Theme.Palette.danger) }
                .brandListRow()
        }
    }

    /// Size and formation for each side, and the kits, in one row of menus.
    private func controls(_ l: Components.Schemas.Lineup) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Spacing.s) { menus(l) }
            VStack(alignment: .leading, spacing: Theme.Spacing.s) { menus(l) }
        }
        .disabled(model.busy)
    }

    @ViewBuilder private func menus(_ l: Components.Schemas.Lineup) -> some View {
        Menu {
            ForEach(l.formats, id: \.self) { n in
                Button("\(n)×\(n)") { Task { await model.save(bookingId: bookingId, format: n, session) } }
            }
        } label: {
            Label("\(l.format.rawValue)×\(l.format.rawValue)", systemImage: "person.3")
        }
        formationMenu(l, side: "A")
        formationMenu(l, side: "B")
        KitPicker(hex: l.kitA, label: String(localized: "lineup.kitA")) { hex in
            Task { await model.save(bookingId: bookingId, format: l.format.rawValue, kitA: hex, session) }
        }
        KitPicker(hex: l.kitB, label: String(localized: "lineup.kitB")) { hex in
            Task { await model.save(bookingId: bookingId, format: l.format.rawValue, kitB: hex, session) }
        }
    }

    private func formationMenu(_ l: Components.Schemas.Lineup, side: String) -> some View {
        let options = l.formations.additionalProperties["\(l.format.rawValue)"] ?? []
        let current = side == "A" ? l.formationA : l.formationB
        return Menu {
            ForEach(options, id: \.self) { f in
                Button(f) {
                    Task {
                        await model.save(
                            bookingId: bookingId,
                            format: l.format.rawValue,
                            formationA: side == "A" ? f : nil,
                            formationB: side == "B" ? f : nil,
                            session
                        )
                    }
                }
            }
        } label: {
            Text(side == "A"
                 ? String(localized: "lineup.formationA \(current)")
                 : String(localized: "lineup.formationB \(current)"))
                .font(.subheadline.weight(.semibold))
        }
    }

    private func footer(_ l: Components.Schemas.Lineup) -> String {
        if !canEdit { return String(localized: "lineup.footer.view") }
        let places = l.open == 0
            ? String(localized: "lineup.footer.full")
            : String(localized: "lineup.footer.open \(l.open)")
        return String(localized: "lineup.dragHint") + " " + places
    }

    /// Post the lineup into the game chat, then open the chat.
    private func share() {
        Task {
            if let chat = await model.share(bookingId: bookingId, session) {
                session.open(.conversation(chat))
            }
        }
    }

    /// The host drags a player onto another place: they move there, and whoever
    /// stood there swaps (owner 2026-12-11).
    private var dropAction: ((Components.Schemas.LineupMarker, Components.Schemas.LineupMarker) -> Void)? {
        guard canEdit else { return nil }
        return { dragged, onto in moved(dragged, onto) }
    }

    private func moved(_ dragged: Components.Schemas.LineupMarker, _ onto: Components.Schemas.LineupMarker) {
        model.moving = nil
        guard let userId = dragged.person?.userId else { return }
        Task { await model.setSlot(bookingId: bookingId, slotId: onto.slotId, userId: userId, session) }
    }

    /// The host's taps; nobody else's.
    private var tapAction: ((Components.Schemas.LineupMarker) -> Void)? {
        guard canEdit else { return nil }
        return { marker in tapped(marker) }
    }

    private func tapped(_ marker: Components.Schemas.LineupMarker) {
        if let moving = model.moving {
            model.moving = nil
            guard moving.slotId != marker.slotId, let userId = moving.person?.userId else { return }
            Task { await model.setSlot(bookingId: bookingId, slotId: marker.slotId, userId: userId, session) }
            return
        }
        switch marker.kind {
        case "OPEN": addAt(marker)
        case "PLAYER": editing = marker
        default: break
        }
    }

    private func change(_ marker: Components.Schemas.LineupMarker, free: Bool? = nil, number: Int? = nil, captain: Bool? = nil) {
        Task {
            await model.setSlot(
                bookingId: bookingId,
                slotId: marker.slotId,
                free: free,
                number: number,
                captain: captain,
                session
            )
        }
    }
}
