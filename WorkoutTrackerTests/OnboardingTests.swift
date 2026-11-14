import Foundation
import SwiftData
import Testing
@testable import WorkoutTracker

struct OnboardingStoreTests {
    private func makeStore(_ defaults: UserDefaults = throwawayDefaults()) -> OnboardingStore {
        OnboardingStore(defaults: defaults, cloud: nil)
    }

    @Test func showsOnAFreshInstall() {
        let store = makeStore()
        #expect(store.resolve(.init()))
        #expect(store.status == .pending)
    }

    @Test func neverShowsToSomeoneWhoHadDataBeforeUpdating() {
        let store = makeStore()
        #expect(!store.resolve(.init(storeHadData: true)))
        #expect(store.status == .completed)
        // Deleting everything later does not bring it back.
        #expect(!store.resolve(.init()))
    }

    @Test func neverShowsToAReturningUserOnANewDevice() {
        let store = makeStore()
        #expect(!store.resolve(.init(librarySeededOnAnotherDevice: true)))
        #expect(store.status == .completed)
    }

    @Test func neverShowsOnceWorkoutsExist() {
        let store = makeStore()
        #expect(store.resolve(.init()))
        #expect(!store.resolve(.init(storeHadData: true, hasWorkouts: true)))
        #expect(store.status == .completed)
    }

    /// The first launch seeds the library, so the second launch finds data. A new user who closed
    /// the app halfway through must still see setup.
    @Test func keepsShowingUntilFinishedOrSkipped() {
        let defaults = throwawayDefaults()
        #expect(makeStore(defaults).resolve(.init()))
        #expect(makeStore(defaults).resolve(.init(storeHadData: true, librarySeededOnAnotherDevice: true)))

        makeStore(defaults).markCompleted()
        #expect(!makeStore(defaults).resolve(.init(storeHadData: true)))
    }

    @Test func resetShowsItAgain() {
        let store = makeStore()
        store.markCompleted()
        store.reset()
        #expect(store.resolve(.init(storeHadData: true)))
    }

    @Test(arguments: [
        (OnboardingStatus?.none, false, OnboardingStore.LaunchFacts(), OnboardingStatus.pending),
        (nil, true, .init(), .completed),
        (.pending, false, .init(storeHadData: true), .pending),
        (.pending, true, .init(), .completed),
        (.completed, false, .init(), .completed),
        (nil, false, .init(storeHadData: true), .completed),
        (nil, false, .init(hasWorkouts: true), .completed),
    ])
    func decisionTable(stored: OnboardingStatus?, completedElsewhere: Bool, facts: OnboardingStore.LaunchFacts, expected: OnboardingStatus) {
        #expect(OnboardingStore.status(stored: stored, completedOnAnotherDevice: completedElsewhere, facts: facts) == expected)
    }
}

struct ProgramTemplateTests {
    private static let library = Set(SeedData.exercises.map(\.0))

    @Test(arguments: ProgramTemplate.dayCounts)
    func offersTwoOrThreeTemplatesThatFillTheWeek(days: Int) {
        let options = ProgramTemplate.options(forDaysPerWeek: days)
        #expect((2...3).contains(options.count))
        #expect(Set(options).count == options.count)
        for template in options {
            #expect(template.days(forDaysPerWeek: days).count == days, "\(template) for \(days) days")
        }
    }

    @Test(arguments: ProgramTemplate.allCases)
    func usesOnlyExercisesFromTheLibrary(template: ProgramTemplate) {
        for count in ProgramTemplate.dayCounts {
            let days = template.days(forDaysPerWeek: count)
            #expect(Set(days.map(\.name)).count == days.count, "day names repeat in \(template)")
            for day in days {
                #expect(!day.exercises.isEmpty)
                #expect(Set(day.exercises).count == day.exercises.count, "\(day.name) repeats an exercise")
                for name in day.exercises {
                    #expect(Self.library.contains(name), "\(name) is not in the library")
                }
                #expect(day.biset.allSatisfy(day.exercises.contains), "\(day.name) bisets an exercise it lacks")
            }
        }
    }
}

@MainActor
struct OnboardingSetupTests {
    /// The library and starter program a new install seeds, without touching iCloud key-value storage.
    private func seededStore() throws -> (TestStore, phases: [String: Phase]) {
        let store = try TestStore()
        for (name, muscle, equipment) in SeedData.exercises {
            store.exercise(name, muscle, equipment, seedKey: SeedData.seedKey(for: name))
        }
        var phases: [String: Phase] = [:]
        for (order, phase) in SeedData.phases.enumerated() {
            let model = store.phase(phase.name, sets: phase.sets, reps: phase.reps, seedKey: SeedData.seedKey(for: phase.name))
            model.order = order
            phases[phase.name] = model
        }
        let starter = store.program("My program", plan: [(phases["Strength"]!, 4)], seedKey: SeedData.starterProgramKey)
        store.routine("Chest", in: starter, exercises: [])
        return (store, phases)
    }

    /// Sets and reps of an item in a phase, as an array so expectations can compare it.
    private func scheme(_ item: RoutineItem, _ phase: Phase?) -> [Int] {
        let targets = item.targets(for: phase)
        return [targets.sets, targets.reps]
    }

    private func programs(_ store: TestStore) throws -> [Program] {
        try store.context.fetch(FetchDescriptor<Program>())
    }

    @Test func templateReplacesTheUntouchedStarter() throws {
        let (store, phases) = try seededStore()

        let applied = OnboardingSetup.apply(
            program: .template(.upperLower), daysPerWeek: 4, phase: .existing(phases["Hypertrophy"]!),
            replacingStarter: true, in: store.context
        )

        let all = try programs(store)
        #expect(all.count == 1)
        let program = try #require(applied.program)
        #expect(all.first === program)
        #expect(program.isActive)
        #expect(program.name == ProgramTemplate.upperLower.title)
        #expect(program.sortedRoutines.map(\.name) == ["Upper A", "Lower A", "Upper B", "Lower B"])
        #expect(program.currentPhase === phases["Hypertrophy"])
        #expect(program.sortedSteps.compactMap(\.phase?.name) == ["Hypertrophy", "Strength", "Hypertrophy"])
        #expect(program.currentStepIndex == 0)
        #expect(Program.active(in: store.context) === program)
    }

    @Test func templateDaysCarryRestBisetsAndStrengthOverrides() throws {
        let (store, phases) = try seededStore()
        let strength = phases["Strength"]!

        let program = try #require(OnboardingSetup.apply(
            program: .template(.upperLower), daysPerWeek: 4, phase: .existing(strength),
            replacingStarter: true, in: store.context
        ).program)

        let upper = program.sortedRoutines[0]
        let items = upper.sortedItems
        #expect(items.map { $0.exercise?.name } == ["Bench Press", "Barbell Row", "Overhead Press", "Lat Pulldown", "Barbell Curl", "Triceps Pushdown"])
        #expect(items.allSatisfy { $0.exercise?.seedKey != nil })
        #expect(items[0].restSeconds == 150)
        #expect(items[3].restSeconds == 90)
        #expect(items[4].groupID != nil)
        #expect(items[4].groupID == items[5].groupID)
        #expect(items[0].groupID == nil)
        #expect(scheme(items[0], strength) == [4, 8])

        let calves = try #require(program.sortedRoutines[1].sortedItems.first { $0.exercise?.name == "Calf Raise" })
        #expect(scheme(calves, strength) == [4, 10])
        #expect(scheme(calves, phases["Hypertrophy"]) == [3, 15])
    }

    @Test func scratchCreatesAnEmptyProgram() throws {
        let (store, phases) = try seededStore()

        let program = try #require(OnboardingSetup.apply(
            program: .scratch, daysPerWeek: 3, phase: .existing(phases["Strength"]!),
            replacingStarter: true, in: store.context
        ).program)

        #expect(try programs(store).count == 1)
        #expect(program.sortedRoutines.isEmpty)
        #expect(program.currentPhase === phases["Strength"])
    }

    @Test func scratchProgramGetsAnEmptyFirstDayToEdit() throws {
        let (store, phases) = try seededStore()
        let program = try #require(OnboardingSetup.apply(
            program: .scratch, daysPerWeek: 3, phase: .existing(phases["Strength"]!),
            replacingStarter: true, in: store.context
        ).program)

        let day = OnboardingSetup.addFirstDay(to: program, in: store.context)

        #expect(program.sortedRoutines.map(\.uuid) == [day.uuid])
        #expect(day.order == 0)
        #expect(day.name.isEmpty)
        #expect(day.sortedItems.isEmpty)
    }

    @Test func customPhaseIsCreatedAndStartsThePlan() throws {
        let (store, _) = try seededStore()

        let applied = OnboardingSetup.apply(
            program: .template(.fullBody), daysPerWeek: 3, phase: .custom(name: "  Power  ", sets: 5, reps: 5),
            replacingStarter: true, in: store.context
        )

        let phase = try #require(applied.createdPhase)
        #expect(phase.name == "Power")
        #expect(phase.sets == 5 && phase.reps == 5)
        #expect(phase.order == SeedData.phases.count)
        #expect(applied.program?.currentPhase === phase)
        #expect(applied.program?.sortedSteps.compactMap(\.phase?.name) == ["Power", "Hypertrophy", "Power"])
        let firstItem = try #require(applied.program?.sortedRoutines.first?.sortedItems.first)
        #expect(scheme(firstItem, phase) == [5, 5])
    }

    @Test func choosingAgainReplacesTheFirstChoice() throws {
        let (store, phases) = try seededStore()
        let first = OnboardingSetup.apply(
            program: .template(.pushPullLegs), daysPerWeek: 6, phase: .custom(name: "Power", sets: 5, reps: 5),
            replacingStarter: true, in: store.context
        )

        let second = OnboardingSetup.apply(
            program: .template(.fullBody), daysPerWeek: 2, phase: .existing(phases["Endurance"]!),
            replacingStarter: true, undoing: first, in: store.context
        )

        let all = try programs(store)
        #expect(all.count == 1)
        #expect(all.first === second.program)
        #expect(second.program?.sortedRoutines.count == 2)
        #expect(try store.count(Routine.self) == 2)
        #expect(try store.count(Phase.self) == SeedData.phases.count)
    }

    /// Replaying setup with history never deletes it: the old program becomes a past program.
    @Test func replayArchivesAProgramWithHistory() throws {
        let (store, phases) = try seededStore()
        let current = try #require(Program.active(in: store.context))
        store.finishedWorkout(daysAgo: 3, program: current, [])

        let applied = OnboardingSetup.apply(
            program: .template(.oneMusclePerDay), daysPerWeek: 5, phase: .existing(phases["Strength"]!),
            replacingStarter: true, in: store.context
        )

        #expect(try programs(store).count == 2)
        #expect(applied.archived === current)
        #expect(current.endedAt != nil)
        #expect(Program.active(in: store.context) === applied.program)
        #expect(applied.program?.sortedRoutines.map(\.name) == SeedData.routines.map(\.0))
    }

    @Test func replayDoesNotDeleteTheStarter() throws {
        let (store, phases) = try seededStore()
        let starter = try #require(Program.active(in: store.context))

        let applied = OnboardingSetup.apply(
            program: .scratch, daysPerWeek: 3, phase: .existing(phases["Strength"]!),
            replacingStarter: false, in: store.context
        )

        #expect(applied.archived === starter)
        #expect(try programs(store).count == 2)
    }

    @Test func keepingTheProgramSwitchesPhaseAndCanBeUndone() throws {
        let (store, phases) = try seededStore()
        let current = try #require(Program.active(in: store.context))
        let startedAt = current.phaseStartedAt

        let kept = OnboardingSetup.apply(
            program: .keepCurrent, daysPerWeek: 3, phase: .existing(phases["Endurance"]!),
            replacingStarter: false, in: store.context
        )
        #expect(kept.program === current)
        #expect(!kept.createdProgram)
        #expect(current.currentPhase === phases["Endurance"])
        #expect(try programs(store).count == 1)

        // Going back and picking a template instead restores the phase before archiving.
        let replaced = OnboardingSetup.apply(
            program: .template(.fullBody), daysPerWeek: 3, phase: .existing(phases["Strength"]!),
            replacingStarter: false, undoing: kept, in: store.context
        )
        #expect(current.currentPhase === phases["Strength"])
        #expect(current.phaseStartedAt == startedAt)
        #expect(replaced.archived === current)

        // And back to keeping it: the archived program is active again and the new one is gone.
        let keptAgain = OnboardingSetup.apply(
            program: .keepCurrent, daysPerWeek: 3, phase: .existing(phases["Strength"]!),
            replacingStarter: false, undoing: replaced, in: store.context
        )
        #expect(keptAgain.program === current)
        #expect(current.isActive)
        #expect(try programs(store).count == 1)
    }
}

@MainActor
struct PhaseReminderTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Lisbon")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour))!
    }

    @Test func firesTheMorningThePhaseRunsOut() throws {
        let store = try TestStore()
        let strength = store.phase("Strength", sets: 4, reps: 8)
        let hypertrophy = store.phase("Hypertrophy", sets: 3, reps: 15)
        let program = store.program(plan: [(strength, 4), (hypertrophy, 4)])
        program.phaseStartedAt = date(2, 7)

        // Four weeks after March 2, across the change to summer time on March 29.
        #expect(PhaseReminder.fireDate(for: program, calendar: calendar) == date(30, 9))

        let message = PhaseReminder.message(for: program)
        #expect(message.body.contains("Strength"))
        #expect(message.body.contains("Hypertrophy"))
    }

    @Test func waitsForTheNextMorningWhenThePhaseStartedLater() throws {
        let store = try TestStore()
        let strength = store.phase("Strength", sets: 4, reps: 8)
        let program = store.program(plan: [(strength, 2)])
        program.phaseStartedAt = date(2, 18)

        #expect(PhaseReminder.fireDate(for: program, calendar: calendar) == date(17, 9))
    }

    @Test func noReminderWithoutAPhaseOrForAPastProgram() throws {
        let store = try TestStore()
        let program = store.program()
        #expect(PhaseReminder.fireDate(for: program) == nil)

        program.currentPhase = store.phase("Strength", sets: 4, reps: 8)
        program.endedAt = .now
        #expect(PhaseReminder.fireDate(for: program) == nil)
    }
}
