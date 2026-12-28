import PlayerzAPI
import SwiftUI

/// Профил, the stats home (playerz-ios#95; owner 2026-11-13, from Courtly's
/// Progress page: "a personal stat aficionado delight"). The sport on a pill
/// in the header, «Прогрес» | «Мачове» | «Тренировка» (#130, owner
/// 2026-12-03) | «Кръг» (#134, owner 2026-12-06) | «Отбори» (projectZ#751,
/// owner 2026-12-10) under it, and everything the
/// account can set behind the gear (`ProfileSettingsView`).
struct ProfileView: View {
    @Bindable var session: SessionModel
    @State private var model = StatsModel()
    @State private var training = DrillsModel(picked: DebugLaunch.trainingSport)
    @State private var circle = CircleModel()
    @State private var teams = TeamsModel()
    @State private var showing: Showing = DebugLaunch.team != nil ? .teams
        : DebugLaunch.statsCircle ? .circle
        : DebugLaunch.statsTraining ? .training
        : DebugLaunch.statsMatches ? .matches : .progress
    /// A DEBUG launch for one of the settings screens opens them first.
    @State private var path: [Route] = Self.debugPath()
    @State private var pickingSport = false
    @State private var surveying: SurveyTarget?
    /// A DEBUG launch's drill (`PLAYERZ_DRILL`) is opened once, when the list is in.
    @State private var debugDrillOpened = false

    enum Showing: Hashable { case progress, matches, training, circle, teams }
    enum Route: Hashable {
        case settings
        /// A drill of «Тренировка», by its id.
        case drill(String)
        /// «Кръг»'s search to add a player.
        case circleSearch
        /// A player's card, from «Кръг», by their id.
        case player(String)
        /// A saved team, from «Отбори», by its id.
        case team(String)
        /// A sport's national ranking, from «Прогрес» (#155).
        case ranking(String)
        /// «Класиране» in «Настройки», where the level is shown or hidden.
        case ratings
    }

    private static func debugPath() -> [Route] {
        if DebugLaunch.profile != nil { return [.settings] }
        if DebugLaunch.circleSearch != nil { return [.circleSearch] }
        if let team = DebugLaunch.team, !team.isEmpty { return [.team(team)] }
        return DebugLaunch.circlePlayer.map { [.player($0)] } ?? []
    }

    struct SurveyTarget: Identifiable {
        let survey: Components.Schemas.SkillSurvey
        var id: String { survey.sport }
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                switch showing {
                case .progress:
                    StatsProgressView(
                        model: model,
                        session: session,
                        openSurvey: { open($0) },
                        openRanking: { path.append(.ranking($0)) },
                        openRatingSetting: { path.append(.ratings) }
                    )
                case .matches:
                    StatsMatchesView(model: model, session: session)
                case .training:
                    TrainingView(
                        model: training,
                        session: session,
                        statsSport: model.shownSport,
                        statsReady: model.phase != .loading
                    )
                case .circle:
                    CircleView(model: circle, session: session)
                case .teams:
                    TeamsView(model: teams, session: session) { path.append(.team($0)) }
                }
            }
            .brandPage()
            // Hidden with the system bar, but still what a pushed screen's back button says.
            .navigationTitle(String(localized: "profile.title"))
            .brandChipBar {
                BrandChipRow {
                    BrandChip(String(localized: "stats.tab.progress"), isSelected: showing == .progress) {
                        showing = .progress
                    }
                    BrandChip(String(localized: "stats.tab.matches"), isSelected: showing == .matches) {
                        showing = .matches
                    }
                    BrandChip(String(localized: "stats.tab.training"), isSelected: showing == .training) {
                        showing = .training
                    }
                    BrandChip(String(localized: "stats.tab.circle"), isSelected: showing == .circle) {
                        showing = .circle
                    }
                    BrandChip(String(localized: "stats.tab.teams"), isSelected: showing == .teams) {
                        showing = .teams
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(String(localized: "stats.tabs"))
            }
            .brandHeader(.title(String(localized: "profile.title"))) {
                // On «Тренировка» the pill is the training sport: the sports
                // with drills, which «Прогрес» may not have.
                // «Кръг» is the same in every sport: no pill. «Отбори» is football's.
                if showing == .circle || showing == .teams {
                    EmptyView()
                } else if showing == .training {
                    if let sport = training.sport {
                        BrandHeaderPill(
                            title: GameText.sport(sport),
                            systemImage: GameSport.symbol(sport),
                            showsChevron: training.sports.count > 1
                        ) { pickingSport = true }
                        .disabled(training.sports.count < 2)
                    }
                } else if let sport = model.shownSport {
                    BrandHeaderPill(
                        title: GameText.sport(sport),
                        systemImage: GameSport.symbol(sport),
                        showsChevron: model.offeredSports.count > 1
                    ) { pickingSport = true }
                    .disabled(model.offeredSports.count < 2)
                }
            } actions: {
                BrandHeaderButton(systemImage: "gearshape", label: String(localized: "profile.settings")) {
                    path.append(.settings)
                }
                .accessibilityIdentifier("header.settings")
                BrandHeaderActions(session: session)
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .settings:
                    ProfileSettingsView(session: session)
                case let .drill(id):
                    if let item = training.drill(id) {
                        DrillDetailView(item: item, sport: training.sport ?? "")
                    }
                case .circleSearch:
                    CircleSearchView(model: circle, session: session)
                case let .player(id):
                    // «Пиши» opens the conversation over the tabs, as a notice's does.
                    PlayerCardView(userId: id, session: session) { session.open(.conversation($0)) }
                case let .team(id):
                    TeamView(teamId: id, session: session) {
                        path.removeLast()
                        Task { await teams.load(session) }
                    }
                case let .ranking(sport):
                    NationalRankingView(sport: sport, session: session)
                case .ratings:
                    MyRatingsView(session: session)
                }
            }
            .brandSheet(isPresented: $pickingSport) {
                if showing == .training {
                    TrainingSportSheet(model: training, isPresented: $pickingSport)
                } else {
                    sportSheet
                }
            }
            .sheet(item: $surveying) { target in
                SkillSurveyView(survey: target.survey) { answers in
                    await model.submit(answers, sport: target.survey.sport, session)
                } done: {
                    surveying = nil
                    Task { await reload() }
                }
                .outsideShellBar()
            }
        }
        .task {
            if let sport = DebugLaunch.statsSport { model.sport = sport }
            await reload()
            if DebugLaunch.survey, let survey = model.survey { surveying = SurveyTarget(survey: survey) }
        }
        .onChange(of: showing) { _, now in
            if now == .matches { Task { await model.loadMatches(session) } }
        }
        .onChange(of: model.sport) { Task { await reload() } }
        // Back from «Класиране» or «Настройки»: a level shown or hidden
        // there moves the national place (#155).
        .onChange(of: path) { before, now in
            let settings: Set<Route> = [.ratings, .settings]
            if !Set(before).isDisjoint(with: settings), Set(now).isDisjoint(with: settings) {
                Task { await model.load(session) }
            }
        }
        .onChange(of: training.phase) { _, phase in
            if phase == .loaded { openDebugDrill() }
        }
        // A close-circle notice: «Кръг», on its first page.
        .onChange(of: session.circleRequested, initial: true) { _, asked in
            guard asked else { return }
            session.circleRequested = false
            showing = .circle
            path = []
            Task { await circle.load(session) }
        }
        // Back on this tab: a result entered elsewhere is in the figures.
        .onShellTabReturn { await reload() }
    }

    private func reload() async {
        await model.load(session)
        if showing == .matches { await model.loadMatches(session) }
    }

    private func open(_ survey: Components.Schemas.SkillSurvey) {
        surveying = SurveyTarget(survey: survey)
    }

    /// DEBUG only (`PLAYERZ_DRILL=<id>|first|last`): the drill open, for a screenshot.
    private func openDebugDrill() {
        guard !debugDrillOpened, let wanted = DebugLaunch.drill else { return }
        let ids = training.drills.map(\.id)
        guard let id = DebugLaunch.listed(wanted) ?? DebugLaunch.pick("drill", wanted, from: ids), ids.contains(id) else { return }
        debugDrillOpened = true
        path.append(.drill(id))
    }

    private var sportSheet: some View {
        BrandDarkSheet(
            title: String(localized: "stats.sport.title"),
            subtitle: String(localized: "stats.sport.subtitle")
        ) {
            ForEach(model.offeredSports, id: \.self) { sport in
                BrandSheetRow(
                    title: GameText.sport(sport),
                    systemImage: GameSport.symbol(sport),
                    isSelected: model.shownSport == sport
                ) {
                    pickingSport = false
                    model.sport = sport
                }
            }
        }
    }
}
