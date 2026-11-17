import SwiftData
import SwiftUI
import WatchKit

/// A workout in progress, in three pages like the Workout app: controls on the left, the current set
/// in the middle and the exercises on the right.
struct WatchWorkoutView: View {
    @Bindable var workout: Workout

    @Environment(RestTimer.self) private var restTimer
    @Environment(WorkoutHealth.self) private var health

    @State private var page = Page.initial

    private enum Page: String, Hashable {
        case controls, set, exercises

        /// The set, or in debug builds the page named by `-page <name>`, for screenshots.
        static var initial: Page {
            #if DEBUG
            let arguments = ProcessInfo.processInfo.arguments
            if let index = arguments.firstIndex(of: "-page"), arguments.indices.contains(index + 1),
               let page = Page(rawValue: arguments[index + 1]) {
                return page
            }
            #endif
            return .set
        }
    }

    var body: some View {
        TabView(selection: $page) {
            WatchControlsPage(workout: workout)
                .tag(Page.controls)
            WatchSetPage(workout: workout)
                .tag(Page.set)
            WatchExercisesPage(workout: workout) { page = .set }
                .tag(Page.exercises)
        }
        .tabViewStyle(.page)
        .navigationBarBackButtonHidden()
        .task(id: workout.startedAt) {
            await health.start(at: workout.startedAt)
        }
        .onChange(of: restTimer.completions) {
            WKInterfaceDevice.current().play(.notification)
        }
    }
}

// MARK: - Current set

/// The next set to do: its weight on the Digital Crown, reps on buttons and a button to log it.
/// While resting, the countdown takes over with the next set below it.
private struct WatchSetPage: View {
    @Bindable var workout: Workout

    @Environment(WorkoutSession.self) private var session
    @Environment(RestTimer.self) private var restTimer
    @Environment(AppSettings.self) private var settings

    @State private var crownValue = 0.0

    var body: some View {
        if let set = session.currentSet(in: workout), let entry = set.entry {
            if restTimer.isRunning {
                WatchRestView(nextSet: description(of: set, in: entry))
            } else {
                editor(for: set, in: entry)
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(Theme.accent)
                Text("All sets done")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text("Swipe right to finish.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func editor(for set: WorkoutSet, in entry: WorkoutEntry) -> some View {
        let equipment = entry.exercise?.equipment
        let usesWeight = equipment != .bodyweight
        return VStack(spacing: 6) {
            VStack(spacing: 1) {
                Text(verbatim: exerciseName(entry))
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(verbatim: position(of: set, in: entry))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if usesWeight {
                    Text(settings.number(settings.display(set.weightKg)))
                        .font(.system(.title, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.accent)
                    Text(settings.unit.rawValue)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(verbatim: "×")
                        .foregroundStyle(.secondary)
                }
                Text(verbatim: "\(set.reps)")
                    .font(.system(.title, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(usesWeight ? .white : Theme.accent)
                if !usesWeight {
                    (set.weightKg > 0 ? Text("reps · \(settings.load(set.weightKg, equipment: .bodyweight))") : Text("reps"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .focusable()
            .digitalCrownRotation(
                $crownValue,
                from: usesWeight ? scale(for: set).minimum : 0,
                through: usesWeight ? scale(for: set).value(at: scale(for: set).count - 1) : 100,
                by: usesWeight ? scale(for: set).step : 1,
                sensitivity: .low,
                isContinuous: false,
                isHapticFeedbackEnabled: true
            )
            .onAppear { crownValue = crownStart(for: set, usesWeight: usesWeight) }
            // Follows the buttons and synced edits, or the next turn would undo them.
            .onChange(of: crownStart(for: set, usesWeight: usesWeight)) { _, value in crownValue = value }
            .onChange(of: crownValue) { _, value in
                applyCrown(value, to: set, usesWeight: usesWeight)
            }
            .accessibilityElement(children: .combine)
            .accessibilityHint(usesWeight ? Text("Turn the Digital Crown to change the weight.") : Text("Turn the Digital Crown to change the reps."))

            if equipment == .barbell, let plates = settings.plateText(forKg: set.weightKg) {
                Text(plates)
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                Button("Fewer reps", systemImage: "minus") { session.adjustReps(of: set, by: -1) }
                    .tint(Theme.raised)
                Button("Log set", systemImage: "checkmark") {
                    session.log(set, weightKg: set.weightKg, reps: set.reps)
                    WKInterfaceDevice.current().play(.success)
                }
                .tint(Theme.accent)
                .foregroundStyle(.black)
                Button("More reps", systemImage: "plus") { session.adjustReps(of: set, by: 1) }
                    .tint(Theme.raised)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 4)
    }

    /// The weights the Crown moves through: from the bar in steps of the smallest plate pair on a
    /// barbell, the same scale as the iPhone's wheel.
    private func scale(for set: WorkoutSet) -> WeightScale {
        settings.weightScale(for: set.entry?.exercise?.equipment)
    }

    /// Where the Crown sits for a set: its weight on the scale, or where the scale starts for a set
    /// without a weight, matching what the first turn moves from.
    private func crownStart(for set: WorkoutSet, usesWeight: Bool) -> Double {
        guard usesWeight else { return Double(set.reps) }
        let scale = scale(for: set)
        return set.weightKg > 0 ? scale.nearest(settings.display(set.weightKg)) : scale.start
    }

    private func applyCrown(_ value: Double, to set: WorkoutSet, usesWeight: Bool) {
        if usesWeight {
            let steps = Int(((value - crownStart(for: set, usesWeight: true)) / scale(for: set).step).rounded())
            if steps != 0 { session.adjustWeight(of: set, bySteps: steps) }
        } else {
            let delta = Int(value.rounded()) - set.reps
            if delta != 0 { session.adjustReps(of: set, by: delta) }
        }
    }

    private func position(of set: WorkoutSet, in entry: WorkoutEntry) -> String {
        let number = (entry.sortedSets.firstIndex { $0 === set } ?? 0) + 1
        let text = String(localized: "Set \(number) of \(entry.sortedSets.count)", bundle: .app, locale: .app)
        let group = SetGroups.group(containing: entry, in: workout.sortedEntries)
        return group.count > 1 ? "\(SetGroups.name(forCount: group.count)) · \(text)" : text
    }

    private func exerciseName(_ entry: WorkoutEntry) -> String {
        entry.exercise?.displayName ?? String(localized: "Exercise", bundle: .app, locale: .app)
    }

    private func description(of set: WorkoutSet, in entry: WorkoutEntry) -> String {
        let name = exerciseName(entry)
        return "\(name) · \(settings.setText(weightKg: set.weightKg, reps: set.reps, equipment: entry.exercise?.equipment))"
    }
}

/// The rest countdown, with the set that comes after it.
private struct WatchRestView: View {
    let nextSet: String

    @Environment(RestTimer.self) private var timer

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(timer.endDate?.timeIntervalSince(context.date) ?? 0, 0)
            let progress = timer.total > 0 ? remaining / timer.total : 0
            VStack(spacing: 6) {
                ZStack {
                    Circle().stroke(Theme.raised, lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("Rest")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(Duration.seconds(remaining.rounded(.up)).formatted(.time(pattern: .minuteSecond).locale(.app)))
                            .font(.system(.title2, design: .rounded).weight(.semibold))
                            .monospacedDigit()
                    }
                }
                .frame(maxHeight: 96)

                Text(verbatim: nextSet)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                HStack(spacing: 6) {
                    Button("+15 s") { timer.add(15) }
                        .tint(Theme.raised)
                    Button("Skip") { timer.skip() }
                        .tint(Theme.accent)
                        .foregroundStyle(.black)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
}

// MARK: - Exercises

/// Every exercise of the workout with its progress. Tapping one opens it.
private struct WatchExercisesPage: View {
    let workout: Workout
    let onSelect: () -> Void

    @Environment(WorkoutSession.self) private var session

    var body: some View {
        let selected = session.selectedEntry(in: workout)
        List(workout.sortedEntries) { entry in
            Button {
                session.selectedEntryID = entry.uuid
                onSelect()
            } label: {
                HStack {
                    Text(verbatim: entry.exercise?.displayName ?? String(localized: "Exercise", bundle: .app, locale: .app))
                        .lineLimit(3)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 4)
                    let done = entry.doneSets.count
                    let total = entry.sortedSets.count
                    if total > 0 && done == total {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Theme.accent)
                    } else {
                        Text(verbatim: "\(done)/\(total)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listItemTint(entry === selected ? Theme.accent.opacity(0.25) : nil)
        }
        .navigationTitle("Exercises")
    }
}

// MARK: - Controls

/// Time, heart rate and energy, with the buttons to finish or discard the workout.
private struct WatchControlsPage: View {
    let workout: Workout

    @Environment(\.modelContext) private var context
    @Environment(WorkoutHealth.self) private var health

    @State private var confirmingFinish = false
    @State private var confirmingDiscard = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: workout.displayName)
                    .font(.headline)
                Text(workout.startedAt, style: .timer)
                    .font(.system(.title2, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.accent)
                if health.isRunning {
                    HStack(spacing: 12) {
                        Label(health.heartRate.map { "\(Int($0))" } ?? "--", systemImage: "heart.fill")
                            .foregroundStyle(.red)
                        Label("\(Int(health.activeEnergy)) kcal", systemImage: "flame.fill")
                            .foregroundStyle(.orange)
                    }
                    .font(.footnote.monospacedDigit())
                }
                Text("\(workout.doneSets.count) of \(workout.allSets.count) sets")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Button("Finish", systemImage: "checkmark") { confirmingFinish = true }
                    .tint(Theme.accent)
                    .foregroundStyle(.black)
                    .buttonStyle(.borderedProminent)
                    .padding(.top, 4)
                Button("Discard", systemImage: "trash", role: .destructive) { confirmingDiscard = true }
                    .tint(.red)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .confirmationDialog(
            workout.doneSets.isEmpty ? Text("Nothing logged yet") : Text("Finish workout?"),
            isPresented: $confirmingFinish
        ) {
            if workout.doneSets.isEmpty {
                Button("Discard workout", role: .destructive) { discard() }
            } else {
                Button("Finish workout") { finish() }
            }
        }
        .confirmationDialog("Discard this workout?", isPresented: $confirmingDiscard) {
            Button("Discard workout", role: .destructive) { discard() }
        }
    }

    private func finish() {
        WorkoutBuilder.finish(workout, in: context)
    }

    private func discard() {
        context.delete(workout)
        try? context.save()
    }
}
