import Foundation
import SwiftData

// Models sync through CloudKit, which requires every attribute to have a default value
// and every relationship to be optional. `uuid` is the stable identity of a record across
// devices, backups and any future API; SwiftData's own identifiers are local to one store.

enum MuscleGroup: String, CaseIterable, Identifiable, Codable {
    case chest, back, shoulders, legs, arms, core, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chest: String(localized: "Chest", bundle: .app, locale: .app, comment: "Muscle group")
        case .back: String(localized: "Back (muscle group)", defaultValue: "Back", bundle: .app, locale: .app, comment: "Muscle group")
        case .shoulders: String(localized: "Shoulders", bundle: .app, locale: .app, comment: "Muscle group")
        case .legs: String(localized: "Legs", bundle: .app, locale: .app, comment: "Muscle group")
        case .arms: String(localized: "Arms", bundle: .app, locale: .app, comment: "Muscle group")
        case .core: String(localized: "Core", bundle: .app, locale: .app, comment: "Muscle group: abs and trunk")
        case .other: String(localized: "Other", bundle: .app, locale: .app)
        }
    }
}

enum Equipment: String, CaseIterable, Identifiable, Codable {
    case barbell, dumbbell, machine, cable, bodyweight, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .barbell: String(localized: "Barbell", bundle: .app, locale: .app, comment: "Equipment")
        case .dumbbell: String(localized: "Dumbbell", bundle: .app, locale: .app, comment: "Equipment")
        case .machine: String(localized: "Machine", bundle: .app, locale: .app, comment: "Equipment")
        case .cable: String(localized: "Cable", bundle: .app, locale: .app, comment: "Equipment")
        case .bodyweight: String(localized: "Bodyweight", bundle: .app, locale: .app, comment: "Equipment")
        case .other: String(localized: "Other", bundle: .app, locale: .app)
        }
    }
}

/// Built-in exercises, phases, days and the starter program are stored with their English names,
/// as they were seeded, so they read the same on every device, in iCloud and in backups. They are
/// translated when shown. A name the user typed is not in the table and is shown as typed.
enum BuiltInName {
    static let table = "BuiltInNames"

    static func localized(_ name: String, bundle: Bundle = .app) -> String {
        bundle.localizedString(forKey: name, value: name, table: table)
    }

    /// The name to store after editing a field that showed `displayName` for `stored`: the stored
    /// name when the field was left as it was, so a built-in name stays translatable.
    static func edited(_ text: String, stored: String, bundle: Bundle = .app) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed == localized(stored, bundle: bundle) ? stored : trimmed
    }
}

/// Fields every synced record carries.
protocol SyncedRecord: AnyObject {
    var uuid: UUID { get set }
    var createdAt: Date { get set }
    var updatedAt: Date { get set }
}

@Model
final class Exercise: SyncedRecord {
    var uuid: UUID = UUID()
    var name: String = ""
    var muscleRaw: String = MuscleGroup.other.rawValue
    var equipmentRaw: String = Equipment.other.rawValue
    /// Set on built-in exercises so copies seeded on different devices can be merged.
    var seedKey: String?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    @Relationship(deleteRule: .cascade, inverse: \WorkoutEntry.exercise)
    var entries: [WorkoutEntry]? = []

    @Relationship(deleteRule: .cascade, inverse: \RoutineItem.exercise)
    var routineItems: [RoutineItem]? = []

    init(name: String, muscle: MuscleGroup, equipment: Equipment, seedKey: String? = nil) {
        self.name = name
        self.muscleRaw = muscle.rawValue
        self.equipmentRaw = equipment.rawValue
        self.seedKey = seedKey
    }

    var muscle: MuscleGroup {
        get { MuscleGroup(rawValue: muscleRaw) ?? .other }
        set { muscleRaw = newValue.rawValue }
    }

    var equipment: Equipment {
        get { Equipment(rawValue: equipmentRaw) ?? .other }
        set { equipmentRaw = newValue.rawValue }
    }

    /// The name in the app's language for a built-in exercise, otherwise as typed.
    var displayName: String { BuiltInName.localized(name) }
}

/// A rep scheme followed for a few weeks, such as Strength 4 x 5 or Hypertrophy 3 x 10.
/// Every exercise uses the phase's sets and reps unless a routine overrides them.
@Model
final class Phase: SyncedRecord {
    var uuid: UUID = UUID()
    var name: String = ""
    var sets: Int = 3
    var reps: Int = 10
    var order: Int = 0
    /// Set on the built-in phases so copies seeded on different devices can be merged.
    var seedKey: String?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    @Relationship(deleteRule: .cascade, inverse: \PhaseOverride.phase)
    var overrides: [PhaseOverride]? = []

    @Relationship(deleteRule: .nullify, inverse: \Program.currentPhase)
    var programs: [Program]? = []

    @Relationship(deleteRule: .nullify, inverse: \Workout.phase)
    var workouts: [Workout]? = []

    @Relationship(deleteRule: .cascade, inverse: \PhaseStep.phase)
    var steps: [PhaseStep]? = []

    init(name: String, sets: Int, reps: Int, order: Int = 0, seedKey: String? = nil) {
        self.name = name
        self.sets = sets
        self.reps = reps
        self.order = order
        self.seedKey = seedKey
    }

    var scheme: String { "\(sets) × \(reps)" }

    /// The name in the app's language for a built-in phase, otherwise as typed.
    var displayName: String { BuiltInName.localized(name) }
}

/// Sets and reps for one exercise of a routine in one phase, replacing the phase default.
@Model
final class PhaseOverride: SyncedRecord {
    var uuid: UUID = UUID()
    var sets: Int = 3
    var reps: Int = 10
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
    var phase: Phase?
    var item: RoutineItem?

    init(sets: Int, reps: Int) {
        self.sets = sets
        self.reps = reps
    }
}

/// One step of a program's phase plan, such as four weeks of Strength. A plan can repeat a
/// phase, for example Strength, Hypertrophy, Strength.
@Model
final class PhaseStep: SyncedRecord {
    var uuid: UUID = UUID()
    var order: Int = 0
    var weeks: Int = 4
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
    var program: Program?
    var phase: Phase?

    init(order: Int, weeks: Int) {
        self.order = order
        self.weeks = weeks
    }
}

/// A training program: the routines followed for a period, typically a few months, before the
/// exercises change. Exactly one program is active; earlier ones are kept as history.
@Model
final class Program: SyncedRecord {
    var uuid: UUID = UUID()
    var name: String = ""
    /// Set on the starter program so copies seeded on different devices can be merged.
    var seedKey: String?
    var startedAt: Date = Date.now
    /// A soft target used for the week counter and the end of program reminder.
    var plannedWeeks: Int = 12
    /// Set when the next program starts; a program without it is the active one.
    var endedAt: Date?
    var currentPhase: Phase?
    var phaseStartedAt: Date = Date.now
    /// Weeks after which switching phase is suggested when the program has no plan.
    var phaseWeeks: Int = 4
    /// Position in the phase plan, or nil when following a phase outside the plan.
    var currentStepIndex: Int?

    @Relationship(deleteRule: .cascade, inverse: \PhaseStep.program)
    var phaseSteps: [PhaseStep]? = []
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    @Relationship(deleteRule: .cascade, inverse: \Routine.program)
    var routines: [Routine]? = []

    @Relationship(deleteRule: .nullify, inverse: \Workout.program)
    var workouts: [Workout]? = []

    init(name: String, startedAt: Date = .now, plannedWeeks: Int = 12, seedKey: String? = nil) {
        self.name = name
        self.startedAt = startedAt
        self.plannedWeeks = plannedWeeks
        self.seedKey = seedKey
    }

    var isActive: Bool { endedAt == nil }

    /// The name in the app's language for the starter program, otherwise as typed.
    var displayName: String { BuiltInName.localized(name) }

    /// The routines in day order.
    var sortedRoutines: [Routine] {
        (routines ?? []).sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) }
    }

    /// The day after the last one trained in this program, wrapping around and skipping days
    /// that have no exercises yet.
    var nextRoutine: Routine? {
        let routines = sortedRoutines
        let trainable = routines.filter { !$0.sortedItems.isEmpty }
        guard let last = finishedWorkouts.last(where: { $0.routine != nil })?.routine,
              let index = routines.firstIndex(where: { $0 === last }) else { return trainable.first }
        for offset in 1...routines.count {
            let candidate = routines[(index + offset) % routines.count]
            if !candidate.sortedItems.isEmpty { return candidate }
        }
        return nil
    }

    /// 1 based week of the current phase.
    var currentPhaseWeek: Int {
        max(Int(Date.now.timeIntervalSince(phaseStartedAt) / (7 * 86_400)) + 1, 1)
    }

    var sortedSteps: [PhaseStep] {
        (phaseSteps ?? []).filter { $0.phase != nil }.sorted { $0.order < $1.order }
    }

    var currentStep: PhaseStep? {
        let steps = sortedSteps
        guard let index = currentStepIndex, steps.indices.contains(index) else { return nil }
        return steps[index]
    }

    var nextStep: PhaseStep? {
        let steps = sortedSteps
        let next = (currentStepIndex ?? -1) + 1
        return steps.indices.contains(next) ? steps[next] : nil
    }

    /// Weeks the current phase is meant to last: its plan step, or the program's default.
    var currentPhaseLength: Int {
        currentStep?.weeks ?? phaseWeeks
    }

    /// Phases offered for this program: the ones in its plan, or every phase without a plan.
    func phasesInUse(from all: [Phase]) -> [Phase] {
        var planned: [Phase] = []
        for step in sortedSteps {
            if let phase = step.phase, !planned.contains(where: { $0 === phase }) {
                planned.append(phase)
            }
        }
        return planned.isEmpty ? all : planned
    }

    func startStep(at index: Int) {
        let steps = sortedSteps
        guard steps.indices.contains(index), let phase = steps[index].phase else { return }
        currentStepIndex = index
        currentPhase = phase
        phaseStartedAt = .now
        try? modelContext?.save()
    }

    /// Switches to a phase picked by hand. Choosing the phase of the next step advances the plan.
    func switchPhase(to phase: Phase) {
        if let next = nextStep, next.phase === phase {
            startStep(at: (currentStepIndex ?? -1) + 1)
            return
        }
        guard phase !== currentPhase else { return }
        currentPhase = phase
        currentStepIndex = nil
        phaseStartedAt = .now
        try? modelContext?.save()
    }

    /// Replaces the phase plan, keeping the current position when it still exists.
    func setPlan(_ plan: [(phase: Phase, weeks: Int)], in context: ModelContext) {
        // Saving the form untouched must not rewrite the steps, which would sync and redraw them.
        let steps = sortedSteps
        let isUnchanged = steps.count == plan.count && zip(steps, plan).allSatisfy { $0.phase === $1.phase && $0.weeks == $1.weeks }
        if !isUnchanged {
            for step in phaseSteps ?? [] {
                context.delete(step)
            }
            for (order, item) in plan.enumerated() {
                let step = PhaseStep(order: order, weeks: item.weeks)
                context.insert(step)
                step.program = self
                step.phase = item.phase
            }
        }
        // Keep following the same step; otherwise pick up the current phase's first step in the plan.
        if !(currentStepIndex.map { plan.indices.contains($0) && plan[$0].phase === currentPhase } ?? false) {
            currentStepIndex = plan.firstIndex { $0.phase === currentPhase }
        }
        try? context.save()
    }

    var finishedWorkouts: [Workout] {
        (workouts ?? []).filter { $0.finishedAt != nil }.sorted { $0.startedAt < $1.startedAt }
    }

    /// 1 based week of the program, counted from its start.
    var currentWeek: Int {
        let end = endedAt ?? .now
        return max(Int(end.timeIntervalSince(startedAt) / (7 * 86_400)) + 1, 1)
    }

    var weekCount: Int {
        max(Int(((endedAt ?? .now).timeIntervalSince(startedAt) / (7 * 86_400)).rounded(.up)), 1)
    }
}

@Model
final class Routine: SyncedRecord {
    var uuid: UUID = UUID()
    var name: String = ""
    /// Position of the day in the program, starting at 0.
    var order: Int = 0
    /// Set on the starter routines so copies seeded on different devices can be merged.
    var seedKey: String?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
    var lastUsedAt: Date?

    @Relationship(deleteRule: .cascade, inverse: \RoutineItem.routine)
    var items: [RoutineItem]? = []

    @Relationship(deleteRule: .nullify, inverse: \Workout.routine)
    var workouts: [Workout]? = []

    var program: Program?

    init(name: String, seedKey: String? = nil) {
        self.name = name
        self.seedKey = seedKey
    }

    var sortedItems: [RoutineItem] {
        (items ?? []).sorted { $0.order < $1.order }
    }

    var displayName: String {
        name.trimmingCharacters(in: .whitespaces).isEmpty
            ? String(localized: "Untitled day", bundle: .app, locale: .app)
            : BuiltInName.localized(name)
    }
}

@Model
final class RoutineItem: SyncedRecord {
    var uuid: UUID = UUID()
    var order: Int = 0
    /// Adjacent items sharing an identifier are performed as a biset, triset or giant set.
    var groupID: UUID?
    /// Rest after each set of this exercise; nil uses the default from settings.
    var restSeconds: Int?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
    var routine: Routine?
    var exercise: Exercise?

    @Relationship(deleteRule: .cascade, inverse: \PhaseOverride.item)
    var overrides: [PhaseOverride]? = []

    init(order: Int) {
        self.order = order
    }

    func override(for phase: Phase?) -> PhaseOverride? {
        guard let phase else { return nil }
        return (overrides ?? []).first { $0.phase === phase }
    }

    /// Sets and reps for this exercise in a phase: its override, or the phase default.
    func targets(for phase: Phase?) -> (sets: Int, reps: Int) {
        if let override = override(for: phase) {
            return (override.sets, override.reps)
        }
        return (phase?.sets ?? 3, phase?.reps ?? 10)
    }
}

@Model
final class Workout: SyncedRecord {
    var uuid: UUID = UUID()
    var name: String = ""
    var startedAt: Date = Date.now
    var finishedAt: Date?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
    /// The program, routine and phase this workout was started from, if any.
    var program: Program?
    var routine: Routine?
    var phase: Phase?
    /// Kept so history still reads correctly if the phase is renamed or deleted.
    var phaseName: String?
    /// How hard the whole session felt, on the 0 to 10 CR-10 scale of session RPE, or nil when it
    /// was never rated. Workouts from before ratings existed are simply unrated.
    var effort: Int?
    /// When the effort was last set, to tell a rating given at the gym from one added later.
    var effortRatedAt: Date?
    /// Context for the rating, as `SessionFeeling` raw values separated by commas.
    var feelingsRaw: String = ""
    /// A short note on how the session went.
    var note: String?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutEntry.workout)
    var entries: [WorkoutEntry]? = []

    init(name: String, startedAt: Date = .now) {
        self.name = name
        self.startedAt = startedAt
    }

    var sortedEntries: [WorkoutEntry] {
        (entries ?? []).sorted { $0.order < $1.order }
    }

    /// The day's name in the app's language when it came from a built-in day, otherwise as typed.
    var displayName: String { BuiltInName.localized(name) }

    /// The phase's name in the app's language, for workouts of a built-in phase.
    var phaseDisplayName: String? { phaseName.map { BuiltInName.localized($0) } }

    var allSets: [WorkoutSet] {
        sortedEntries.flatMap(\.sortedSets)
    }

    var duration: TimeInterval {
        (finishedAt ?? .now).timeIntervalSince(startedAt)
    }

    var doneSets: [WorkoutSet] {
        sortedEntries.flatMap(\.doneSets)
    }

    var volumeKg: Double {
        doneSets.reduce(0) { $0 + $1.weightKg * Double($1.reps) }
    }
}

@Model
final class WorkoutEntry: SyncedRecord {
    var uuid: UUID = UUID()
    var order: Int = 0
    /// Adjacent entries sharing an identifier are performed as a biset, triset or giant set.
    var groupID: UUID?
    /// Rest after each set, copied from the routine; nil uses the default from settings.
    var restSeconds: Int?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
    var workout: Workout?
    var exercise: Exercise?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutSet.entry)
    var sets: [WorkoutSet]? = []

    init(order: Int) {
        self.order = order
    }

    var sortedSets: [WorkoutSet] {
        (sets ?? []).sorted { $0.order < $1.order }
    }

    var doneSets: [WorkoutSet] {
        sortedSets.filter(\.isDone)
    }

    var bestE1RM: Double {
        doneSets.map(\.e1RM).max() ?? 0
    }
}

@Model
final class WorkoutSet: SyncedRecord {
    var uuid: UUID = UUID()
    var order: Int = 0
    var weightKg: Double = 0
    var reps: Int = 0
    var isDone: Bool = false
    var completedAt: Date?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
    var entry: WorkoutEntry?

    init(order: Int, weightKg: Double, reps: Int, isDone: Bool = false) {
        self.order = order
        self.weightKg = weightKg
        self.reps = reps
        self.isDone = isDone
    }

    /// Estimated one rep max using the Epley formula.
    var e1RM: Double {
        guard reps > 0 else { return 0 }
        return reps == 1 ? weightKg : weightKg * (1 + Double(reps) / 30)
    }
}

extension Program {
    /// The program currently being followed.
    @MainActor
    static func active(in context: ModelContext) -> Program? {
        var descriptor = FetchDescriptor<Program>(
            predicate: #Predicate { $0.endedAt == nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }
}
