import Charts
import SwiftData
import SwiftUI

struct ProgressOverviewView: View {
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @Query(filter: #Predicate<Workout> { $0.finishedAt != nil }, sort: \Workout.startedAt)
    private var workouts: [Workout]

    @Environment(AppSettings.self) private var settings
    @State private var search = ""

    private struct Row: Identifiable {
        let exercise: Exercise
        let sessions: [ExerciseSession]
        var id: PersistentIdentifier { exercise.persistentModelID }
    }

    private var rows: [Row] {
        exercises
            .filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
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
        NavigationStack {
            List {
                Section {
                    weeklyCard
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section("Exercises") {
                    if rows.isEmpty {
                        Text(search.isEmpty ? "Log a workout to start tracking progress." : "No matching exercises.")
                            .foregroundStyle(Theme.secondaryText)
                            .listRowBackground(Theme.card)
                    }
                    ForEach(rows) { row in
                        NavigationLink(value: row.exercise) {
                            ExerciseProgressRow(exercise: row.exercise, sessions: row.sessions)
                        }
                        .listRowBackground(Theme.card)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Progress")
            .searchable(text: $search, prompt: "Search exercises")
            .navigationDestination(for: Exercise.self) { exercise in
                ExerciseProgressView(exercise: exercise)
            }
        }
    }

    private var weeklyCard: some View {
        let current = weeks.last
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("This week")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                    Text("\(current?.workouts ?? 0) workouts · \(current?.sets ?? 0) sets")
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
                Text(exercise.name)
                    .font(.body.weight(.semibold))
                Text("\(sessions.count) session\(sessions.count == 1 ? "" : "s") · \(sessions.last?.date.formatted(.relative(presentation: .named)) ?? "")")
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
