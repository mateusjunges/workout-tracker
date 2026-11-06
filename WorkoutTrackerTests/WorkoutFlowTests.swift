import Foundation
import SwiftData
import Testing
@testable import WorkoutTracker

@MainActor
struct WorkoutBuilderTests {
    @Test func startingADayUsesPhaseTargetsOverridesRestAndBisets() throws {
        let store = try TestStore()
        let strength = store.phase("Strength", sets: 4, reps: 8)
        let program = store.program(plan: [(strength, 4)])
        let bench = store.exercise("Bench Press")
        let raise = store.exercise("Lateral Raise", .shoulders, .dumbbell)
        let curl = store.exercise("Curl", .arms, .dumbbell)
        let day = store.routine("Upper", in: program, exercises: [bench, raise, curl])
        let items = day.sortedItems
        items[0].restSeconds = 150
        let override = PhaseOverride(sets: 3, reps: 12)
        store.context.insert(override)
        override.item = items[1]
        override.phase = strength
        SetGroups.pairWithNext(items[1], in: items)

        let workout = WorkoutBuilder.start(routine: day, in: store.context, settings: makeSettings())
        let entries = workout.sortedEntries

        #expect(workout.phase === strength)
        #expect(workout.phaseName == "Strength")
        #expect(workout.routine === day)
        #expect(workout.program === program)
        #expect(entries[0].sortedSets.count == 4)
        #expect(entries[0].sortedSets.allSatisfy { $0.reps == 8 })
        #expect(entries[0].restSeconds == 150)
        #expect(entries[1].sortedSets.count == 3)
        #expect(entries[1].sortedSets.allSatisfy { $0.reps == 12 })
        #expect(entries[1].groupID != nil)
        #expect(entries[1].groupID == entries[2].groupID)
    }

    @Test func prefillsWeightsFromTheSamePhase() throws {
        let store = try TestStore()
        let strength = store.phase("Strength", sets: 4, reps: 5)
        let hypertrophy = store.phase("Hypertrophy", sets: 3, reps: 10)
        let bench = store.exercise("Bench Press")
        store.finishedWorkout(daysAgo: 20, phase: hypertrophy, [(bench, [(75, 10), (75, 10), (72.5, 9)])])
        store.finishedWorkout(daysAgo: 3, phase: strength, [(bench, [(85, 5)])])
        let program = store.program(plan: [(hypertrophy, 4)])
        let day = store.routine("Chest", in: program, exercises: [bench])

        let workout = WorkoutBuilder.start(routine: day, in: store.context, settings: makeSettings())
        let sets = workout.sortedEntries[0].sortedSets

        // The heavier strength session is more recent, but the hypertrophy weights are the ones that fit.
        #expect(sets.map(\.weightKg) == [75, 75, 72.5])
        #expect(sets.allSatisfy { $0.reps == 10 })
    }

    @Test func estimatesWeightsForAPhaseNotDoneBefore() throws {
        let store = try TestStore()
        let strength = store.phase("Strength", sets: 4, reps: 5)
        let endurance = store.phase("Endurance", sets: 2, reps: 15)
        let bench = store.exercise("Bench Press")
        store.finishedWorkout(daysAgo: 3, phase: strength, [(bench, [(85, 5)])])
        let program = store.program(plan: [(endurance, 4)])
        let day = store.routine("Chest", in: program, exercises: [bench])

        let workout = WorkoutBuilder.start(routine: day, in: store.context, settings: makeSettings())

        #expect(workout.sortedEntries[0].sortedSets.map(\.weightKg) == [65, 65])
    }

    @Test func startsNewExercisesWithoutWeight() throws {
        let store = try TestStore()
        let strength = store.phase("Strength", sets: 4, reps: 8)
        let program = store.program(plan: [(strength, 4)])
        let day = store.routine("Legs", in: program, exercises: [store.exercise("Squat", .legs)])

        let workout = WorkoutBuilder.start(routine: day, in: store.context, settings: makeSettings())

        #expect(workout.sortedEntries[0].sortedSets.allSatisfy { $0.weightKg == 0 })
    }

    @Test func finishingDropsUnloggedSetsAndEmptyExercises() throws {
        let store = try TestStore()
        let workout = store.activeWorkout([store.exercise("Curl"), store.exercise("Pushdown")], sets: 2)
        let entries = workout.sortedEntries
        SetGroups.pairWithNext(entries[0], in: entries)
        entries[0].sortedSets[0].isDone = true

        WorkoutBuilder.finish(workout, in: store.context)

        #expect(workout.finishedAt != nil)
        #expect(workout.sortedEntries.count == 1)
        #expect(workout.sortedEntries[0].sortedSets.count == 1)
        // With its partner removed the curl is no longer part of a biset.
        #expect(workout.sortedEntries[0].groupID == nil)
    }
}

@MainActor
struct WorkoutSessionTests {
    private func makeSession(_ store: TestStore) -> (WorkoutSession, RestTimer) {
        let timer = RestTimer(defaults: throwawayDefaults(), notifies: false)
        return (WorkoutSession(container: store.container, settings: makeSettings(), restTimer: timer), timer)
    }

    @Test func aWorkoutEndingClearsItsRestAndSelection() throws {
        let store = try TestStore()
        let (session, timer) = makeSession(store)
        defer { timer.skip() }
        let workout = store.activeWorkout([store.exercise("Curl")], sets: 2)
        session.selectedEntryID = workout.sortedEntries[0].uuid
        timer.start(seconds: 60)

        // Finished on another device: nothing here ran the finish button's code.
        WorkoutBuilder.finish(workout, in: store.context)
        session.workoutEnded()

        #expect(!timer.isRunning)
        #expect(session.selectedEntryID == nil)
    }

    @Test func finishingFromTheLiveActivityEndsTheWorkoutAndKeepsItsSummary() throws {
        let store = try TestStore()
        let (session, timer) = makeSession(store)
        defer { timer.skip() }
        let workout = store.activeWorkout([store.exercise("Curl")], sets: 2)
        workout.allSets.forEach { $0.isDone = true }
        timer.start(seconds: 60)

        session.handle(.finishWorkout)

        #expect(workout.finishedAt != nil)
        #expect(session.finishedWorkout === workout)
        #expect(!timer.isRunning)
    }

    @Test func theLiveActivityDoesNotFinishOverASetStillToDo() throws {
        let store = try TestStore()
        let (session, _) = makeSession(store)
        let workout = store.activeWorkout([store.exercise("Curl")], sets: 2)
        workout.sortedEntries[0].sortedSets[0].isDone = true

        // The button was showing when another device added the second set.
        session.handle(.finishWorkout)

        #expect(workout.finishedAt == nil)
        #expect(workout.allSets.count == 2)
        #expect(session.finishedWorkout == nil)
    }

    @Test func theLiveActivityDoesNotFinishAWorkoutWithNothingLogged() throws {
        let store = try TestStore()
        let (session, _) = makeSession(store)
        let workout = store.activeWorkout([], sets: 0)

        session.handle(.finishWorkout)

        #expect(workout.finishedAt == nil)
    }

    @Test func bisetSwitchesExerciseAndRestsAfterTheRound() throws {
        let store = try TestStore()
        let (session, timer) = makeSession(store)
        defer { timer.skip() }
        let workout = store.activeWorkout([store.exercise("Curl"), store.exercise("Pushdown")], sets: 2)
        let entries = workout.sortedEntries
        SetGroups.pairWithNext(entries[0], in: entries)
        entries[0].restSeconds = 60
        entries[1].restSeconds = 90

        session.log(entries[0].sortedSets[0], weightKg: 15, reps: 12)
        #expect(session.selectedEntryID == entries[1].uuid)
        #expect(!timer.isRunning)

        session.log(entries[1].sortedSets[0], weightKg: 30, reps: 12)
        #expect(session.selectedEntryID == entries[0].uuid)
        #expect(timer.isRunning)
        // The longest rest of the pair applies after the round.
        #expect(timer.total == 90)
    }

    @Test func singleExerciseRestsForItsOwnRestTime() throws {
        let store = try TestStore()
        let (session, timer) = makeSession(store)
        defer { timer.skip() }
        let workout = store.activeWorkout([store.exercise("Bench Press")], sets: 3)
        let entry = workout.sortedEntries[0]
        entry.restSeconds = 150

        session.log(entry.sortedSets[0], weightKg: 80, reps: 8)

        #expect(timer.total == 150)
    }

    @Test func weightChangeCarriesToTheRemainingSets() throws {
        let store = try TestStore()
        let (session, timer) = makeSession(store)
        defer { timer.skip() }
        let workout = store.activeWorkout([store.exercise("Bench Press")], sets: 3, weightKg: 60)
        let sets = workout.sortedEntries[0].sortedSets
        sets[2].weightKg = 55

        session.log(sets[0], weightKg: 62.5, reps: 8)

        #expect(sets[1].weightKg == 62.5)
        // A set that already had its own weight keeps it.
        #expect(sets[2].weightKg == 55)
    }

    @Test func currentSetFollowsTheSelectedExercise() throws {
        let store = try TestStore()
        let (session, _) = makeSession(store)
        let workout = store.activeWorkout([store.exercise("Bench Press"), store.exercise("Fly")], sets: 2)
        let entries = workout.sortedEntries

        #expect(session.currentSet(in: workout) === entries[0].sortedSets[0])
        session.selectedEntryID = entries[1].uuid
        #expect(session.currentSet(in: workout) === entries[1].sortedSets[0])

        entries[1].sortedSets.forEach { $0.isDone = true }
        // Once the selected exercise is done, the next unfinished one comes up.
        #expect(session.currentSet(in: workout) === entries[0].sortedSets[0])
    }
}

@MainActor
struct RestTimerTests {
    @Test func comesBackAfterTheAppIsRelaunched() {
        let defaults = throwawayDefaults()
        let first = RestTimer(defaults: defaults, notifies: false)
        first.start(seconds: 120)

        // A new timer reading the same defaults stands in for the app being launched again.
        let relaunched = RestTimer(defaults: defaults, notifies: false)
        defer { relaunched.skip() }

        #expect(relaunched.isRunning)
        #expect(relaunched.total == 120)
        #expect(relaunched.endDate == first.endDate)
        first.skip()
    }

    @Test func doesNotRestoreARestThatAlreadyEnded() {
        let defaults = throwawayDefaults()
        defaults.set(Date.now.addingTimeInterval(-30), forKey: "restEndDate")
        defaults.set(90.0, forKey: "restTotal")

        let timer = RestTimer(defaults: defaults, notifies: false)

        #expect(!timer.isRunning)
        #expect(defaults.object(forKey: "restEndDate") == nil)
    }

    @Test func skippingForgetsTheSavedRest() {
        let defaults = throwawayDefaults()
        let timer = RestTimer(defaults: defaults, notifies: false)
        timer.start(seconds: 60)
        timer.skip()

        #expect(!RestTimer(defaults: defaults, notifies: false).isRunning)
    }
}
