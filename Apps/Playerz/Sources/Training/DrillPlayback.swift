import PlayerzAPI

/// How a drawing starts and holds still (owner 2026-12-03: no autoplay
/// under Reduce Motion; the poster instead).
enum DrillPlayback {
    /// Reduce Motion, as the system says or a DEBUG launch forces it
    /// (`PLAYERZ_REDUCE_MOTION=1`).
    static func reduceMotion(_ system: Bool) -> Bool {
        system || DebugLaunch.reduceMotion
    }

    /// Whether a drawing may start by itself: not under Reduce Motion, and
    /// not when a DEBUG launch holds every drawing at one time.
    static func autoplays(reduceMotion system: Bool) -> Bool {
        !reduceMotion(system) && DebugLaunch.drillTime == nil
    }

    /// A clock that holds one frame: the poster, or the time a DEBUG launch
    /// holds every drawing at (`PLAYERZ_DRILL_T`, for screenshots).
    static func still(_ animation: DrillMotion.Animation) -> DrillMotion.Clock {
        DrillMotion.Clock(at: DebugLaunch.drillTime ?? animation.posterTime, playing: false, now: .distantPast)
    }
}
