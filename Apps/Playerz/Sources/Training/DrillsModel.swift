import Foundation
import Observation
import PlayerzAPI

/// What «Профил» → «Тренировка» shows (playerz-ios#130, owner 2026-12-03):
/// the drills of one sport (`GET /sports/{sport}/drills`), and the sports
/// that have drills for the header pill.
@MainActor
@Observable
final class DrillsModel {
    enum Phase { case loading, loaded, failed }

    private(set) var phase: Phase = .loading
    /// The sport whose drills are on show.
    private(set) var sport: String?
    /// Every sport with drills: the pill's choices.
    private(set) var sports: [String] = []
    private(set) var drills: [TrainingDrill] = []
    /// The sport picked on the pill; nil follows the stats sport.
    var picked: String?

    init(picked: String? = nil) {
        self.picked = picked
    }

    func drill(_ id: String) -> TrainingDrill? {
        drills.first { $0.id == id }
    }

    /// The picked sport's drills, or the default's (`Drills.defaultSport`):
    /// the stats sport when it has drills, football for 5-a-side, else the
    /// first sport with drills. Every answer lists the sports with drills, so
    /// before the first one the ask is a guess, and a sport without drills
    /// is followed by a second ask for the default.
    func load(statsSport: String?, _ session: SessionModel) async {
        let cache = DrillsCache.shared
        let ask = picked
            ?? Drills.defaultSport(stats: statsSport, withDrills: sports)
            ?? Drills.firstAsk(picked: nil, stats: statsSport)
        // A spinner only for a read that goes to the server.
        if sport != ask, cache.kept(ask) == nil { phase = .loading }
        let asked = await cache.read(ask, session: session)
        // A newer load owns the screen (a sport picked meanwhile cancels this
        // one): a late answer, or its failure, must not land over it.
        guard !Task.isCancelled else { return }
        guard var read = asked else {
            if sport != ask || drills.isEmpty { phase = .failed }
            return
        }
        if picked == nil,
           let wanted = Drills.defaultSport(stats: statsSport, withDrills: read.sports),
           wanted != read.sport {
            if cache.kept(wanted) == nil { phase = .loading }
            let other = await cache.read(wanted, session: session)
            guard !Task.isCancelled else { return }
            guard let other else {
                phase = .failed
                return
            }
            read = other
        }
        sport = read.sport
        sports = read.sports
        drills = read.drills
        phase = .loaded
    }
}
