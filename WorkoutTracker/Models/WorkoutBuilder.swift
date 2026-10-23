import Foundation
import SwiftData

/// Creates workouts, entries and sets with sensible defaults taken from past sessions.
@MainActor
enum WorkoutBuilder {
    @discardableResult
    static func startEmpty(in context: ModelContext) -> Workout {
        let workout = Workout(name: defaultName())
        context.insert(workout)
        let program = Program.active(in: context)
        workout.program = program
        setPhase(program?.currentPhase, on: workout)
        return workout
    }

    @discardableResult
    static func start(routine: Routine, in context: ModelContext, settings: AppSettings? = nil) -> Workout {
        let workout = Workout(name: routine.name)
        context.insert(workout)
        workout.routine = routine
        workout.program = routine.program ?? Program.active(in: context)
        let phase = workout.program?.currentPhase
        setPhase(phase, on: workout)
        for item in routine.sortedItems {
            guard let exercise = item.exercise else { continue }
            let targets = item.targets(for: phase)
            let entry = addEntry(for: exercise, to: workout, sets: targets.sets, reps: targets.reps, in: context, settings: settings)
            entry.groupID = item.groupID
            entry.restSeconds = item.restSeconds
        }
        routine.lastUsedAt = .now
        return workout
    }

    @discardableResult
    static func repeatWorkout(_ source: Workout, in context: ModelContext, settings: AppSettings? = nil) -> Workout {
        let workout = Workout(name: source.name)
        context.insert(workout)
        let program = Program.active(in: context)
        workout.program = program
        setPhase(program?.currentPhase, on: workout)
        if let routine = source.routine, routine.program === program {
            workout.routine = routine
        }
        for entry in source.sortedEntries {
            guard let exercise = entry.exercise else { continue }
            let copy = addEntry(for: exercise, to: workout, sets: max(entry.doneSets.count, 1), reps: nil, in: context, settings: settings)
            copy.groupID = entry.groupID
            copy.restSeconds = entry.restSeconds
        }
        return workout
    }

    /// Adds an exercise to a workout. Sets follow the workout's phase; weights come from the last
    /// session in the same phase, or are estimated from the latest estimated 1RM when the exercise
    /// has not been done in this phase yet.
    @discardableResult
    static func addEntry(
        for exercise: Exercise,
        to workout: Workout,
        sets count: Int? = nil,
        reps: Int? = nil,
        in context: ModelContext,
        settings: AppSettings? = nil
    ) -> WorkoutEntry {
        let settings = settings ?? AppServices.settings
        let entry = WorkoutEntry(order: (workout.sortedEntries.map(\.order).max() ?? -1) + 1)
        context.insert(entry)
        entry.workout = workout
        entry.exercise = exercise

        let phase = workout.phase
        let samePhase = exercise.lastSession(before: workout, in: phase)?.sets ?? []
        let latest = exercise.lastSession(before: workout)
        let targetReps = reps ?? phase?.reps
        let total = count ?? phase?.sets ?? (samePhase.isEmpty ? 3 : samePhase.count)

        for index in 0..<total {
            let source = samePhase.isEmpty ? nil : samePhase[min(index, samePhase.count - 1)]
            let setReps = targetReps ?? source?.reps ?? 10
            let weight: Double
            if let source {
                weight = source.weightKg
            } else if let latest {
                weight = LoadEstimator.weight(
                    forReps: setReps, e1RM: latest.bestE1RM, equipment: exercise.equipment, settings: settings
                )
            } else {
                weight = 0
            }
            let set = WorkoutSet(order: index, weightKg: weight, reps: setReps)
            context.insert(set)
            set.entry = entry
        }
        return entry
    }

    private static func setPhase(_ phase: Phase?, on workout: Workout) {
        workout.phase = phase
        workout.phaseName = phase?.name
    }

    @discardableResult
    static func addSet(to entry: WorkoutEntry, in context: ModelContext) -> WorkoutSet {
        let last = entry.sortedSets.last
        let set = WorkoutSet(
            order: (last?.order ?? -1) + 1,
            weightKg: last?.weightKg ?? 0,
            reps: last?.reps ?? 10
        )
        context.insert(set)
        set.entry = entry
        return set
    }

    /// Drops unfinished sets and empty exercises, then marks the workout as finished.
    static func finish(_ workout: Workout, in context: ModelContext) {
        var remaining: [WorkoutEntry] = []
        for entry in workout.sortedEntries {
            for set in entry.sortedSets where !set.isDone {
                context.delete(set)
            }
            if entry.sortedSets.allSatisfy({ !$0.isDone }) {
                context.delete(entry)
            } else {
                remaining.append(entry)
            }
        }
        SetGroups.normalize(remaining)
        workout.finishedAt = .now
        try? context.save()
    }

    static func defaultName(for date: Date = .now) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<12: return "Morning workout"
        case 12..<17: return "Afternoon workout"
        case 17..<22: return "Evening workout"
        default: return "Night workout"
        }
    }
}
