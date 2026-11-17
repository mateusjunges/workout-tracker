import Foundation

/// How a finished workout went, compared with the sessions before it.
struct WorkoutRecap {
    struct Record {
        let e1RM: Double
        let previous: Double
    }

    struct ExerciseResult: Identifiable {
        let id: UUID
        let name: String
        let equipment: Equipment?
        let setCount: Int
        /// The set with the highest estimated 1RM, or the most reps when there is no weight.
        let bestWeightKg: Double
        let bestReps: Int
        /// Change in best e1RM since the last session in the same phase.
        let e1RMChange: Double?
        /// Set when the best e1RM beat every earlier session.
        let record: Record?
    }

    let exercises: [ExerciseResult]
    /// Volume of the last time this routine was done in the same phase. Phases change the sets and
    /// reps, so volume from another phase says little.
    let previousVolumeKg: Double?

    var records: [ExerciseResult] { exercises.filter { $0.record != nil } }

    init(_ workout: Workout) {
        exercises = workout.sortedEntries.compactMap { Self.result(of: $0, in: workout) }
        previousVolumeKg = (workout.routine?.workouts ?? [])
            .filter { $0.finishedAt != nil && $0.startedAt < workout.startedAt && $0.phaseName == workout.phaseName }
            .max { $0.startedAt < $1.startedAt }?
            .volumeKg
    }

    private static func result(of entry: WorkoutEntry, in workout: Workout) -> ExerciseResult? {
        guard let best = entry.doneSets.max(by: { ($0.e1RM, $0.reps) < ($1.e1RM, $1.reps) }) else { return nil }
        let exercise = entry.exercise
        var e1RMChange: Double?
        var record: Record?
        if let exercise, exercise.isWeighted {
            let earlier = exercise.sessions.filter { $0.entry !== entry && $0.date < workout.startedAt }
            if let last = exercise.lastSession(before: workout, in: workout.phase) {
                e1RMChange = entry.bestE1RM - last.bestE1RM
            }
            if let previous = earlier.map(\.bestE1RM).max(), entry.bestE1RM > previous + 0.01 {
                record = Record(e1RM: entry.bestE1RM, previous: previous)
            }
        }
        return ExerciseResult(
            id: entry.uuid,
            name: exercise?.displayName ?? String(localized: "Exercise", bundle: .app, locale: .app),
            equipment: exercise?.equipment,
            setCount: entry.doneSets.count,
            bestWeightKg: best.weightKg,
            bestReps: best.reps,
            e1RMChange: e1RMChange,
            record: record
        )
    }
}

extension Workout {
    /// "1h 28m".
    var durationText: String {
        Duration.seconds(duration).formatted(.units(allowed: [.hours, .minutes], width: .narrow).locale(.app))
    }
}
