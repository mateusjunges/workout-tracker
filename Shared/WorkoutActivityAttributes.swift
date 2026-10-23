import ActivityKit
import Foundation

/// Live Activity shown on the lock screen and in the Dynamic Island while a workout is running.
struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var workoutName: String
        var exerciseName: String
        /// e.g. "Set 2 of 4" or "Biset · Set 2 of 3".
        var detail: String
        /// Formatted load, e.g. "82.5 kg" or "BW".
        var load: String
        var reps: Int
        /// Weight unit shown on the weight stepper.
        var unit: String
        /// Per side plate breakdown for barbell exercises.
        var plates: String?
        var restStart: Date?
        var restEnd: Date?
        var doneSets: Int
        var totalSets: Int
        var allDone: Bool
    }

    var startedAt: Date
}
