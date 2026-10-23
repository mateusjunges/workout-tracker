import Foundation
import SwiftData
@testable import WorkoutTracker

/// An in-memory store with the app's schema, plus factories for the records tests need.
@MainActor
final class TestStore {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        let configuration = ModelConfiguration(schema: AppServices.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: AppServices.schema, configurations: configuration)
    }

    @discardableResult
    func exercise(
        _ name: String,
        _ muscle: MuscleGroup = .chest,
        _ equipment: Equipment = .barbell,
        seedKey: String? = nil,
        createdAt: Date = .now
    ) -> Exercise {
        let exercise = Exercise(name: name, muscle: muscle, equipment: equipment, seedKey: seedKey)
        exercise.createdAt = createdAt
        context.insert(exercise)
        return exercise
    }

    @discardableResult
    func phase(_ name: String, sets: Int, reps: Int, seedKey: String? = nil, createdAt: Date = .now) -> Phase {
        let phase = Phase(name: name, sets: sets, reps: reps, seedKey: seedKey)
        phase.createdAt = createdAt
        context.insert(phase)
        return phase
    }

    /// A program following `plan`, started at its first step.
    @discardableResult
    func program(_ name: String = "Program", plan: [(Phase, Int)] = [], seedKey: String? = nil, createdAt: Date = .now) -> Program {
        let program = Program(name: name, seedKey: seedKey)
        program.createdAt = createdAt
        context.insert(program)
        if !plan.isEmpty {
            program.setPlan(plan.map { ($0.0, $0.1) }, in: context)
            program.startStep(at: 0)
        }
        return program
    }

    @discardableResult
    func routine(_ name: String, in program: Program?, order: Int = 0, exercises: [Exercise], seedKey: String? = nil, createdAt: Date = .now) -> Routine {
        let routine = Routine(name: name, seedKey: seedKey)
        routine.order = order
        routine.createdAt = createdAt
        context.insert(routine)
        routine.program = program
        for (index, exercise) in exercises.enumerated() {
            let item = RoutineItem(order: index)
            context.insert(item)
            item.routine = routine
            item.exercise = exercise
        }
        return routine
    }

    /// A workout in progress with `sets` unlogged sets per exercise.
    @discardableResult
    func activeWorkout(_ exercises: [Exercise], sets: Int, weightKg: Double = 60, reps: Int = 10) -> Workout {
        let workout = Workout(name: "Workout")
        context.insert(workout)
        for (order, exercise) in exercises.enumerated() {
            let entry = WorkoutEntry(order: order)
            context.insert(entry)
            entry.workout = workout
            entry.exercise = exercise
            for index in 0..<sets {
                let set = WorkoutSet(order: index, weightKg: weightKg, reps: reps)
                context.insert(set)
                set.entry = entry
            }
        }
        return workout
    }

    /// A finished workout `daysAgo` days in the past whose sets were all logged.
    @discardableResult
    func finishedWorkout(
        daysAgo: Int,
        phase: Phase? = nil,
        program: Program? = nil,
        routine: Routine? = nil,
        _ entries: [(Exercise, [(weightKg: Double, reps: Int)])]
    ) -> Workout {
        let start = Date.now.addingTimeInterval(-Double(daysAgo) * 86_400)
        let workout = Workout(name: routine?.name ?? "Workout", startedAt: start)
        context.insert(workout)
        workout.finishedAt = start.addingTimeInterval(3_600)
        workout.phase = phase
        workout.phaseName = phase?.name
        workout.program = program
        workout.routine = routine
        for (order, (exercise, sets)) in entries.enumerated() {
            let entry = WorkoutEntry(order: order)
            context.insert(entry)
            entry.workout = workout
            entry.exercise = exercise
            for (index, set) in sets.enumerated() {
                let model = WorkoutSet(order: index, weightKg: set.weightKg, reps: set.reps, isDone: true)
                context.insert(model)
                model.entry = entry
            }
        }
        return workout
    }

    func count<T: PersistentModel>(_ type: T.Type) throws -> Int {
        try context.fetchCount(FetchDescriptor<T>())
    }
}

/// A defaults suite of its own, so tests never touch the app's stored values.
func throwawayDefaults() -> UserDefaults {
    UserDefaults(suiteName: "tests.\(UUID().uuidString)")!
}

/// Settings kept in a throwaway defaults suite and never synced to iCloud.
@MainActor
func makeSettings(unit: WeightUnit = .kg) -> AppSettings {
    let settings = AppSettings(defaults: throwawayDefaults(), cloud: nil)
    settings.unit = unit
    return settings
}
