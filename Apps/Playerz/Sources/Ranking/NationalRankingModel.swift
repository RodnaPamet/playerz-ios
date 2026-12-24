import Foundation
import Observation
import PlayerzAPI

/// A sport's national ranking (playerz-ios#155, projectZ#795): `GET
/// /rankings/{sport}` from the top, a page at a time, the next one asked for
/// with the page before's `nextCursor`.
@MainActor
@Observable
final class NationalRankingModel {
    enum Phase { case loading, loaded, failed }

    typealias Row = Components.Schemas.NationalRankingPage.itemsPayloadPayload

    let sport: String
    private(set) var phase: Phase = .loading
    private(set) var rows: [Row] = []
    /// Everyone ranked in the sport, those in a block with the caller too.
    private(set) var total = 0
    private(set) var nextCursor: String?
    private(set) var loadingMore = false
    /// The next page did not come: «Още» asks again.
    private(set) var moreFailed = false

    init(sport: String) {
        self.sport = sport
    }

    #if DEBUG
    /// DebugHarness: a list already in, with no server.
    init(sport: String, rows: [Row], total: Int, nextCursor: String?) {
        self.sport = sport
        self.rows = rows
        self.total = total
        self.nextCursor = nextCursor
        phase = .loaded
    }
    #endif

    /// The first page, again on a pull.
    func load(_ session: SessionModel) async {
        guard let client = await session.client() else {
            if rows.isEmpty { phase = .failed }
            return
        }
        do {
            let page = try await client.listNationalRanking(path: .init(sport: sport)).ok.body.json.data
            rows = page.items
            total = page.total
            nextCursor = page.nextCursor
            moreFailed = false
            phase = .loaded
        } catch {
            // A failed reload keeps what is shown.
            if rows.isEmpty { phase = .failed }
        }
    }

    /// The page after the last row, once at a time. A reply to a cursor that
    /// a pull has since replaced is dropped, and the page after the reloaded
    /// rows is asked for instead: appended, it would leave a gap.
    func loadMore(_ session: SessionModel) async {
        guard nextCursor != nil, !loadingMore else { return }
        loadingMore = true
        defer { loadingMore = false }
        while let cursor = nextCursor {
            moreFailed = false
            let page = try? await session.client()?
                .listNationalRanking(path: .init(sport: sport), query: .init(cursor: cursor))
                .ok.body.json.data
            guard nextCursor == cursor else { continue }
            guard let page else {
                moreFailed = true
                return
            }
            rows += Self.after(rows.last?.position ?? 0, page.items)
            total = page.total
            nextCursor = page.nextCursor
            return
        }
    }

    /// The rows of a page that come after `place`: a second guard, so a page
    /// never lists anyone twice.
    nonisolated static func after(_ place: Int, _ rows: [Row]) -> [Row] {
        rows.filter { $0.position > place }
    }
}
