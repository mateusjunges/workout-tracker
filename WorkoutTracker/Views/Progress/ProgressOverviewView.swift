import Charts
import SwiftData
import SwiftUI

struct ProgressOverviewView: View {
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @Query(filter: #Predicate<Workout> { $0.finishedAt != nil }, sort: \Workout.startedAt)
    private var workouts: [Workout]

    @Environment(AppSettings.self) private var settings
    @State private var search = ""
    /// The open exercise, kept above the split view so folding and unfolding keep it.
    @SceneStorage("progress.selection") private var selectionID: String?
    @State private var columnVisibility = NavigationSplitViewVisibility.all

    /// What the detail shows: an exercise, or the training load.
    private enum Item: Hashable {
        case trainingLoad
        case exercise(UUID)

        static let trainingLoadKey = "trainingLoad"

        init?(storage: String) {
            if storage == Self.trainingLoadKey {
                self = .trainingLoad
            } else if let id = UUID(uuidString: storage) {
                self = .exercise(id)
            } else {
                return nil
            }
        }

        var storage: String {
            switch self {
            case .trainingLoad: Self.trainingLoadKey
            case .exercise(let id): id.uuidString
            }
        }
    }

    private var selection: Binding<Item?> {
        Binding(
            get: { selectionID.flatMap(Item.init(storage:)) },
            set: { selectionID = $0?.storage }
        )
    }

    private var selectedExercise: Exercise? {
        guard case .exercise(let id) = selection.wrappedValue else { return nil }
        return exercises.first { $0.uuid == id }
    }

    private struct Row: Identifiable {
        let exercise: Exercise
        let sessions: [ExerciseSession]
        var id: PersistentIdentifier { exercise.persistentModelID }
    }

    private var rows: [Row] {
        exercises
            .filter { search.isEmpty || $0.displayName.localizedCaseInsensitiveContains(search) || $0.name.localizedCaseInsensitiveContains(search) }
            .map { Row(exercise: $0, sessions: $0.sessions) }
            .filter { !$0.sessions.isEmpty }
            .sorted { ($0.sessions.last?.date ?? .distantPast) > ($1.sessions.last?.date ?? .distantPast) }
    }

    private struct Week: Identifiable {
        let start: Date
        let workouts: Int
        let sets: Int
        var id: Date { start }
    }

    private var weeks: [Week] {
        let calendar = Calendar.current
        guard let thisWeek = calendar.dateInterval(of: .weekOfYear, for: .now)?.start else { return [] }
        return (0..<8).reversed().compactMap { offset in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -offset, to: thisWeek),
                  let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) else { return nil }
            let inWeek = workouts.filter { $0.startedAt >= start && $0.startedAt < end }
            return Week(start: start, workouts: inWeek.count, sets: inWeek.reduce(0) { $0 + $1.doneSets.count })
        }
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            exerciseList
        } detail: {
            if selection.wrappedValue == .trainingLoad {
                TrainingLoadView()
            } else if let exercise = selectedExercise {
                ExerciseProgressView(exercise: exercise)
            } else {
                ContentUnavailableView(
                    "No exercise selected",
                    systemImage: "chart.line.uptrend.xyaxis",
                    description: Text("Pick an exercise to see how it has moved.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.background)
            }
        }
        .listDetailColumns($columnVisibility)
    }

    private var exerciseList: some View {
        List(selection: selection) {
            Section {
                weeklyCard
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                NavigationLink(value: Item.trainingLoad) {
                    TrainingLoadRow()
                }
                .listRowBackground(selection.wrappedValue == .trainingLoad ? Theme.raised : Theme.card)
            }

            Section("Exercises") {
                if rows.isEmpty {
                    (search.isEmpty ? Text("Log a workout to start tracking progress.") : Text("No matching exercises."))
                        .foregroundStyle(Theme.secondaryText)
                        .listRowBackground(Theme.card)
                }
                ForEach(rows) { row in
                    NavigationLink(value: Item.exercise(row.exercise.uuid)) {
                        ExerciseProgressRow(exercise: row.exercise, sessions: row.sessions)
                    }
                    .listRowBackground(selection.wrappedValue == .exercise(row.exercise.uuid) ? Theme.raised : Theme.card)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Progress")
        .searchable(text: $search, prompt: "Search exercises")
    }

    private var weeklyCard: some View {
        let current = weeks.last
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("This week")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                    Text("\(counted(current?.workouts ?? 0, .workouts)) · \(counted(current?.sets ?? 0, .sets))")
                        .font(.title3.weight(.semibold))
                }
                Spacer()
            }

            Chart(weeks) { week in
                BarMark(
                    x: .value("Week", week.start, unit: .weekOfYear),
                    y: .value("Sets", week.sets)
                )
                .foregroundStyle(week.id == current?.id ? Theme.accent : Theme.raised)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .weekOfYear, count: 2)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine().foregroundStyle(Theme.separator)
                    AxisValueLabel()
                }
            }
            .frame(height: 140)

            Text("Sets per week")
                .font(.caption)
                .foregroundStyle(Theme.tertiaryText)
        }
        .padding(20)
        .card(radius: 24)
    }
}

private struct ExerciseProgressRow: View {
    let exercise: Exercise
    let sessions: [ExerciseSession]
    @Environment(AppSettings.self) private var settings

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(exercise.displayName)
                    .font(.body.weight(.semibold))
                Text("\(sessions.count) sessions · \(sessions.last?.date ?? .now, format: .relative(presentation: .named))")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if exercise.isWeighted {
                    Text(settings.estimate(sessions.map(\.bestE1RM).max() ?? 0))
                        .font(.body.weight(.semibold).monospacedDigit())
                    Text("best e1RM")
                        .font(.caption2)
                        .foregroundStyle(Theme.tertiaryText)
                } else {
                    Text("\(sessions.map(\.maxReps).max() ?? 0)")
                        .font(.body.weight(.semibold).monospacedDigit())
                    Text("max reps")
                        .font(.caption2)
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
