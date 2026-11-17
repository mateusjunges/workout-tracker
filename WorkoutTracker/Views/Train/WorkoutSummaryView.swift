import SwiftUI

struct WorkoutSummaryView: View {
    let workout: Workout

    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var appeared = false

    var body: some View {
        let recap = WorkoutRecap(workout)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                    .padding(.bottom, 8)
                stats(recap)
                effort
                if !recap.records.isEmpty {
                    records(recap)
                }
                exercises(recap)
            }
            .frame(maxWidth: 600, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 36)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background)
        // Pinned, so the way out stays in reach however long the list of exercises gets.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Done") { dismiss() }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: 600)
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity)
        }
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: appeared)
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.4)) { appeared = true }
        }
        // The rating is written as it changes; Done and swiping the sheet away both keep it.
        .onDisappear { try? workout.modelContext?.save() }
    }

    /// Optional: Done without a rating leaves the workout unrated, and History can rate it later.
    private var effort: some View {
        EffortEditor(
            effort: workout.effortBinding,
            feelings: workout.feelingsBinding,
            note: workout.noteBinding,
            duration: workout.duration
        )
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 24)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 60, height: 60)
                .background(Theme.accent, in: Circle())
                .scaleEffect(appeared ? 1 : 0.5)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Workout complete")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                Text(workout.displayName)
                    .font(.largeTitle.bold())
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text(context)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }

    private var context: String {
        let date = workout.startedAt.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().locale(.app))
        return [date, workout.phaseDisplayName].compactMap { $0 }.joined(separator: " · ")
    }

    private func stats(_ recap: WorkoutRecap) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            if workout.volumeKg > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Volume")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                    HStack(alignment: .firstTextBaseline) {
                        Text(settings.volume(workout.volumeKg))
                            .font(.system(size: 40, weight: .bold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Spacer(minLength: 8)
                        if let previous = recap.previousVolumeKg, previous > 0 {
                            volumeChange(from: previous)
                        }
                    }
                }
                Divider().overlay(Theme.separator)
            }
            HStack(alignment: .top, spacing: 12) {
                stat("Time", workout.durationText)
                stat("Sets", "\(workout.doneSets.count)")
                stat("Exercises", "\(recap.exercises.count)")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 24)
    }

    private func volumeChange(from previous: Double) -> some View {
        let change = workout.volumeKg - previous
        return VStack(alignment: .trailing, spacing: 1) {
            Text("\(change < 0 ? "−" : "+")\(settings.volume(abs(change)))")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(change > 0 ? Theme.accent : Theme.secondaryText)
            Text("vs last time")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
        .fixedSize()
    }

    private func stat(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func records(_ recap: WorkoutRecap) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(recap.records.count == 1 ? LocalizedStringKey("New record") : "\(recap.records.count) new records", systemImage: "trophy.fill")
                .font(.headline)
                .foregroundStyle(Theme.accent)
            ForEach(recap.records) { result in
                if let record = result.record {
                    HStack {
                        Text(result.name)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("e1RM \(settings.estimate(record.e1RM))")
                                .fontWeight(.semibold)
                            Text("was \(settings.estimate(record.previous))")
                                .font(.caption)
                                .foregroundStyle(Theme.secondaryText)
                        }
                        .monospacedDigit()
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 24)
    }

    private func exercises(_ recap: WorkoutRecap) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Exercises")
                .font(.headline)
                .padding(.bottom, 10)
            ForEach(recap.exercises) { result in
                Divider().overlay(Theme.separator)
                exerciseRow(result)
                    .padding(.vertical, 11)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 24)
    }

    private func exerciseRow(_ result: WorkoutRecap.ExerciseResult) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(result.name)
                        .lineLimit(2)
                    if result.record != nil {
                        Image(systemName: "trophy.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.accent)
                            .accessibilityLabel("New record")
                    }
                }
                Text(counted(result.setCount, .sets))
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(settings.setText(weightKg: result.bestWeightKg, reps: result.bestReps, equipment: result.equipment))
                    .monospacedDigit()
                if let change = result.e1RMChange, abs(change) >= 0.05 {
                    Text("\(change < 0 ? "−" : "+")\(settings.estimate(abs(change))) e1RM")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(change > 0 ? Theme.accent : Theme.secondaryText)
                }
            }
            .fixedSize()
        }
    }
}

struct StatTile: View {
    let title: LocalizedStringKey
    let value: String

    /// `count` tiles a row, or one at accessibility text sizes, where a third of a small phone no
    /// longer holds a word such as "Semanas" and it would break mid word.
    static func columns(_ count: Int, for size: DynamicTypeSize) -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: size.isAccessibilitySize ? 1 : count)
    }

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
