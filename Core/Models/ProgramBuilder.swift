import Foundation
import SwiftData

@MainActor
enum ProgramBuilder {
    /// Ends the active program and starts the next one. Copying the routines lets the user keep the
    /// structure and swap only the exercises that change.
    @discardableResult
    static func startNextProgram(
        name: String,
        plannedWeeks: Int,
        plan: [(phase: Phase, weeks: Int)],
        copyingRoutines: Bool,
        in context: ModelContext
    ) -> Program {
        let current = Program.active(in: context)
        current?.endedAt = .now

        let program = Program(name: name, plannedWeeks: plannedWeeks)
        context.insert(program)
        program.phaseWeeks = current?.phaseWeeks ?? 4
        if plan.isEmpty {
            program.currentPhase = current?.currentPhase
        } else {
            program.setPlan(plan, in: context)
            program.startStep(at: 0)
        }
        if copyingRoutines, let current {
            for routine in current.sortedRoutines {
                copy(routine, into: program, in: context)
            }
        }
        try? context.save()
        return program
    }

    /// Copies a routine with its exercises, phase overrides and biset links. Groups get new
    /// identifiers so the copy can be regrouped without touching the original.
    @discardableResult
    static func copy(_ routine: Routine, into program: Program?, name: String? = nil, in context: ModelContext) -> Routine {
        let copy = Routine(name: name ?? routine.name)
        context.insert(copy)
        copy.program = program
        copy.order = name == nil ? routine.order : (program?.sortedRoutines.map(\.order).max() ?? -1) + 1

        var groups: [UUID: UUID] = [:]
        for item in routine.sortedItems {
            let newItem = RoutineItem(order: item.order)
            context.insert(newItem)
            newItem.routine = copy
            newItem.exercise = item.exercise
            newItem.restSeconds = item.restSeconds
            for override in item.overrides ?? [] {
                let newOverride = PhaseOverride(sets: override.sets, reps: override.reps)
                context.insert(newOverride)
                newOverride.item = newItem
                newOverride.phase = override.phase
            }
            if let group = item.groupID {
                if groups[group] == nil { groups[group] = UUID() }
                newItem.groupID = groups[group]
            }
        }
        return copy
    }

    static func suggestedName(for date: Date = .now) -> String {
        let month = date.formatted(.dateTime.month(.wide).locale(.app))
        return String(localized: "\(month) program", bundle: .app, locale: .app, comment: "Suggested name of a new program, such as November program")
    }
}
