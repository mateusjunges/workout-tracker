import SwiftData
import SwiftUI

/// The active workout when there is one, from this watch or the iPhone; otherwise the program's days.
struct WatchRootView: View {
    @Query(filter: #Predicate<Workout> { $0.finishedAt == nil }, sort: \Workout.startedAt)
    private var activeWorkouts: [Workout]

    @Environment(\.modelContext) private var context
    @Environment(WorkoutSession.self) private var session
    @Environment(WorkoutHealth.self) private var health

    var body: some View {
        NavigationStack {
            if let workout = activeWorkouts.first {
                WatchWorkoutView(workout: workout)
            } else {
                WatchStartView()
            }
        }
        .onChange(of: activeWorkouts.first?.uuid) { previous, _ in
            if let previous, !activeWorkouts.contains(where: { $0.uuid == previous }) {
                session.workoutEnded()
                endHealthSession(of: previous)
            }
        }
    }

    /// Ends the Health session of a workout that stopped being active, here or on the iPhone: saved
    /// when the workout was finished, dropped when it was deleted.
    private func endHealthSession(of id: UUID) {
        var descriptor = FetchDescriptor<Workout>(predicate: #Predicate { $0.uuid == id })
        descriptor.fetchLimit = 1
        if let finishedAt = (try? context.fetch(descriptor))?.first?.finishedAt {
            Task { await health.finish(at: finishedAt) }
        } else {
            health.discard()
        }
    }
}

/// The current program's days, next one first, ready to start.
struct WatchStartView: View {
    @Query(filter: #Predicate<Program> { $0.endedAt == nil }, sort: \Program.startedAt, order: .reverse)
    private var activePrograms: [Program]

    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings

    var body: some View {
        if let program = activePrograms.first, !program.sortedRoutines.isEmpty {
            let next = program.nextRoutine
            List {
                if let next {
                    Section("Up next") {
                        row(for: next, in: program, isNext: true)
                    }
                }
                Section(program.currentPhase.map { "\($0.displayName) · \($0.scheme)" } ?? program.displayName) {
                    ForEach(program.sortedRoutines.filter { $0 !== next }) { routine in
                        row(for: routine, in: program, isNext: false)
                    }
                }
            }
            .navigationTitle("Workouts")
        } else {
            ContentUnavailableView(
                "No days yet",
                systemImage: "dumbbell",
                description: Text("Set up a program on your iPhone. Its days show up here through iCloud.")
            )
        }
    }

    private func row(for routine: Routine, in program: Program, isNext: Bool) -> some View {
        Button {
            WorkoutBuilder.start(routine: routine, in: context, settings: settings)
            try? context.save()
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: routine.displayName)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Text(verbatim: counted(routine.sortedItems.count, .exercises))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
        .listItemTint(isNext ? Theme.accent.opacity(0.25) : nil)
        .disabled(routine.sortedItems.isEmpty)
    }
}
