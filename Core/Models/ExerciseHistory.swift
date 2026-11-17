import Foundation

/// One finished workout's worth of done sets for a single exercise.
struct ExerciseSession: Identifiable {
    let entry: WorkoutEntry
    let date: Date
    let sets: [WorkoutSet]

    var id: ObjectIdentifier { ObjectIdentifier(entry) }
    var phase: Phase? { entry.workout?.phase }
    var phaseName: String { entry.workout?.phaseDisplayName ?? String(localized: "No phase", bundle: .app, locale: .app) }
    var bestE1RM: Double { sets.map(\.e1RM).max() ?? 0 }
    var topWeightKg: Double { sets.map(\.weightKg).max() ?? 0 }
    var maxReps: Int { sets.map(\.reps).max() ?? 0 }
    var volumeKg: Double { sets.reduce(0) { $0 + $1.weightKg * Double($1.reps) } }
}

extension Exercise {
    /// Finished sessions for this exercise, oldest first.
    var sessions: [ExerciseSession] {
        (entries ?? [])
            .compactMap { entry -> ExerciseSession? in
                guard let workout = entry.workout, workout.finishedAt != nil else { return nil }
                let done = entry.doneSets
                guard !done.isEmpty else { return nil }
                return ExerciseSession(entry: entry, date: workout.startedAt, sets: done)
            }
            .sorted { $0.date < $1.date }
    }

    /// The most recent finished session that happened before the given workout, optionally
    /// limited to one phase.
    func lastSession(before workout: Workout?, in phase: Phase? = nil) -> ExerciseSession? {
        let cutoff = workout?.startedAt ?? .distantFuture
        return sessions.last { session in
            session.entry.workout !== workout && session.date < cutoff && (phase == nil || session.phase === phase)
        }
    }

    var isWeighted: Bool { equipment != .bodyweight }
}
