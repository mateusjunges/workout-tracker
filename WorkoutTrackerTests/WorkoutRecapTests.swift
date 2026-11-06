import Foundation
import Testing
@testable import WorkoutTracker

@MainActor
struct WorkoutRecapTests {
    @Test func aRecordHasToBeatEveryEarlierSession() throws {
        let store = try TestStore()
        let bench = store.exercise("Bench Press")
        let row = store.exercise("Barbell Row", .back)
        store.finishedWorkout(daysAgo: 7, [(bench, [(100, 5)]), (row, [(120, 5)])])
        store.finishedWorkout(daysAgo: 3, [(row, [(80, 5)])])

        let recap = WorkoutRecap(store.finishedWorkout(daysAgo: 0, [(bench, [(105, 5)]), (row, [(100, 5)])]))

        #expect(recap.records.map(\.name) == ["Bench Press"])
        let record = try #require(recap.records.first?.record)
        #expect(abs(record.previous - 116.67) < 0.01)
        #expect(abs(record.e1RM - 122.5) < 0.01)
    }

    @Test func aFirstSessionIsNotARecord() throws {
        let store = try TestStore()

        let recap = WorkoutRecap(store.finishedWorkout(daysAgo: 0, [(store.exercise("Bench Press"), [(100, 5)])]))

        #expect(recap.records.isEmpty)
        #expect(recap.exercises[0].e1RMChange == nil)
    }

    @Test func showsTheBestSetOfEachExercise() throws {
        let store = try TestStore()
        let bench = store.exercise("Bench Press")
        let pullUp = store.exercise("Pull-up", .back, .bodyweight)

        let recap = WorkoutRecap(store.finishedWorkout(daysAgo: 0, [
            (bench, [(100, 8), (110, 5), (90, 10)]),
            (pullUp, [(0, 8), (0, 12), (0, 10)]),
        ]))

        #expect(recap.exercises[0].setCount == 3)
        #expect(recap.exercises[0].bestWeightKg == 110)
        #expect(recap.exercises[0].bestReps == 5)
        #expect(recap.exercises[1].bestReps == 12)
    }

    @Test func comparesProgressWithinThePhase() throws {
        let store = try TestStore()
        let strength = store.phase("Strength", sets: 4, reps: 5)
        let endurance = store.phase("Endurance", sets: 2, reps: 15)
        let bench = store.exercise("Bench Press")
        let day = store.routine("Chest", in: nil, exercises: [bench])
        store.finishedWorkout(daysAgo: 7, phase: strength, routine: day, [(bench, [(100, 5), (100, 5)])])
        store.finishedWorkout(daysAgo: 3, phase: endurance, routine: day, [(bench, [(60, 15)])])

        let recap = WorkoutRecap(store.finishedWorkout(daysAgo: 0, phase: strength, routine: day, [(bench, [(105, 5)])]))

        #expect(recap.previousVolumeKg == 1_000)
        #expect(abs((recap.exercises[0].e1RMChange ?? 0) - 5.83) < 0.01)
    }

    @Test func nothingToCompareWithWithoutARoutine() throws {
        let store = try TestStore()
        let bench = store.exercise("Bench Press")
        store.finishedWorkout(daysAgo: 7, [(bench, [(100, 5)])])

        let recap = WorkoutRecap(store.finishedWorkout(daysAgo: 0, [(bench, [(105, 5)])]))

        #expect(recap.previousVolumeKg == nil)
    }
}
