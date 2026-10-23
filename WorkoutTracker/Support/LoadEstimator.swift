import Foundation

/// Suggests a starting weight for a rep target from an estimated one rep max.
@MainActor
enum LoadEstimator {
    /// Inverts the Epley formula and rounds to a load that can be set up: a multiple of the
    /// smallest plate pair on a barbell, or the weight wheel step otherwise.
    static func weight(forReps reps: Int, e1RM: Double, equipment: Equipment, settings: AppSettings) -> Double {
        guard e1RM > 0 else { return 0 }
        let raw = reps <= 1 ? e1RM : e1RM / (1 + Double(reps) / 30)
        let display = settings.display(raw)
        let step: Double
        if equipment == .barbell, let smallest = settings.plates.min() {
            step = smallest * 2
        } else {
            step = settings.weightStep
        }
        var rounded = (display / step).rounded() * step
        if equipment == .barbell {
            rounded = max(rounded, settings.barWeight)
        }
        return settings.kilograms(fromDisplay: rounded)
    }
}
