import PlayerzAPI
import SwiftUI

/// Профил → «Кръг» (#134, owner 2026-12-06): new requests to answer, the
/// circle itself, and the requests the person sent. A row opens the player's
/// card on Профил's NavigationStack; «Добави играч» opens the search.
struct CircleView: View {
    let model: CircleModel
    @Bindable var session: SessionModel

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                ProgressView(String(localized: "common.loading"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                BrandEmptyState(systemImage: "wifi.exclamationmark", title: String(localized: "circle.failed")) {
                    Button(String(localized: "venues.retry"), action: retry)
                        .buttonStyle(.brandSecondary(fullWidth: false))
                }
            case .loaded where model.isEmpty:
                BrandEmptyState(
                    systemImage: "person.2",
                    title: String(localized: "circle.empty.title"),
                    message: String(localized: "circle.empty.hint")
                ) {
                    CircleAddButton()
                }
            case .loaded:
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                        if let problem = model.problem {
                            Label(problem, systemImage: "exclamationmark.triangle.fill")
                                .font(.subheadline)
                                .foregroundStyle(Theme.Palette.danger)
                        }
                        CircleAddButton()
                        if !model.incoming.isEmpty {
                            CircleSection(String(localized: "circle.incoming"), systemImage: "envelope.badge") {
                                ForEach(model.incoming, id: \.requestId) { request in
                                    CirclePersonRow(
                                        name: request.name,
                                        avatarUrl: request.avatarUrl,
                                        userId: request.userId,
                                        session: session,
                                        stacked: true
                                    ) {
                                        Button(String(localized: "circle.accept")) { accept(request) }
                                            .buttonStyle(.brandPrimary)
                                        Button(String(localized: "circle.decline")) { end(request) }
                                            .buttonStyle(.brandSecondary)
                                    }
                                    .disabled(model.busy == request.userId)
                                }
                            }
                        }
                        if !model.members.isEmpty {
                            CircleSection(
                                String(localized: "circle.members"),
                                systemImage: "person.2.fill",
                                subtitle: String(localized: "circle.members.hint")
                            ) {
                                ForEach(model.members, id: \.userId) { member in
                                    CircleMemberRow(member: member, session: session) { remove(member) }
                                        .disabled(model.busy == member.userId)
                                }
                            }
                        }
                        if !model.outgoing.isEmpty {
                            CircleSection(String(localized: "circle.outgoing"), systemImage: "paperplane") {
                                ForEach(model.outgoing, id: \.requestId) { request in
                                    CirclePersonRow(
                                        name: request.name,
                                        avatarUrl: request.avatarUrl,
                                        userId: request.userId,
                                        session: session
                                    ) {
                                        Button(String(localized: "circle.cancel")) { end(request) }
                                            .buttonStyle(.brandSecondary(fullWidth: false))
                                    }
                                    .disabled(model.busy == request.userId)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, Theme.Spacing.l)
                    .padding(.bottom, Theme.Spacing.xl)
                }
                .refreshable { await model.load(session) }
            }
        }
        .task { await model.load(session) }
    }

    private func retry() {
        Task { await model.load(session) }
    }

    private func accept(_ request: Components.Schemas.CircleRequest) {
        Task { await model.accept(request, session) }
    }

    /// Decline a request to the person, or cancel theirs.
    private func end(_ request: Components.Schemas.CircleRequest) {
        Task { await model.end(request, session) }
    }

    private func remove(_ member: Components.Schemas.CircleMember) {
        Task { await model.remove(member.userId, session) }
    }
}
