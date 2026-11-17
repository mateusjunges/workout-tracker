import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Portable copy of all data. Records are identified by `uuid` and weights are in kilograms,
/// so the same format can seed a future API.
struct Backup: Codable {
    static let currentVersion = 1

    var version: Int
    var exportedAt: Date
    var exercises: [ExerciseRecord]
    var phases: [PhaseRecord]
    var programs: [ProgramRecord]
    var routines: [RoutineRecord]
    var workouts: [WorkoutRecord]

    struct ExerciseRecord: Codable {
        var uuid: UUID
        var name: String
        var muscle: String
        var equipment: String
        var seedKey: String?
        var createdAt: Date
        var updatedAt: Date
    }

    struct PhaseRecord: Codable {
        var uuid: UUID
        var name: String
        var sets: Int
        var reps: Int
        var order: Int
        var seedKey: String?
        var createdAt: Date
        var updatedAt: Date
    }

    struct ProgramRecord: Codable {
        var uuid: UUID
        var name: String
        var seedKey: String?
        var startedAt: Date
        var plannedWeeks: Int
        var endedAt: Date?
        var currentPhaseID: UUID?
        var phaseStartedAt: Date
        var phaseWeeks: Int
        var currentStepIndex: Int?
        var steps: [StepRecord]
        var createdAt: Date
        var updatedAt: Date
    }

    struct StepRecord: Codable {
        var uuid: UUID
        var phaseID: UUID?
        var order: Int
        var weeks: Int
        var createdAt: Date
        var updatedAt: Date
    }

    struct RoutineRecord: Codable {
        var uuid: UUID
        var name: String
        var order: Int
        var seedKey: String?
        var programID: UUID?
        var lastUsedAt: Date?
        var createdAt: Date
        var updatedAt: Date
        var items: [ItemRecord]
    }

    struct ItemRecord: Codable {
        var uuid: UUID
        var exerciseID: UUID?
        var order: Int
        var groupID: UUID?
        var restSeconds: Int?
        var overrides: [OverrideRecord]
        var createdAt: Date
        var updatedAt: Date
    }

    struct OverrideRecord: Codable {
        var uuid: UUID
        var phaseID: UUID?
        var sets: Int
        var reps: Int
        var createdAt: Date
        var updatedAt: Date
    }

    struct WorkoutRecord: Codable {
        var uuid: UUID
        var name: String
        var startedAt: Date
        var finishedAt: Date?
        var programID: UUID?
        var routineID: UUID?
        var phaseID: UUID?
        var phaseName: String?
        /// Optional, so backups made before ratings existed still restore, as unrated workouts.
        var effort: Int?
        var effortRatedAt: Date?
        var feelings: [String]?
        var note: String?
        var createdAt: Date
        var updatedAt: Date
        var entries: [EntryRecord]
    }

    struct EntryRecord: Codable {
        var uuid: UUID
        var exerciseID: UUID?
        var order: Int
        var groupID: UUID?
        var restSeconds: Int?
        var createdAt: Date
        var updatedAt: Date
        var sets: [SetRecord]
    }

    struct SetRecord: Codable {
        var uuid: UUID
        var order: Int
        var weightKg: Double
        var reps: Int
        var isDone: Bool
        var completedAt: Date?
        var createdAt: Date
        var updatedAt: Date
    }

    struct RestoreSummary {
        var exercises = 0
        var phases = 0
        var programs = 0
        var routines = 0
        var workouts = 0

        var message: String {
            guard exercises + phases + programs + routines + workouts > 0 else {
                return String(localized: "Everything in this backup is already on this device.", bundle: .app, locale: .app)
            }
            var added: [String] = []
            if workouts > 0 { added.append(counted(workouts, .workouts)) }
            if programs > 0 { added.append(String(localized: "\(programs) programs", bundle: .app, locale: .app)) }
            if routines > 0 { added.append(counted(routines, .days)) }
            if phases > 0 { added.append(String(localized: "\(phases) phases", bundle: .app, locale: .app)) }
            if exercises > 0 { added.append(counted(exercises, .exercises)) }
            let list = added.formatted(.list(type: .and).locale(.app))
            return String(localized: "Added \(list).", bundle: .app, locale: .app, comment: "After importing a backup, followed by what was added, such as 3 workouts and 1 program")
        }
    }

    enum BackupError: LocalizedError {
        case unsupportedVersion(Int)

        var errorDescription: String? {
            switch self {
            case .unsupportedVersion(let version):
                return String(localized: "This backup was made by a newer version of the app (format \(version)).", bundle: .app, locale: .app)
            }
        }
    }

    // MARK: Export

    @MainActor
    static func make(from context: ModelContext) throws -> Backup {
        let exercises = try context.fetch(FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.name)]))
        let phases = try context.fetch(FetchDescriptor<Phase>(sortBy: [SortDescriptor(\.order)]))
        let programs = try context.fetch(FetchDescriptor<Program>(sortBy: [SortDescriptor(\.startedAt)]))
        let routines = try context.fetch(FetchDescriptor<Routine>(sortBy: [SortDescriptor(\.order)]))
        let workouts = try context.fetch(FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.startedAt)]))

        return Backup(
            version: currentVersion,
            exportedAt: .now,
            exercises: exercises.map {
                ExerciseRecord(
                    uuid: $0.uuid, name: $0.name, muscle: $0.muscleRaw, equipment: $0.equipmentRaw,
                    seedKey: $0.seedKey, createdAt: $0.createdAt, updatedAt: $0.updatedAt
                )
            },
            phases: phases.map {
                PhaseRecord(
                    uuid: $0.uuid, name: $0.name, sets: $0.sets, reps: $0.reps, order: $0.order,
                    seedKey: $0.seedKey, createdAt: $0.createdAt, updatedAt: $0.updatedAt
                )
            },
            programs: programs.map {
                ProgramRecord(
                    uuid: $0.uuid, name: $0.name, seedKey: $0.seedKey, startedAt: $0.startedAt, plannedWeeks: $0.plannedWeeks,
                    endedAt: $0.endedAt, currentPhaseID: $0.currentPhase?.uuid, phaseStartedAt: $0.phaseStartedAt,
                    phaseWeeks: $0.phaseWeeks, currentStepIndex: $0.currentStepIndex,
                    steps: $0.sortedSteps.map {
                        StepRecord(
                            uuid: $0.uuid, phaseID: $0.phase?.uuid, order: $0.order, weeks: $0.weeks,
                            createdAt: $0.createdAt, updatedAt: $0.updatedAt
                        )
                    },
                    createdAt: $0.createdAt, updatedAt: $0.updatedAt
                )
            },
            routines: routines.map { routine in
                RoutineRecord(
                    uuid: routine.uuid, name: routine.name, order: routine.order, seedKey: routine.seedKey,
                    programID: routine.program?.uuid, lastUsedAt: routine.lastUsedAt,
                    createdAt: routine.createdAt, updatedAt: routine.updatedAt,
                    items: routine.sortedItems.map { item in
                        ItemRecord(
                            uuid: item.uuid, exerciseID: item.exercise?.uuid, order: item.order, groupID: item.groupID,
                            restSeconds: item.restSeconds,
                            overrides: (item.overrides ?? []).map {
                                OverrideRecord(
                                    uuid: $0.uuid, phaseID: $0.phase?.uuid, sets: $0.sets, reps: $0.reps,
                                    createdAt: $0.createdAt, updatedAt: $0.updatedAt
                                )
                            },
                            createdAt: item.createdAt, updatedAt: item.updatedAt
                        )
                    }
                )
            },
            workouts: workouts.map { workout in
                WorkoutRecord(
                    uuid: workout.uuid, name: workout.name, startedAt: workout.startedAt, finishedAt: workout.finishedAt,
                    programID: workout.program?.uuid, routineID: workout.routine?.uuid,
                    phaseID: workout.phase?.uuid, phaseName: workout.phaseName,
                    effort: workout.effort, effortRatedAt: workout.effortRatedAt,
                    feelings: workout.feelingsRaw.isEmpty ? nil : workout.feelingsRaw.split(separator: ",").map(String.init),
                    note: workout.note,
                    createdAt: workout.createdAt, updatedAt: workout.updatedAt,
                    entries: workout.sortedEntries.map { entry in
                        EntryRecord(
                            uuid: entry.uuid, exerciseID: entry.exercise?.uuid, order: entry.order, groupID: entry.groupID,
                            restSeconds: entry.restSeconds,
                            createdAt: entry.createdAt, updatedAt: entry.updatedAt,
                            sets: entry.sortedSets.map {
                                SetRecord(
                                    uuid: $0.uuid, order: $0.order, weightKg: $0.weightKg, reps: $0.reps, isDone: $0.isDone,
                                    completedAt: $0.completedAt, createdAt: $0.createdAt, updatedAt: $0.updatedAt
                                )
                            }
                        )
                    }
                )
            }
        )
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    static func decode(_ data: Data) throws -> Backup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(Backup.self, from: data)
        guard backup.version <= currentVersion else { throw BackupError.unsupportedVersion(backup.version) }
        return backup
    }

    // MARK: Restore

    /// Adds every record missing from this device. Records that already exist are left untouched,
    /// so restoring the same backup twice is harmless. Built-in records are matched by seed key.
    @MainActor
    func restore(into context: ModelContext) throws -> RestoreSummary {
        var summary = RestoreSummary()

        // A device without history only has the starter program; the backup's programs replace it so
        // they keep their names, dates and which one is active.
        if try context.fetchCount(FetchDescriptor<Workout>()) == 0, !programs.isEmpty {
            for program in try context.fetch(FetchDescriptor<Program>()) {
                context.delete(program)
            }
            try context.save()
        }

        var exercisesByID = try index(context.fetch(FetchDescriptor<Exercise>()), records: exercises, id: \.uuid, seed: \.seedKey)
        for record in exercises where exercisesByID[record.uuid] == nil {
            let exercise = Exercise(
                name: record.name,
                muscle: MuscleGroup(rawValue: record.muscle) ?? .other,
                equipment: Equipment(rawValue: record.equipment) ?? .other,
                seedKey: record.seedKey
            )
            stamp(exercise, uuid: record.uuid, created: record.createdAt, updated: record.updatedAt)
            context.insert(exercise)
            exercisesByID[record.uuid] = exercise
            summary.exercises += 1
        }

        var phasesByID = try index(context.fetch(FetchDescriptor<Phase>()), records: phases, id: \.uuid, seed: \.seedKey)
        for record in phases where phasesByID[record.uuid] == nil {
            let phase = Phase(name: record.name, sets: record.sets, reps: record.reps, order: record.order, seedKey: record.seedKey)
            stamp(phase, uuid: record.uuid, created: record.createdAt, updated: record.updatedAt)
            context.insert(phase)
            phasesByID[record.uuid] = phase
            summary.phases += 1
        }

        let existingPrograms = try context.fetch(FetchDescriptor<Program>())
        var programsByID = index(existingPrograms, records: programs, id: \.uuid, seed: \.seedKey)
        var hasActiveProgram = existingPrograms.contains { $0.endedAt == nil }
        for record in programs where programsByID[record.uuid] == nil {
            let program = Program(name: record.name, startedAt: record.startedAt, plannedWeeks: record.plannedWeeks, seedKey: record.seedKey)
            stamp(program, uuid: record.uuid, created: record.createdAt, updated: record.updatedAt)
            // Only one program can be active; a second one from the backup is archived.
            program.endedAt = record.endedAt ?? (hasActiveProgram ? .now : nil)
            if program.endedAt == nil { hasActiveProgram = true }
            program.phaseStartedAt = record.phaseStartedAt
            program.phaseWeeks = record.phaseWeeks
            context.insert(program)
            program.currentPhase = record.currentPhaseID.flatMap { phasesByID[$0] }
            for stepRecord in record.steps {
                let step = PhaseStep(order: stepRecord.order, weeks: stepRecord.weeks)
                stamp(step, uuid: stepRecord.uuid, created: stepRecord.createdAt, updated: stepRecord.updatedAt)
                context.insert(step)
                step.program = program
                step.phase = stepRecord.phaseID.flatMap { phasesByID[$0] }
            }
            program.currentStepIndex = record.currentStepIndex
            programsByID[record.uuid] = program
            summary.programs += 1
        }

        var routinesByID = try index(context.fetch(FetchDescriptor<Routine>()), records: routines, id: \.uuid, seed: \.seedKey)
        for record in routines where routinesByID[record.uuid] == nil {
            let routine = Routine(name: record.name, seedKey: record.seedKey)
            stamp(routine, uuid: record.uuid, created: record.createdAt, updated: record.updatedAt)
            routine.order = record.order
            routine.lastUsedAt = record.lastUsedAt
            context.insert(routine)
            routine.program = record.programID.flatMap { programsByID[$0] }
            routinesByID[record.uuid] = routine
            for itemRecord in record.items {
                let item = RoutineItem(order: itemRecord.order)
                stamp(item, uuid: itemRecord.uuid, created: itemRecord.createdAt, updated: itemRecord.updatedAt)
                item.groupID = itemRecord.groupID
                item.restSeconds = itemRecord.restSeconds
                context.insert(item)
                item.routine = routine
                item.exercise = itemRecord.exerciseID.flatMap { exercisesByID[$0] }
                for overrideRecord in itemRecord.overrides {
                    let override = PhaseOverride(sets: overrideRecord.sets, reps: overrideRecord.reps)
                    stamp(override, uuid: overrideRecord.uuid, created: overrideRecord.createdAt, updated: overrideRecord.updatedAt)
                    context.insert(override)
                    override.item = item
                    override.phase = overrideRecord.phaseID.flatMap { phasesByID[$0] }
                }
            }
            summary.routines += 1
        }

        let existingWorkouts = try context.fetch(FetchDescriptor<Workout>())
        let workoutIDs = Set(existingWorkouts.map(\.uuid))
        var hasActiveWorkout = existingWorkouts.contains { $0.finishedAt == nil }
        for record in workouts where !workoutIDs.contains(record.uuid) {
            if record.finishedAt == nil {
                guard !hasActiveWorkout else { continue }
                hasActiveWorkout = true
            }
            let workout = Workout(name: record.name, startedAt: record.startedAt)
            stamp(workout, uuid: record.uuid, created: record.createdAt, updated: record.updatedAt)
            workout.finishedAt = record.finishedAt
            workout.phaseName = record.phaseName
            workout.effort = record.effort.map { min(max($0, SessionEffort.range.lowerBound), SessionEffort.range.upperBound) }
            workout.effortRatedAt = record.effortRatedAt
            workout.feelingsRaw = (record.feelings ?? []).joined(separator: ",")
            workout.note = record.note
            context.insert(workout)
            workout.program = record.programID.flatMap { programsByID[$0] }
            workout.routine = record.routineID.flatMap { routinesByID[$0] }
            workout.phase = record.phaseID.flatMap { phasesByID[$0] }
            for entryRecord in record.entries {
                let entry = WorkoutEntry(order: entryRecord.order)
                stamp(entry, uuid: entryRecord.uuid, created: entryRecord.createdAt, updated: entryRecord.updatedAt)
                entry.groupID = entryRecord.groupID
                entry.restSeconds = entryRecord.restSeconds
                context.insert(entry)
                entry.workout = workout
                entry.exercise = entryRecord.exerciseID.flatMap { exercisesByID[$0] }
                for setRecord in entryRecord.sets {
                    let set = WorkoutSet(order: setRecord.order, weightKg: setRecord.weightKg, reps: setRecord.reps, isDone: setRecord.isDone)
                    stamp(set, uuid: setRecord.uuid, created: setRecord.createdAt, updated: setRecord.updatedAt)
                    set.completedAt = setRecord.completedAt
                    context.insert(set)
                    set.entry = entry
                }
            }
            summary.workouts += 1
        }

        try context.save()
        return summary
    }

    /// Maps backup identifiers to records already on this device: by uuid, or by seed key for
    /// built-in records that were seeded separately on each device.
    private func index<Model: SyncedRecord & SeededRecord, Record>(
        _ existing: [Model],
        records: [Record],
        id: KeyPath<Record, UUID>,
        seed: KeyPath<Record, String?>
    ) -> [UUID: Model] {
        var byID = Dictionary(existing.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        let bySeed = Dictionary(
            existing.compactMap { model in model.seedKey.map { ($0, model) } },
            uniquingKeysWith: { first, _ in first }
        )
        for record in records where byID[record[keyPath: id]] == nil {
            if let key = record[keyPath: seed], let match = bySeed[key] {
                byID[record[keyPath: id]] = match
            }
        }
        return byID
    }

    private func stamp(_ record: SyncedRecord, uuid: UUID, created: Date, updated: Date) {
        record.uuid = uuid
        record.createdAt = created
        record.updatedAt = updated
    }
}

/// Built-in records carry a seed key used to match copies across devices and backups.
protocol SeededRecord: AnyObject {
    var seedKey: String? { get }
}

extension Exercise: SeededRecord {}
extension Phase: SeededRecord {}
extension Program: SeededRecord {}
extension Routine: SeededRecord {}

/// Wraps an encoded backup for the system file exporter.
struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
