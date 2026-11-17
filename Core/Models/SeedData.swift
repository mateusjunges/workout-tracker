import Foundation
import SwiftData

enum SeedData {
    static let exercises: [(String, MuscleGroup, Equipment)] = [
        ("Bench Press", .chest, .barbell),
        ("Incline Bench Press", .chest, .barbell),
        ("Dumbbell Bench Press", .chest, .dumbbell),
        ("Incline Dumbbell Press", .chest, .dumbbell),
        ("Machine Chest Press", .chest, .machine),
        ("Cable Fly", .chest, .cable),
        ("Pec Deck", .chest, .machine),
        ("Push-up", .chest, .bodyweight),
        ("Dips", .chest, .bodyweight),

        ("Deadlift", .back, .barbell),
        ("Barbell Row", .back, .barbell),
        ("Dumbbell Row", .back, .dumbbell),
        ("Pull-up", .back, .bodyweight),
        ("Chin-up", .back, .bodyweight),
        ("Lat Pulldown", .back, .cable),
        ("Seated Cable Row", .back, .cable),
        ("T-Bar Row", .back, .machine),
        ("Face Pull", .back, .cable),

        ("Overhead Press", .shoulders, .barbell),
        ("Dumbbell Shoulder Press", .shoulders, .dumbbell),
        ("Machine Shoulder Press", .shoulders, .machine),
        ("Lateral Raise", .shoulders, .dumbbell),
        ("Cable Lateral Raise", .shoulders, .cable),
        ("Rear Delt Fly", .shoulders, .dumbbell),

        ("Squat", .legs, .barbell),
        ("Front Squat", .legs, .barbell),
        ("Romanian Deadlift", .legs, .barbell),
        ("Hip Thrust", .legs, .barbell),
        ("Leg Press", .legs, .machine),
        ("Hack Squat", .legs, .machine),
        ("Leg Extension", .legs, .machine),
        ("Leg Curl", .legs, .machine),
        ("Bulgarian Split Squat", .legs, .dumbbell),
        ("Walking Lunge", .legs, .dumbbell),
        ("Calf Raise", .legs, .machine),

        ("Barbell Curl", .arms, .barbell),
        ("Dumbbell Curl", .arms, .dumbbell),
        ("Hammer Curl", .arms, .dumbbell),
        ("Preacher Curl", .arms, .machine),
        ("Triceps Pushdown", .arms, .cable),
        ("Overhead Triceps Extension", .arms, .cable),
        ("Skull Crusher", .arms, .barbell),

        ("Hanging Leg Raise", .core, .bodyweight),
        ("Cable Crunch", .core, .cable),
        ("Ab Wheel", .core, .bodyweight),
    ]

    static let phases: [(name: String, sets: Int, reps: Int)] = [
        ("Strength", 4, 8),
        ("Hypertrophy", 3, 15),
        ("Endurance", 2, 20),
    ]

    /// A five day split, one muscle group per day.
    static let routines: [(String, [String])] = [
        ("Chest", ["Bench Press", "Incline Dumbbell Press", "Machine Chest Press", "Cable Fly"]),
        ("Back", ["Pull-up", "Barbell Row", "Lat Pulldown", "Seated Cable Row"]),
        ("Legs", ["Squat", "Romanian Deadlift", "Leg Press", "Leg Curl", "Calf Raise"]),
        ("Shoulders", ["Overhead Press", "Lateral Raise", "Rear Delt Fly", "Face Pull"]),
        ("Arms", ["Barbell Curl", "Triceps Pushdown", "Hammer Curl", "Overhead Triceps Extension"]),
    ]

    /// Exercises performed back to back as a biset in the starter routines.
    static let bisets: [String: [String]] = [
        "Shoulders": ["Lateral Raise", "Rear Delt Fly"],
        "Arms": ["Barbell Curl", "Triceps Pushdown"],
    ]

    /// Small isolation work stays in a higher rep range even in the strength phase.
    static let strengthOverrides: [String: (sets: Int, reps: Int)] = [
        "Lateral Raise": (3, 12), "Rear Delt Fly": (3, 12), "Face Pull": (3, 12), "Calf Raise": (4, 10),
    ]

    /// Heavy compound lifts get a longer rest than isolation work.
    static func restSeconds(for exercise: Exercise?) -> Int {
        let compounds: Set<String> = ["Pull-up", "Leg Press", "Hack Squat"]
        guard let exercise else { return 90 }
        return exercise.equipment == .barbell || compounds.contains(exercise.name) ? 150 : 90
    }

    /// Stable key for a built-in record, e.g. "incline-dumbbell-press".
    static func seedKey(for name: String) -> String {
        name.lowercased()
            .replacingOccurrences(of: "-", with: " ")
            .split(separator: " ")
            .joined(separator: "-")
    }

    /// Seed key of the sample program a new install starts with.
    static let starterProgramKey = "starter-program"

    /// Synced through iCloud so a new device does not seed a library that is about to arrive from iCloud.
    private static let seededKey = "didSeedLibrary"

    /// True once any device of this iCloud account has seeded the library. Read before seeding to
    /// tell a returning user on a new device from someone installing for the first time.
    static var librarySeededBefore: Bool {
        NSUbiquitousKeyValueStore.default.bool(forKey: seededKey)
    }

    /// Seeds the built-in library on an empty store. When another device already seeded it and
    /// iCloud is available, waits for it to arrive instead; `ignoringOtherDevices` seeds anyway,
    /// for when an iCloud import finished and the library is still empty.
    static func seedIfNeeded(_ context: ModelContext, ignoringOtherDevices: Bool = false) {
        let cloud = NSUbiquitousKeyValueStore.default
        let count = (try? context.fetchCount(FetchDescriptor<Exercise>())) ?? 0
        guard count == 0 else {
            cloud.set(true, forKey: seededKey)
            return
        }
        let iCloudAvailable = FileManager.default.ubiquityIdentityToken != nil
        if iCloudAvailable && !ignoringOtherDevices && cloud.bool(forKey: seededKey) { return }

        var byName: [String: Exercise] = [:]
        for (name, muscle, equipment) in exercises {
            let exercise = Exercise(name: name, muscle: muscle, equipment: equipment, seedKey: seedKey(for: name))
            context.insert(exercise)
            byName[name] = exercise
        }

        var phasesByName: [String: Phase] = [:]
        for (order, phase) in phases.enumerated() {
            let model = Phase(name: phase.name, sets: phase.sets, reps: phase.reps, order: order, seedKey: seedKey(for: phase.name))
            context.insert(model)
            phasesByName[phase.name] = model
        }

        let program = Program(name: "My program", seedKey: starterProgramKey)
        context.insert(program)
        if let strength = phasesByName["Strength"], let hypertrophy = phasesByName["Hypertrophy"] {
            program.setPlan([(strength, 4), (hypertrophy, 4), (strength, 4)], in: context)
            program.startStep(at: 0)
        }

        for (day, (name, exerciseNames)) in routines.enumerated() {
            let biset = bisets[name] ?? []
            let bisetID = UUID()
            let routine = Routine(name: name, seedKey: seedKey(for: name))
            routine.order = day
            context.insert(routine)
            routine.program = program
            for (order, exerciseName) in exerciseNames.enumerated() {
                let item = RoutineItem(order: order)
                context.insert(item)
                item.routine = routine
                item.exercise = byName[exerciseName]
                item.restSeconds = restSeconds(for: byName[exerciseName])
                if biset.contains(exerciseName) { item.groupID = bisetID }
                if let targets = strengthOverrides[exerciseName] {
                    let override = PhaseOverride(sets: targets.sets, reps: targets.reps)
                    context.insert(override)
                    override.item = item
                    override.phase = phasesByName["Strength"]
                }
            }
        }
        try? context.save()
        cloud.set(true, forKey: seededKey)
    }

    #if DEBUG
    /// Generates two programs of fake history on a Monday to Friday split. The archived program used a
    /// few different exercises; both alternate strength and hypertrophy phases. Only runs with the
    /// `-demo` launch argument.
    @MainActor
    static func seedDemoHistory(_ context: ModelContext) {
        let workouts = (try? context.fetchCount(FetchDescriptor<Workout>())) ?? 0
        guard workouts == 0, let current = Program.active(in: context) else { return }
        let exercisesByName = Dictionary(
            ((try? context.fetch(FetchDescriptor<Exercise>())) ?? []).map { ($0.name, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let phasesByName = Dictionary(
            ((try? context.fetch(FetchDescriptor<Phase>())) ?? []).map { ($0.name, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        guard let strength = phasesByName["Strength"], let hypertrophy = phasesByName["Hypertrophy"] else { return }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func daysAgo(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: today) ?? today }

        let previous = Program(name: "Summer program", startedAt: daysAgo(112), plannedWeeks: 12)
        previous.endedAt = daysAgo(56)
        previous.createdAt = daysAgo(112)
        context.insert(previous)
        previous.setPlan([(strength, 4), (hypertrophy, 4)], in: context)
        previous.currentPhase = hypertrophy
        previous.currentStepIndex = 1
        let swaps = [
            "Bench Press": "Dumbbell Bench Press", "Machine Chest Press": "Dips", "Barbell Row": "T-Bar Row",
            "Squat": "Hack Squat", "Overhead Press": "Dumbbell Shoulder Press", "Barbell Curl": "Dumbbell Curl",
        ]
        for routine in current.sortedRoutines {
            let copy = ProgramBuilder.copy(routine, into: previous, in: context)
            for item in copy.sortedItems {
                if let name = item.exercise?.name, let swap = swaps[name] {
                    item.exercise = exercisesByName[swap]
                }
            }
        }

        current.name = "Autumn program"
        current.startedAt = daysAgo(55)
        current.plannedWeeks = 12
        current.setPlan([(hypertrophy, 6), (strength, 4), (hypertrophy, 4)], in: context)
        current.currentPhase = strength
        current.currentStepIndex = 1
        current.phaseStartedAt = daysAgo(13)

        generateHistory(for: previous, phases: [(strength, 112, 85), (hypertrophy, 84, 57)], in: context)
        generateHistory(for: current, phases: [(hypertrophy, 55, 14), (strength, 13, 1)], in: context)
        try? context.save()
    }

    /// One workout per weekday, rotating through the program's days; Wednesday is skipped every other week.
    @MainActor
    private static func generateHistory(for program: Program, phases: [(Phase, Int, Int)], in context: ModelContext) {
        let routines = program.sortedRoutines
        guard !routines.isEmpty else { return }
        let baseOneRepMax: [String: Double] = [
            "Bench Press": 95, "Incline Dumbbell Press": 32, "Machine Chest Press": 90, "Cable Fly": 22,
            "Pull-up": 0, "Barbell Row": 85, "Lat Pulldown": 75, "Seated Cable Row": 75, "Squat": 120,
            "Romanian Deadlift": 110, "Leg Press": 220, "Leg Curl": 55, "Calf Raise": 90, "Overhead Press": 60,
            "Lateral Raise": 14, "Rear Delt Fly": 12, "Face Pull": 30, "Barbell Curl": 45, "Triceps Pushdown": 40,
            "Hammer Curl": 18, "Overhead Triceps Extension": 30, "Dumbbell Bench Press": 34, "Dips": 0,
            "T-Bar Row": 80, "Hack Squat": 140, "Dumbbell Shoulder Press": 26, "Dumbbell Curl": 18,
        ]
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let settings = AppServices.settings
        var dayIndex = 0

        for (phase, firstDay, lastDay) in phases {
            for daysAgo in stride(from: firstDay, through: lastDay, by: -1) {
                guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: today),
                      let start = calendar.date(byAdding: .hour, value: 18, to: day) else { continue }
                let weekday = calendar.component(.weekday, from: day)
                guard (2...6).contains(weekday) else { continue }
                let week = calendar.component(.weekOfYear, from: day)
                if weekday == 4 && week % 2 == 0 { continue }

                let routine = routines[dayIndex % routines.count]
                dayIndex += 1
                // Strength improves about 1.2% per week across the whole history.
                let progress = 1 + Double(130 - daysAgo) / 7 * 0.012

                let workout = Workout(name: routine.name, startedAt: start)
                context.insert(workout)
                workout.program = program
                workout.routine = routine
                workout.phase = phase
                workout.phaseName = phase.name
                for (order, item) in routine.sortedItems.enumerated() {
                    guard let exercise = item.exercise else { continue }
                    let entry = WorkoutEntry(order: order)
                    context.insert(entry)
                    entry.workout = workout
                    entry.exercise = exercise
                    entry.groupID = item.groupID
                    let targets = item.targets(for: phase)
                    let oneRepMax = (baseOneRepMax[exercise.name] ?? 30) * progress
                    let weight = exercise.isWeighted
                        ? LoadEstimator.weight(forReps: targets.reps, e1RM: oneRepMax, equipment: exercise.equipment, settings: settings)
                        : 0
                    for index in 0..<targets.sets {
                        let reps = max(targets.reps - (index == targets.sets - 1 ? dayIndex % 2 : 0), 1)
                        let set = WorkoutSet(order: index, weightKg: weight, reps: reps, isDone: true)
                        set.completedAt = start.addingTimeInterval(Double(order * 600 + index * 150))
                        context.insert(set)
                        set.entry = entry
                    }
                }
                let finishedAt = start.addingTimeInterval(Double(50 + dayIndex % 20) * 60)
                workout.finishedAt = finishedAt
                // Most sessions rated, heavier phases feeling harder, and a few left without a rating.
                if dayIndex % 7 != 3 {
                    let base = phase.reps <= 8 ? 7 : 6
                    workout.effort = base + [0, 1, 0, 2, -1][dayIndex % 5]
                    workout.effortRatedAt = finishedAt.addingTimeInterval(15 * 60)
                    let feelings: [[SessionFeeling]] = [[.strong], [], [.pump], [.lowEnergy, .poorSleep], [], [.sore]]
                    workout.feelings = feelings[dayIndex % feelings.count]
                }
            }
        }
    }
    #endif
}
