import Charts
import SwiftData
import SwiftUI

/// Session load per week and effort per session, with the recent workouts to rate or edit.
struct TrainingLoadView: View {
    @Query(filter: #Predicate<Workout> { $0.finishedAt != nil }, sort: \Workout.startedAt, order: .reverse)
    private var workouts: [Workout]

    @State private var ratingWorkout: Workout?

    static let weekCount = 12

    var body: some View {
        let load = TrainingLoad(workouts, weeks: Self.weekCount)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    stat("This week", (load.current?.load ?? 0).formatted(.number.locale(.app)))
                    stat("Weekly avg", load.recentAverage?.formatted(.number.locale(.app)) ?? "–")
                    stat("Avg effort", load.recentAverageEffort.map { $0.formatted(.number.precision(.fractionLength(1)).locale(.app)) } ?? "–")
                }
                .padding(20)
                .card(radius: 24)

                if load.weeks.contains(where: { $0.ratedSessions > 0 }) {
                    weeklyCard(load)
                    effortCard(load)
                } else {
                    emptyCard
                }

                sessionsCard(load.recentSessions)

                Text("Load is effort times minutes, a sports science measure called session RPE. Unlike volume, it compares across phases with different sets and reps. Rate the whole workout rather than the last set.")
                    .font(.footnote)
                    .foregroundStyle(Theme.tertiaryText)
                    .padding(.horizontal, 4)
            }
            .frame(maxWidth: 700, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background)
        .navigationTitle("Training load")
        .sheet(item: $ratingWorkout) { workout in
            EffortSheet(workout: workout)
        }
    }

    private func stat(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            // Wraps rather than truncating "Média semanal" in a third of a small iPhone.
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            Text(value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    private func weeklyCard(_ load: TrainingLoad) -> some View {
        let current = load.current
        return VStack(alignment: .leading, spacing: 14) {
            Text("Weekly load")
                .font(.headline)
            Chart {
                ForEach(load.weeks) { week in
                    BarMark(
                        x: .value("Week", week.start, unit: .weekOfYear),
                        y: .value("Load", week.load)
                    )
                    .foregroundStyle(week.id == current?.id ? Theme.accent : Theme.accentMuted.opacity(0.45))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                if let average = load.recentAverage {
                    RuleMark(y: .value("4-week average", average))
                        .foregroundStyle(Theme.secondaryText)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .weekOfYear, count: 3)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine().foregroundStyle(Theme.separator)
                    AxisValueLabel()
                }
            }
            .frame(height: 170)
            .accessibilityLabel("Weekly load for the last \(Self.weekCount) weeks")

            Text(caption(for: current, hasAverage: load.recentAverage != nil))
                .font(.caption)
                .foregroundStyle(Theme.tertiaryText)
        }
        .padding(20)
        .card(radius: 24)
    }

    private func caption(for week: TrainingLoad.Week?, hasAverage: Bool) -> String {
        var parts = [String(localized: "Effort × minutes, added up per week.", bundle: .app, locale: .app)]
        if hasAverage { parts.append(String(localized: "The dashed line is the 4-week average.", bundle: .app, locale: .app)) }
        if let week, week.ratedSessions < week.sessions {
            parts.append(String(localized: "\(week.ratedSessions) of \(counted(week.sessions, .workouts)) this week rated.", bundle: .app, locale: .app))
        }
        return parts.joined(separator: " ")
    }

    /// Each rated workout as a dot, with a line through the mean effort of each week.
    private func effortCard(_ load: TrainingLoad) -> some View {
        let start = load.weeks.first?.start ?? .now
        let end = load.current.flatMap { Calendar.current.date(byAdding: .weekOfYear, value: 1, to: $0.start) } ?? .now
        let rated = workouts.filter { $0.isRated && $0.startedAt >= start }
        // Plotted mid-week, so the line sits among the week's dots.
        let averages = load.weeks.compactMap { week in
            week.averageEffort.map { (date: week.start.addingTimeInterval(3.5 * 86_400), effort: $0) }
        }
        return VStack(alignment: .leading, spacing: 14) {
            Text("Effort per workout")
                .font(.headline)
            Chart {
                ForEach(rated) { workout in
                    PointMark(
                        x: .value("Date", workout.startedAt),
                        y: .value("Effort", workout.effort ?? 0)
                    )
                    .foregroundStyle(Theme.accentMuted.opacity(0.5))
                    .symbolSize(24)
                }
                ForEach(averages, id: \.date) { week in
                    LineMark(
                        x: .value("Week", week.date),
                        y: .value("Weekly mean", week.effort)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(Theme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                }
            }
            .chartXScale(domain: start...end)
            .chartYScale(domain: 0...10)
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 5, 10]) { _ in
                    AxisGridLine().foregroundStyle(Theme.separator)
                    AxisValueLabel()
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .weekOfYear, count: 3)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                }
            }
            .frame(height: 150)
            .accessibilityLabel("Effort of each rated workout")

            Text("Dots are workouts, the line is each week's mean.")
                .font(.caption)
                .foregroundStyle(Theme.tertiaryText)
        }
        .padding(20)
        .card(radius: 24)
    }

    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "gauge.with.dots.needle.50percent")
                .font(.title)
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text("No ratings yet")
                .font(.headline)
            Text("After a workout, rate how hard it was from 0 to 10. Effort times minutes is the workout's load, and this page adds it up per week.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 24)
    }

    private func sessionsCard(_ sessions: [Workout]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Last 4 weeks")
                .font(.headline)
                .padding(.bottom, 10)
            if sessions.isEmpty {
                Divider().overlay(Theme.separator)
                Text("No workouts in the last 4 weeks.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.vertical, 12)
            }
            ForEach(sessions) { workout in
                Divider().overlay(Theme.separator)
                Button {
                    ratingWorkout = workout
                } label: {
                    SessionLoadRow(workout: workout)
                        .padding(.vertical, 11)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 24)
    }
}

private struct SessionLoadRow: View {
    let workout: Workout

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.displayName)
                    .lineLimit(1)
                Text("\(workout.startedAt, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated)) · \(workout.durationText)")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer(minLength: 8)
            if let effort = workout.effort {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Effort \(effort)")
                        .fontWeight(.semibold)
                    if let load = workout.sessionLoad {
                        Text("\(load, format: .number) load")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                .monospacedDigit()
            } else {
                Text("Rate")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(workout.isRated ? Text("Edits the rating") : Text("Rates the workout"))
    }
}

/// The training load entry on the Progress list: this week's load beside the last weeks' bars.
struct TrainingLoadRow: View {
    @Query(filter: #Predicate<Workout> { $0.finishedAt != nil }, sort: \Workout.startedAt)
    private var workouts: [Workout]

    var body: some View {
        let load = TrainingLoad(workouts, weeks: 8)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Training load")
                    .font(.body.weight(.semibold))
                Text(subtitle(load))
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer(minLength: 8)
            sparkline(load.weeks)
        }
        .padding(.vertical, 4)
    }

    private func subtitle(_ load: TrainingLoad) -> String {
        guard load.weeks.contains(where: { $0.ratedSessions > 0 }) else {
            return String(localized: "Rate workouts to see it", bundle: .app, locale: .app)
        }
        let current = (load.current?.load ?? 0).formatted(.number.locale(.app))
        return String(localized: "\(current) this week", bundle: .app, locale: .app, comment: "Training load of the current week, such as 1,240 this week")
    }

    private func sparkline(_ weeks: [TrainingLoad.Week]) -> some View {
        let highest = max(weeks.map(\.load).max() ?? 0, 1)
        return HStack(alignment: .bottom, spacing: 3) {
            ForEach(weeks) { week in
                RoundedRectangle(cornerRadius: 2)
                    .fill(week.id == weeks.last?.id ? Theme.accent : Theme.accentMuted.opacity(0.45))
                    .frame(width: 6, height: max(3, 28 * CGFloat(week.load) / CGFloat(highest)))
            }
        }
        .frame(height: 28, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
