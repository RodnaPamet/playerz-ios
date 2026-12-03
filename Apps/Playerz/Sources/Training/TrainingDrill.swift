import PlayerzAPI

/// A drill as «Тренировка» shows it: the server's texts in the app's
/// language, and its animation made once into the sampler's model.
struct TrainingDrill: Identifiable {
    let drill: Components.Schemas.Drill
    /// Nil when the animation cannot be drawn (a figure without keys): the
    /// card and the detail still show the texts.
    let animation: DrillMotion.Animation?

    var id: String { drill.id }
}
