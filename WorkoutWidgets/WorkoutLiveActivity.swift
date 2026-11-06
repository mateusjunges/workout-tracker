import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(Color(white: 0.07))
                .activitySystemActionForegroundColor(Theme.accent)
        } dynamicIsland: { context in
            let state = context.state
            let rest = RestWindow(state: state, isStale: context.isStale)

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.exerciseName)
                            .font(.headline)
                            .lineLimit(1)
                        Text(state.detail)
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                            .lineLimit(1)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let rest {
                        RestPill(rest: rest)
                    } else {
                        Text(context.attributes.startedAt, style: .timer)
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(Theme.secondaryText)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 64)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if state.allDone {
                        AllDoneView(canFinish: state.doneSets > 0)
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            SetSummary(state: state, size: 26)
                            Controls(unit: state.unit)
                        }
                        .padding(.top, 4)
                    }
                }
            } compactLeading: {
                Image(systemName: "dumbbell.fill")
                    .foregroundStyle(Theme.accent)
            } compactTrailing: {
                if let rest {
                    Text(timerInterval: rest.start...rest.end, countsDown: true)
                        .monospacedDigit()
                        .foregroundStyle(Theme.accent)
                        .frame(width: 42)
                } else {
                    Text("\(state.doneSets)/\(state.totalSets)")
                        .monospacedDigit()
                        .foregroundStyle(Theme.accent)
                }
            } minimal: {
                if let rest {
                    Text(timerInterval: rest.start...rest.end, countsDown: true)
                        .monospacedDigit()
                        .font(.caption2)
                        .foregroundStyle(Theme.accent)
                } else {
                    Image(systemName: "dumbbell.fill")
                        .foregroundStyle(Theme.accent)
                }
            }
            .keylineTint(Theme.accent)
        }
    }
}

/// A rest period that has not run out yet.
private struct RestWindow {
    let start: Date
    let end: Date

    init?(state: WorkoutActivityAttributes.ContentState, isStale: Bool) {
        guard !isStale, let start = state.restStart, let end = state.restEnd, end > .now, end > start else { return nil }
        self.start = start
        self.end = end
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    var body: some View {
        if let recap = context.state.recap {
            RecapView(state: context.state, recap: recap)
                .padding(16)
        } else {
            activeBody
        }
    }

    private var activeBody: some View {
        let state = context.state
        let rest = RestWindow(state: state, isStale: context.isStale)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.allDone ? state.workoutName : state.exerciseName)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(state.allDone ? "\(state.doneSets) sets logged" : state.detail)
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if let rest {
                    RestPill(rest: rest)
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "stopwatch")
                        Text(context.attributes.startedAt, style: .timer)
                            .monospacedDigit()
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: 90, alignment: .trailing)
                }
            }

            if let rest {
                ProgressView(timerInterval: rest.start...rest.end, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.linear)
                .tint(Theme.accent)
            }

            if state.allDone {
                AllDoneView(canFinish: state.doneSets > 0)
            } else {
                SetSummary(state: state, size: 30)
                Controls(unit: state.unit)
            }
        }
        .padding(16)
    }
}

private struct SetSummary: View {
    let state: WorkoutActivityAttributes.ContentState
    let size: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(Text(state.load)) \(Text("×").foregroundStyle(Theme.secondaryText)) \(Text("\(state.reps)"))")
                .font(.system(size: size, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            if let plates = state.plates {
                Text(plates)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Theme.tertiaryText)
                    .lineLimit(1)
            }
        }
    }
}

private struct Controls: View {
    let unit: String

    var body: some View {
        HStack(spacing: 8) {
            Stepper(title: unit, minus: AdjustWeightIntent(steps: -1), plus: AdjustWeightIntent(steps: 1))
            Stepper(title: "reps", minus: AdjustRepsIntent(delta: -1), plus: AdjustRepsIntent(delta: 1))
            Spacer(minLength: 0)
            ActionButton(title: "Log", systemImage: "checkmark", intent: LogSetIntent())
        }
    }
}

private struct ActionButton<Intent: AppIntent>: View {
    let title: LocalizedStringKey
    let systemImage: String
    let intent: Intent

    var body: some View {
        Button(intent: intent) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                Text(title)
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.black)
            .padding(.horizontal, 16)
            .frame(height: 38)
            .background(Theme.accent, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct Stepper<Minus: AppIntent, Plus: AppIntent>: View {
    let title: String
    let minus: Minus
    let plus: Plus

    var body: some View {
        HStack(spacing: 0) {
            Button(intent: minus) {
                Image(systemName: "minus")
                    .frame(width: 30, height: 38)
            }
            .buttonStyle(.plain)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.secondaryText)
                .fixedSize()
            Button(intent: plus) {
                Image(systemName: "plus")
                    .frame(width: 30, height: 38)
            }
            .buttonStyle(.plain)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.white)
        .background(Theme.raised, in: Capsule())
    }
}

private struct RestPill: View {
    let rest: RestWindow

    var body: some View {
        Button(intent: SkipRestIntent()) {
            HStack(spacing: 5) {
                Image(systemName: "timer")
                Text(timerInterval: rest.start...rest.end, countsDown: true)
                    .monospacedDigit()
                    .frame(width: 40)
                Image(systemName: "forward.end.fill")
                    .font(.caption2)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.black)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(Theme.accent, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct AllDoneView: View {
    /// False for a workout with no sets, where there is nothing to finish.
    let canFinish: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text(canFinish ? "All planned sets done" : "No sets yet")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(canFinish ? "Open the app to add more" : "Open the app to add exercises")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            if canFinish {
                Spacer(minLength: 4)
                ActionButton(title: "Finish", systemImage: "flag.checkered", intent: FinishWorkoutIntent())
            }
        }
    }
}

/// The lock screen card left behind by a workout finished from the Live Activity.
private struct RecapView: View {
    let state: WorkoutActivityAttributes.ContentState
    let recap: WorkoutActivityAttributes.Recap

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Workout complete")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                    Text(state.workoutName)
                        .font(.headline)
                        .foregroundStyle(.white)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                if recap.records > 0 {
                    Label("\(recap.records) PR\(recap.records == 1 ? "" : "s")", systemImage: "trophy.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                stat("Time", recap.duration)
                stat("Volume", recap.volume)
                stat("Sets", "\(state.doneSets)")
            }
        }
    }

    private func stat(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
