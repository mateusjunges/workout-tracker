import Foundation
import SwiftData
import Testing
@testable import WorkoutTracker

@MainActor
struct BackupTests {
    /// A program with a phase plan, an override, a rest time, a biset and one finished workout.
    @discardableResult
    private func populate(_ store: TestStore) -> Workout {
        let strength = store.phase("Strength", sets: 4, reps: 8, seedKey: "strength")
        let hypertrophy = store.phase("Hypertrophy", sets: 3, reps: 15, seedKey: "hypertrophy")
        let program = store.program("Treino 1", plan: [(strength, 4), (hypertrophy, 4), (strength, 4)])
        let squat = store.exercise("Squat", .legs, seedKey: "squat")
        let curl = store.exercise("Leg Curl", .legs, .machine, seedKey: "leg-curl")
        let day = store.routine("Quads", in: program, exercises: [squat, curl])
        let items = day.sortedItems
        items[0].restSeconds = 180
        SetGroups.pairWithNext(items[0], in: items)
        let override = PhaseOverride(sets: 3, reps: 12)
        store.context.insert(override)
        override.item = items[1]
        override.phase = strength
        return store.finishedWorkout(daysAgo: 2, phase: strength, program: program, routine: day, [
            (squat, [(100, 8), (100, 8), (100, 7)]),
            (curl, [(45, 12)]),
        ])
    }

    private func roundTrip(from source: TestStore, into target: TestStore) throws -> Backup.RestoreSummary {
        let data = try Backup.make(from: source.context).encoded()
        return try Backup.decode(data).restore(into: target.context)
    }

    @Test func restoresEverythingIntoAnEmptyStore() throws {
        let source = try TestStore()
        let original = populate(source)
        let target = try TestStore()

        let summary = try roundTrip(from: source, into: target)

        #expect(summary.workouts == 1)
        #expect(summary.programs == 1)
        #expect(summary.routines == 1)
        #expect(summary.phases == 2)
        #expect(summary.exercises == 2)

        let program = try #require(try target.context.fetch(FetchDescriptor<Program>()).first)
        #expect(program.name == "Treino 1")
        #expect(program.sortedSteps.compactMap(\.phase?.name) == ["Strength", "Hypertrophy", "Strength"])
        #expect(program.currentStepIndex == 0)
        #expect(program.currentPhase?.name == "Strength")

        let items = try #require(program.sortedRoutines.first).sortedItems
        #expect(items.map { $0.exercise?.name } == ["Squat", "Leg Curl"])
        #expect(items[0].restSeconds == 180)
        #expect(items[0].groupID != nil)
        #expect(items[0].groupID == items[1].groupID)
        let strength = program.currentPhase
        #expect(items[1].targets(for: strength).sets == 3)
        #expect(items[1].targets(for: strength).reps == 12)
        #expect(items[0].targets(for: strength).sets == 4)
        #expect(items[0].targets(for: strength).reps == 8)

        let workout = try #require(try target.context.fetch(FetchDescriptor<Workout>()).first)
        #expect(workout.uuid == original.uuid)
        #expect(workout.phaseName == "Strength")
        #expect(workout.phase === strength)
        #expect(workout.program === program)
        #expect(workout.routine?.name == "Quads")
        #expect(workout.sortedEntries[0].sortedSets.map(\.weightKg) == [100, 100, 100])
        #expect(workout.sortedEntries[0].sortedSets.map(\.reps) == [8, 8, 7])
    }

    @Test func restoringTheSameBackupTwiceAddsNothing() throws {
        let source = try TestStore()
        populate(source)
        let target = try TestStore()

        _ = try roundTrip(from: source, into: target)
        let second = try roundTrip(from: source, into: target)

        #expect(second.message == "Everything in this backup is already on this device.")
        #expect(try target.count(Workout.self) == 1)
        #expect(try target.count(WorkoutSet.self) == 4)
        #expect(try target.count(Exercise.self) == 2)
    }

    @Test func matchesBuiltInExercisesBySeedKey() throws {
        let source = try TestStore()
        populate(source)
        let target = try TestStore()
        let localSquat = target.exercise("Squat", .legs, seedKey: "squat")

        _ = try roundTrip(from: source, into: target)

        #expect(try target.count(Exercise.self) == 2)
        let workout = try #require(try target.context.fetch(FetchDescriptor<Workout>()).first)
        #expect(workout.sortedEntries[0].exercise === localSquat)
    }
}

@MainActor
struct DataMaintenanceTests {
    @Test func mergesLibrariesSeededOnTwoDevices() throws {
        let store = try TestStore()
        let yesterday = Date.now.addingTimeInterval(-86_400)

        // The first device seeded yesterday; a second device seeded its own copies today.
        let bench = store.exercise("Bench Press", seedKey: "bench-press", createdAt: yesterday)
        let benchCopy = store.exercise("Bench Press", seedKey: "bench-press")
        let strength = store.phase("Strength", sets: 4, reps: 8, seedKey: "strength", createdAt: yesterday)
        let strengthCopy = store.phase("Strength", sets: 4, reps: 8, seedKey: "strength")
        let program = store.program("My program", plan: [(strength, 4)], seedKey: "starter-program", createdAt: yesterday)
        let programCopy = store.program("My program", plan: [(strengthCopy, 4)], seedKey: "starter-program")
        let chest = store.routine("Chest", in: program, exercises: [bench], seedKey: "chest", createdAt: yesterday)
        let chestCopy = store.routine("Chest", in: programCopy, exercises: [benchCopy], seedKey: "chest")
        // A workout was logged on the second device before the merge.
        let workout = store.finishedWorkout(daysAgo: 0, phase: strengthCopy, program: programCopy, routine: chestCopy, [
            (benchCopy, [(80, 8)]),
        ])
        try store.context.save()

        DataMaintenance.run(store.context)

        #expect(try store.count(Exercise.self) == 1)
        #expect(try store.count(Phase.self) == 1)
        #expect(try store.count(Program.self) == 1)
        #expect(try store.count(Routine.self) == 1)
        #expect(workout.sortedEntries[0].exercise === bench)
        #expect(workout.phase === strength)
        #expect(workout.program === program)
        #expect(workout.routine === chest)
        #expect(program.sortedSteps.first?.phase === strength)
    }

    @Test func removesDaysLeftWithoutNameOrExercises() throws {
        let store = try TestStore()
        let program = store.program()
        _ = store.routine("", in: program, exercises: [])
        _ = store.routine(" \t", in: program, exercises: [])
        let named = store.routine("Legs", in: program, exercises: [])
        let unnamedWithExercises = store.routine("", in: program, exercises: [store.exercise("Squat", .legs)])
        try store.context.save()

        DataMaintenance.tidyRoutines(store.context)

        #expect(try store.count(Routine.self) == 2)
        #expect(program.sortedRoutines.contains { $0 === named })
        #expect(program.sortedRoutines.contains { $0 === unnamedWithExercises })
    }

    @Test func trimsStrayWhitespaceFromDayNames() throws {
        let store = try TestStore()
        let quads = store.routine("Quads\t", in: store.program(), exercises: [store.exercise("Squat", .legs)])
        try store.context.save()

        DataMaintenance.tidyRoutines(store.context)

        #expect(quads.name == "Quads")
    }
}
