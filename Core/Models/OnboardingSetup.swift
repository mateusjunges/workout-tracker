import Foundation
import SwiftData

/// The phase picked during setup: one in the library, or a new one with its own sets and reps.
enum PhaseChoice: Hashable {
    case existing(Phase)
    case custom(name: String, sets: Int, reps: Int)
}

/// The program picked during setup.
enum ProgramChoice: Hashable {
    case template(ProgramTemplate)
    case scratch
    /// Only offered when replaying setup with a program already running.
    case keepCurrent
}

/// What one run of `OnboardingSetup.apply` changed, so choosing again replaces it cleanly.
struct AppliedSetup {
    /// The program now being followed: a new one, or the kept current one.
    var program: Program?
    var createdProgram = false
    /// The program that was active before, ended to make room for the new one.
    var archived: Program?
    /// A phase created for a custom choice.
    var createdPhase: Phase?
    /// Where a kept program's phase stood before the setup switched it.
    var previousPhase: (phase: Phase?, stepIndex: Int?, startedAt: Date)?
}

/// Turns the answers of the first-run setup into a program the user can train with.
@MainActor
enum OnboardingSetup {
    /// Creates or keeps the program for the choices and starts its phase plan. `replacingStarter`
    /// deletes the untouched sample program a new install seeds, rather than keeping it as a past
    /// program. `previous` is undone first, for when the user goes back and picks again.
    @discardableResult
    static func apply(
        program choice: ProgramChoice,
        daysPerWeek: Int,
        phase phaseChoice: PhaseChoice,
        replacingStarter: Bool,
        undoing previous: AppliedSetup? = nil,
        in context: ModelContext
    ) -> AppliedSetup {
        if let previous { undo(previous, in: context) }

        var applied = AppliedSetup()
        let phase = resolve(phaseChoice, in: context, applied: &applied)
        let current = Program.active(in: context)

        if choice == .keepCurrent, let current {
            applied.program = current
            applied.previousPhase = (current.currentPhase, current.currentStepIndex, current.phaseStartedAt)
            current.switchPhase(to: phase)
            try? context.save()
            return applied
        }

        if let current {
            if replacingStarter && isUntouchedStarter(current) {
                context.delete(current)
            } else {
                current.endedAt = .now
                applied.archived = current
            }
        }

        let name: String
        if case .template(let template) = choice {
            name = template.title
        } else {
            name = ProgramBuilder.suggestedName()
        }
        let program = Program(name: name, plannedWeeks: 12)
        context.insert(program)
        program.phaseWeeks = 4
        let plan = plan(startingWith: phase, in: context)
        program.setPlan(plan, in: context)
        program.startStep(at: 0)
        if case .template(let template) = choice {
            addDays(template.days(forDaysPerWeek: daysPerWeek), to: program, strength: plan.map(\.phase).first { $0.seedKey == "strength" }, in: context)
        }
        applied.program = program
        applied.createdProgram = true
        try? context.save()
        return applied
    }

    /// An empty first day for a program started from scratch, for the day editor to fill in. The
    /// editor removes it again if it is left without a name or exercises.
    @discardableResult
    static func addFirstDay(to program: Program, in context: ModelContext) -> Routine {
        let routine = Routine(name: "")
        routine.order = (program.sortedRoutines.map(\.order).max() ?? -1) + 1
        context.insert(routine)
        routine.program = program
        try? context.save()
        return routine
    }

    /// The sample program seeded on a new install that has never been trained or edited into history.
    static func isUntouchedStarter(_ program: Program) -> Bool {
        program.seedKey == SeedData.starterProgramKey && (program.workouts ?? []).isEmpty
    }

    /// Twelve weeks alternating the starting phase with a partner phase, like the seeded program:
    /// four weeks of the start, four of the partner, then four of the start again. Hypertrophy pairs
    /// with Strength and every other phase with Hypertrophy. Without a partner in the library the
    /// plan is the starting phase alone.
    static func plan(startingWith phase: Phase, in context: ModelContext) -> [(phase: Phase, weeks: Int)] {
        let phases = (try? context.fetch(FetchDescriptor<Phase>(sortBy: [SortDescriptor(\.order)]))) ?? []
        let partnerKey = phase.seedKey == "hypertrophy" ? "strength" : "hypertrophy"
        guard let partner = phases.first(where: { $0.seedKey == partnerKey }), partner !== phase else {
            return [(phase, 4)]
        }
        return [(phase, 4), (partner, 4), (phase, 4)]
    }

    private static func resolve(_ choice: PhaseChoice, in context: ModelContext, applied: inout AppliedSetup) -> Phase {
        switch choice {
        case .existing(let phase):
            return phase
        case .custom(let name, let sets, let reps):
            let order = ((try? context.fetch(FetchDescriptor<Phase>()))?.map(\.order).max() ?? -1) + 1
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let phase = Phase(name: trimmed.isEmpty ? String(localized: "Custom", bundle: .app, locale: .app, comment: "Name of a phase the user made up") : trimmed, sets: sets, reps: reps, order: order)
            context.insert(phase)
            applied.createdPhase = phase
            return phase
        }
    }

    /// Adds the template's days with rest times, bisets and the strength phase overrides the
    /// seeded program uses for small isolation lifts.
    private static func addDays(_ days: [ProgramTemplate.Day], to program: Program, strength: Phase?, in context: ModelContext) {
        let library = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        var bySeedKey: [String: Exercise] = [:]
        var byName: [String: Exercise] = [:]
        for exercise in library.sorted(by: { $0.createdAt < $1.createdAt }) {
            if let key = exercise.seedKey, bySeedKey[key] == nil { bySeedKey[key] = exercise }
            if byName[exercise.name] == nil { byName[exercise.name] = exercise }
        }

        for (index, day) in days.enumerated() {
            let routine = Routine(name: day.name)
            routine.order = index
            context.insert(routine)
            routine.program = program
            let bisetID = UUID()
            var order = 0
            for name in day.exercises {
                guard let exercise = bySeedKey[SeedData.seedKey(for: name)] ?? byName[name] else { continue }
                let item = RoutineItem(order: order)
                order += 1
                context.insert(item)
                item.routine = routine
                item.exercise = exercise
                item.restSeconds = SeedData.restSeconds(for: exercise)
                if day.biset.contains(name) { item.groupID = bisetID }
                if let strength, let targets = SeedData.strengthOverrides[name] {
                    let override = PhaseOverride(sets: targets.sets, reps: targets.reps)
                    context.insert(override)
                    override.item = item
                    override.phase = strength
                }
            }
        }
    }

    private static func undo(_ applied: AppliedSetup, in context: ModelContext) {
        if applied.createdProgram, let program = applied.program, (program.workouts ?? []).isEmpty {
            context.delete(program)
        }
        if let archived = applied.archived {
            archived.endedAt = nil
        }
        if let program = applied.program, let previous = applied.previousPhase {
            program.currentPhase = previous.phase
            program.currentStepIndex = previous.stepIndex
            program.phaseStartedAt = previous.startedAt
        }
        if let phase = applied.createdPhase, (phase.workouts ?? []).isEmpty {
            context.delete(phase)
        }
        try? context.save()
    }
}
