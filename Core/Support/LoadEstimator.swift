import Foundation

/// Suggests a starting weight for a rep target from an estimated one rep max.
@MainActor
enum LoadEstimator {
    /// Inverts the Epley formula and rounds to a weight on the exercise's scale: a load the user's
    /// plates can make on a barbell, or a multiple of the weight step otherwise.
    static func weight(forReps reps: Int, e1RM: Double, equipment: Equipment, settings: AppSettings) -> Double {
        guard e1RM > 0 else { return 0 }
        let raw = reps <= 1 ? e1RM : e1RM / (1 + Double(reps) / 30)
        let rounded = settings.weightScale(for: equipment).nearest(settings.display(raw))
        return settings.kilograms(fromDisplay: rounded)
    }
}
