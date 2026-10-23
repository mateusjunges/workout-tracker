import SwiftUI

struct WorkoutSummaryView: View {
    let workout: Workout

    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    private struct Record: Identifiable {
        let id = UUID()
        let name: String
        let e1RM: Double
        let previous: Double
    }

    /// Exercises whose best estimated 1RM beat every earlier session.
    private var records: [Record] {
        workout.sortedEntries.compactMap { entry in
            guard let exercise = entry.exercise, exercise.isWeighted else { return nil }
            let best = entry.bestE1RM
            let previous = exercise.sessions
                .filter { $0.entry !== entry && $0.date < workout.startedAt }
                .map(\.bestE1RM)
                .max()
            guard let previous, best > previous + 0.01 else { return nil }
            return Record(name: exercise.name, e1RM: best, previous: previous)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: "checkmark")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 84, height: 84)
                    .background(Theme.accent, in: Circle())
                    .padding(.top, 36)

                VStack(spacing: 6) {
                    Text("Workout complete")
                        .font(.title.bold())
                    Text(workout.name)
                        .foregroundStyle(Theme.secondaryText)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    StatTile(title: "Duration", value: Duration.seconds(workout.duration).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
                    StatTile(title: "Volume", value: settings.volume(workout.volumeKg))
                    StatTile(title: "Sets", value: "\(workout.doneSets.count)")
                    StatTile(title: "Exercises", value: "\(workout.sortedEntries.count)")
                }

                if !records.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("New records", systemImage: "trophy.fill")
                            .font(.headline)
                            .foregroundStyle(Theme.accent)
                        ForEach(records) { record in
                            HStack {
                                Text(record.name)
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("e1RM \(settings.estimate(record.e1RM))")
                                        .fontWeight(.semibold)
                                    Text("was \(settings.estimate(record.previous))")
                                        .font(.caption)
                                        .foregroundStyle(Theme.secondaryText)
                                }
                            }
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(radius: 24)
                }

                Button("Done") { dismiss() }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .presentationDragIndicator(.visible)
    }
}

struct StatTile: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            Text(value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .card(radius: 22)
    }
}
