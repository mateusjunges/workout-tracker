import Foundation
import Testing
@testable import WorkoutTracker

@MainActor
struct SetGroupsTests {
    private func items(_ count: Int) -> [RoutineItem] {
        (0..<count).map { RoutineItem(order: $0) }
    }

    @Test func pairingTwoExercisesMakesABiset() {
        let items = items(3)
        SetGroups.pairWithNext(items[0], in: items)

        #expect(SetGroups.runs(items).map(\.count) == [2, 1])
        #expect(items[0].groupID == items[1].groupID)
        #expect(items[2].groupID == nil)
        #expect(SetGroups.name(forCount: 2) == "Biset")
    }

    @Test func pairingOnwardsMakesATriset() {
        let items = items(3)
        SetGroups.pairWithNext(items[0], in: items)
        SetGroups.pairWithNext(items[1], in: items)

        #expect(SetGroups.runs(items).map(\.count) == [3])
        #expect(SetGroups.name(forCount: 3) == "Triset")
    }

    @Test func splittingKeepsTheRemainingExercisesGrouped() {
        let items = items(3)
        SetGroups.pairWithNext(items[0], in: items)
        SetGroups.pairWithNext(items[1], in: items)
        SetGroups.splitFromNext(items[0], in: items)

        #expect(items[0].groupID == nil)
        #expect(items[1].groupID != nil)
        #expect(items[1].groupID == items[2].groupID)
    }

    @Test func removingTheMiddleExerciseDissolvesTheGroup() {
        let items = items(3)
        SetGroups.pairWithNext(items[0], in: items)
        SetGroups.pairWithNext(items[1], in: items)
        SetGroups.removeFromGroup(items[1], in: items)

        // The first and last exercise are no longer next to each other, so neither stays grouped.
        #expect(items.allSatisfy { $0.groupID == nil })
    }

    @Test func separatedRunsGetTheirOwnIdentifier() {
        let items = items(5)
        let shared = UUID()
        for index in [0, 1, 3, 4] { items[index].groupID = shared }
        SetGroups.normalize(items)

        #expect(items[0].groupID == items[1].groupID)
        #expect(items[3].groupID == items[4].groupID)
        #expect(items[0].groupID != items[3].groupID)
    }

    @Test func alternatesBetweenTheExercisesOfAGroup() throws {
        let store = try TestStore()
        let workout = store.activeWorkout([store.exercise("Curl"), store.exercise("Pushdown")], sets: 3)
        let group = workout.sortedEntries
        let curl = group[0].sortedSets
        let pushdown = group[1].sortedSets

        #expect(SetGroups.nextSet(in: group) === curl[0])
        curl[0].isDone = true
        #expect(SetGroups.nextSet(in: group) === pushdown[0])
        #expect(!SetGroups.isRoundComplete(0, in: group))
        pushdown[0].isDone = true
        #expect(SetGroups.isRoundComplete(0, in: group))
        #expect(SetGroups.nextSet(in: group) === curl[1])
    }
}

@MainActor
struct ProgramPlanTests {
    @Test func startsAtTheFirstStep() throws {
        let store = try TestStore()
        let strength = store.phase("Strength", sets: 4, reps: 8)
        let hypertrophy = store.phase("Hypertrophy", sets: 3, reps: 15)
        let program = store.program(plan: [(strength, 4), (hypertrophy, 6), (strength, 4)])

        #expect(program.currentPhase === strength)
        #expect(program.currentStepIndex == 0)
        #expect(program.nextStep?.phase === hypertrophy)
        #expect(program.currentPhaseLength == 4)
    }

    @Test func choosingTheNextPhaseAdvancesThePlan() throws {
        let store = try TestStore()
        let strength = store.phase("Strength", sets: 4, reps: 8)
        let hypertrophy = store.phase("Hypertrophy", sets: 3, reps: 15)
        let program = store.program(plan: [(strength, 4), (hypertrophy, 6), (strength, 4)])

        program.switchPhase(to: hypertrophy)

        #expect(program.currentStepIndex == 1)
        #expect(program.currentPhaseLength == 6)
        #expect(program.nextStep?.phase === strength)
    }

    @Test func choosingAPhaseOutsideThePlanLeavesIt() throws {
        let store = try TestStore()
        let strength = store.phase("Strength", sets: 4, reps: 8)
        let endurance = store.phase("Endurance", sets: 2, reps: 20)
        let program = store.program(plan: [(strength, 4)])

        program.switchPhase(to: endurance)

        #expect(program.currentPhase === endurance)
        #expect(program.currentStepIndex == nil)
        #expect(program.currentPhaseLength == program.phaseWeeks)
    }

    @Test func offersOnlyThePlannedPhases() throws {
        let store = try TestStore()
        let strength = store.phase("Strength", sets: 4, reps: 8)
        let hypertrophy = store.phase("Hypertrophy", sets: 3, reps: 15)
        let endurance = store.phase("Endurance", sets: 2, reps: 20)
        let all = [strength, hypertrophy, endurance]

        let planned = store.program(plan: [(strength, 4), (hypertrophy, 4), (strength, 4)])
        #expect(planned.phasesInUse(from: all).map(\.name) == ["Strength", "Hypertrophy"])

        let unplanned = store.program()
        #expect(unplanned.phasesInUse(from: all).count == 3)
    }

    @Test func replacingThePlanKeepsTheCurrentStep() throws {
        let store = try TestStore()
        let strength = store.phase("Strength", sets: 4, reps: 8)
        let hypertrophy = store.phase("Hypertrophy", sets: 3, reps: 15)
        let program = store.program(plan: [(strength, 4), (hypertrophy, 4)])
        program.startStep(at: 1)

        program.setPlan([(strength, 4), (hypertrophy, 6), (strength, 4)], in: store.context)

        #expect(program.currentStepIndex == 1)
        #expect(program.currentPhaseLength == 6)
        #expect(program.sortedSteps.count == 3)
    }

    @Test func savingAnUnchangedPlanKeepsItsSteps() throws {
        let store = try TestStore()
        let strength = store.phase("Strength", sets: 4, reps: 8)
        let hypertrophy = store.phase("Hypertrophy", sets: 3, reps: 15)
        let program = store.program(plan: [(strength, 4), (hypertrophy, 4)])
        let steps = program.sortedSteps

        program.setPlan([(strength, 4), (hypertrophy, 4)], in: store.context)

        #expect(program.sortedSteps.elementsEqual(steps) { $0 === $1 })
    }

    @Test func changingAPlanReplacesItsSteps() throws {
        let store = try TestStore()
        let strength = store.phase("Strength", sets: 4, reps: 8)
        let hypertrophy = store.phase("Hypertrophy", sets: 3, reps: 15)
        let program = store.program(plan: [(strength, 4), (hypertrophy, 4)])

        program.setPlan([(hypertrophy, 6), (strength, 4)], in: store.context)

        #expect(program.sortedSteps.map(\.weeks) == [6, 4])
        #expect(program.sortedSteps.first?.phase === hypertrophy)
    }

    @Test func suggestsTheDayAfterTheLastOneTrained() throws {
        let store = try TestStore()
        let squat = store.exercise("Squat", .legs)
        let program = store.program()
        let legs = store.routine("Legs", in: program, order: 0, exercises: [squat])
        _ = store.routine("Back", in: program, order: 1, exercises: [])
        let chest = store.routine("Chest", in: program, order: 2, exercises: [store.exercise("Bench Press")])

        #expect(program.nextRoutine === legs)

        store.finishedWorkout(daysAgo: 2, program: program, routine: legs, [(squat, [(100, 5)])])
        // Back has no exercises yet, so it is skipped.
        #expect(program.nextRoutine === chest)

        store.finishedWorkout(daysAgo: 1, program: program, routine: chest, [])
        #expect(program.nextRoutine === legs)
    }
}
