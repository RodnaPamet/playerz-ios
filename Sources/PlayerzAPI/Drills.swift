import Foundation

/// The rules behind «Профил» → «Тренировка» (playerz-ios#130), out of the
/// views so they are tested: which sport the chip opens on, and which
/// equipment items the app words.
public enum Drills {
    /// The equipment items this build words, in the spec's order
    /// (`DrillEquipment`'s known values). The set is open: drills for another
    /// sport will add items.
    public static let knownEquipment: [String] = [
        "ball", "cones", "wall", "goal", "racket", "balls", "target", "ladder", "hurdles", "net",
    ]

    /// The items a drill shows, in its own order: the known ones, each once.
    /// An item a newer server adds is left out rather than shown as a raw key.
    public static func shownEquipment(_ items: [String]) -> [String] {
        var seen: Set<String> = []
        return items.filter { knownEquipment.contains($0) && seen.insert($0).inserted }
    }

    /// The sport to ask the server for first, before it has said which
    /// sports have drills: the one picked on the chip, else the stats
    /// sport (football for 5-a-side), else the first sport the app knows.
    /// Every answer lists the sports with drills, so any sport will do.
    public static func firstAsk(picked: String?, stats: String?) -> String {
        picked ?? candidate(stats) ?? Sports.known[0]
    }

    /// The sport «Тренировка» opens on (owner 2026-12-03): the stats sport
    /// when it has drills, football for 5-a-side, else the first sport with
    /// drills (the server's `sports`, in the registry's order). Nil when no
    /// sport has drills.
    public static func defaultSport(stats: String?, withDrills sports: [String]) -> String? {
        if let wanted = candidate(stats), sports.contains(wanted) { return wanted }
        return sports.first
    }

    private static func candidate(_ stats: String?) -> String? {
        stats == "FOOTBALL5" ? "FOOTBALL" : stats
    }
}
