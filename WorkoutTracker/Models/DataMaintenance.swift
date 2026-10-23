import CoreData
import Foundation
import SwiftData

/// Keeps the store consistent as records arrive from other devices through iCloud.
@MainActor
enum DataMaintenance {
    static func run(_ context: ModelContext) {
        mergeSeededDuplicates(context)
        if context.hasChanges {
            try? context.save()
        }
    }

    /// Trims stray whitespace from day names and removes days left without a name or exercises,
    /// for example when the app was closed while the editor was open. Only run at launch, never
    /// while a day may be being edited.
    static func tidyRoutines(_ context: ModelContext) {
        let routines = (try? context.fetch(FetchDescriptor<Routine>())) ?? []
        for routine in routines {
            let name = routine.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty && routine.sortedItems.isEmpty {
                context.delete(routine)
            } else if name != routine.name {
                routine.name = name
            }
        }
        if context.hasChanges { try? context.save() }
    }

    /// Two devices that both seeded the library end up with two copies of each built-in record.
    /// Keep the oldest copy, which every device picks the same way, and move history onto it.
    static func mergeSeededDuplicates(_ context: ModelContext) {
        let exercises = (try? context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.seedKey != nil }))) ?? []
        for (keeper, duplicates) in seededGroups(exercises, key: \.seedKey) {
            for duplicate in duplicates {
                for entry in duplicate.entries ?? [] { entry.exercise = keeper }
                for item in duplicate.routineItems ?? [] { item.exercise = keeper }
                context.delete(duplicate)
            }
        }

        let phases = (try? context.fetch(FetchDescriptor<Phase>(predicate: #Predicate { $0.seedKey != nil }))) ?? []
        for (keeper, duplicates) in seededGroups(phases, key: \.seedKey) {
            for duplicate in duplicates {
                for override in duplicate.overrides ?? [] { override.phase = keeper }
                for program in duplicate.programs ?? [] { program.currentPhase = keeper }
                for workout in duplicate.workouts ?? [] { workout.phase = keeper }
                for step in duplicate.steps ?? [] { step.phase = keeper }
                context.delete(duplicate)
            }
        }

        let programs = (try? context.fetch(FetchDescriptor<Program>(predicate: #Predicate { $0.seedKey != nil }))) ?? []
        for (keeper, duplicates) in seededGroups(programs, key: \.seedKey) {
            for duplicate in duplicates {
                for workout in duplicate.workouts ?? [] { workout.program = keeper }
                // Routines are merged below by their own seed key.
                for routine in duplicate.routines ?? [] { routine.program = keeper }
                context.delete(duplicate)
            }
        }

        let routines = (try? context.fetch(FetchDescriptor<Routine>(predicate: #Predicate { $0.seedKey != nil }))) ?? []
        for (keeper, duplicates) in seededGroups(routines, key: \.seedKey) {
            for duplicate in duplicates {
                for workout in duplicate.workouts ?? [] { workout.routine = keeper }
                context.delete(duplicate)
            }
        }
    }

    /// Groups records sharing a seed key, ordered oldest first, and splits off the one to keep.
    private static func seededGroups<T: SyncedRecord>(_ records: [T], key: KeyPath<T, String?>) -> [(T, [T])] {
        Dictionary(grouping: records) { $0[keyPath: key] ?? "" }.values.compactMap { group in
            guard group.count > 1 else { return nil }
            let ordered = group.sorted { ($0.createdAt, $0.uuid.uuidString) < ($1.createdAt, $1.uuid.uuidString) }
            return (ordered[0], Array(ordered.dropFirst()))
        }
    }

    // MARK: Observers

    /// Stamps `updatedAt` on every record the app changes. Inserted records already carry their
    /// dates, which a restore sets to the original values.
    static func stampUpdates(on context: ModelContext) {
        _ = NotificationCenter.default.addObserver(forName: ModelContext.willSave, object: context, queue: nil) { notification in
            // The context comes from the notification rather than a capture, as it is not Sendable.
            guard let context = notification.object as? ModelContext else { return }
            MainActor.assumeIsolated {
                let now = Date.now
                for model in context.changedModelsArray {
                    guard let record = model as? SyncedRecord, now.timeIntervalSince(record.updatedAt) > 1 else { continue }
                    record.updatedAt = now
                }
            }
        }
    }

    /// Runs maintenance on the app's store whenever an iCloud import finishes, seeding the library
    /// if it is still empty.
    static func runAfterCloudImports() {
        _ = NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification,
            object: nil,
            queue: .main
        ) { notification in
            guard let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey] as? NSPersistentCloudKitContainer.Event,
                  event.type == .import, event.endDate != nil else { return }
            MainActor.assumeIsolated {
                let context = AppServices.container.mainContext
                SeedData.seedIfNeeded(context, ignoringOtherDevices: true)
                run(context)
            }
        }
    }
}
