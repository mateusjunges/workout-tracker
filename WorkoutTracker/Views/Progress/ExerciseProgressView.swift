import Charts
import SwiftUI

struct ExerciseProgressView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let exercise: Exercise

    @Environment(AppSettings.self) private var settings
    @State private var metric: Metric
    @State private var range: TimeRange = .threeMonths
    @State private var selectedDate: Date?

    enum Metric: String, CaseIterable, Identifiable {
        case e1RM = "e1RM", weight = "Weight", volume = "Volume", reps = "Reps"
        var id: String { rawValue }

        var title: String {
            switch self {
            case .e1RM: String(localized: "e1RM", bundle: .app, locale: .app, comment: "Chart metric: estimated one rep max")
            case .weight: String(localized: "Weight", bundle: .app, locale: .app, comment: "Chart metric: heaviest weight lifted")
            case .volume: String(localized: "Volume", bundle: .app, locale: .app, comment: "Chart metric: weight times reps")
            case .reps: String(localized: "Reps", bundle: .app, locale: .app, comment: "Chart metric: most reps")
            }
        }
    }

    enum TimeRange: String, CaseIterable, Identifiable {
        case month = "1M", threeMonths = "3M", sixMonths = "6M", year = "1Y", all = "All"
        var id: String { rawValue }

        var title: String {
            switch self {
            case .month: String(localized: "1M", bundle: .app, locale: .app, comment: "Chart range: one month")
            case .threeMonths: String(localized: "3M", bundle: .app, locale: .app, comment: "Chart range: three months")
            case .sixMonths: String(localized: "6M", bundle: .app, locale: .app, comment: "Chart range: six months")
            case .year: String(localized: "1Y", bundle: .app, locale: .app, comment: "Chart range: one year")
            case .all: String(localized: "All (time range)", defaultValue: "All", bundle: .app, locale: .app, comment: "Chart range: all time")
            }
        }

        var start: Date? {
            let calendar = Calendar.current
            switch self {
            case .month: return calendar.date(byAdding: .month, value: -1, to: .now)
            case .threeMonths: return calendar.date(byAdding: .month, value: -3, to: .now)
            case .sixMonths: return calendar.date(byAdding: .month, value: -6, to: .now)
            case .year: return calendar.date(byAdding: .year, value: -1, to: .now)
            case .all: return nil
            }
        }
    }

    init(exercise: Exercise) {
        self.exercise = exercise
        _metric = State(initialValue: exercise.isWeighted ? .e1RM : .reps)
    }

    private var allSessions: [ExerciseSession] { exercise.sessions }

    private var sessions: [ExerciseSession] {
        guard let start = range.start else { return allSessions }
        return allSessions.filter { $0.date >= start }
    }

    private func value(for session: ExerciseSession) -> Double {
        switch metric {
        case .e1RM: return (settings.display(session.bestE1RM) * 10).rounded() / 10
        case .weight: return settings.display(session.topWeightKg)
        case .volume: return settings.display(session.volumeKg)
        case .reps: return Double(session.maxReps)
        }
    }

    private func label(for value: Double) -> String {
        metric == .reps
            ? String(localized: "\(Int(value)) reps", bundle: .app, locale: .app)
            : "\(settings.number(value)) \(settings.unit.rawValue)"
    }

    private var selectedSession: ExerciseSession? {
        guard let selectedDate else { return nil }
        return sessions.min { abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate)) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                chartCard

                LazyVGrid(columns: StatTile.columns(2, for: typeSize), spacing: 12) {
                    if exercise.isWeighted {
                        StatTile(title: "Best e1RM", value: settings.estimate(allSessions.map(\.bestE1RM).max() ?? 0))
                        StatTile(title: "Heaviest", value: settings.weight(allSessions.map(\.topWeightKg).max() ?? 0))
                    }
                    StatTile(title: "Most reps", value: "\(allSessions.map(\.maxReps).max() ?? 0)")
                    StatTile(title: "Sessions", value: "\(allSessions.count)")
                }

                Text("History")
                    .font(.title3.bold())
                    .padding(.top, 8)

                if allSessions.isEmpty {
                    Text("No sessions logged yet.")
                        .foregroundStyle(Theme.secondaryText)
                }

                ForEach(allSessions.reversed()) { session in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(session.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).year())
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            if exercise.isWeighted {
                                Text("e1RM \(settings.estimate(session.bestE1RM))")
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(Theme.accentMuted)
                            }
                        }
                        Text(session.sets.map { settings.setText(weightKg: $0.weightKg, reps: $0.reps, equipment: exercise.equipment) }.joined(separator: "\n"))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(Theme.secondaryText)
                            .lineSpacing(3)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(radius: 22)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationTitle(exercise.displayName)
        .navigationBarTitleDisplayMode(.large)
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("Metric", selection: $metric) {
                ForEach(Metric.allCases) { Text(verbatim: $0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            headline

            if sessions.isEmpty {
                Text("No sessions in this period.")
                    .foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                chart
            }

            Picker("Range", selection: $range) {
                ForEach(TimeRange.allCases) { Text(verbatim: $0.title).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        .padding(20)
        .card(radius: 24)
    }

    @ViewBuilder
    private var headline: some View {
        if let session = selectedSession ?? sessions.last {
            VStack(alignment: .leading, spacing: 2) {
                Text(label(for: value(for: session)))
                    .font(.system(size: 34, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                HStack(spacing: 6) {
                    Text(session.date, format: .dateTime.day().month(.abbreviated).year())
                    if selectedSession == nil, let change {
                        Text(change)
                            .foregroundStyle(change.hasPrefix("-") ? .red : Theme.accent)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            }
        }
    }

    /// Change from the first to the last session in the selected range.
    private var change: String? {
        guard let first = sessions.first, let last = sessions.last, sessions.count > 1 else { return nil }
        let delta = value(for: last) - value(for: first)
        let sign = delta >= 0 ? "+" : "-"
        let magnitude = metric == .reps ? "\(Int(abs(delta)))" : settings.number(abs(delta))
        if range == .all {
            return String(localized: "\(sign)\(magnitude) in total", bundle: .app, locale: .app, comment: "Change over the whole history, such as +12.5 in total")
        }
        return String(localized: "\(sign)\(magnitude) in \(range.title)", bundle: .app, locale: .app, comment: "Change over a chart range, such as +12.5 in 3M")
    }

    /// Phases in the order they first appear, each with its own color.
    private var phaseNames: [String] {
        var names: [String] = []
        for session in allSessions where !names.contains(session.phaseName) {
            names.append(session.phaseName)
        }
        return names
    }

    private var phaseColors: [Color] {
        let palette: [Color] = [Theme.accent, Color(red: 0.42, green: 0.72, blue: 1.0), Color(red: 1.0, green: 0.62, blue: 0.35), .pink, .purple]
        return phaseNames.indices.map { palette[$0 % palette.count] }
    }

    private var chart: some View {
        let values = sessions.map(value(for:))
        let lower = (values.min() ?? 0) * 0.9
        let upper = (values.max() ?? 1) * 1.05

        return Chart {
            ForEach(sessions) { session in
                LineMark(
                    x: .value("Date", session.date),
                    y: .value(metric.title, value(for: session))
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(Theme.accent)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))

                AreaMark(
                    x: .value("Date", session.date),
                    yStart: .value("Base", lower),
                    yEnd: .value(metric.title, value(for: session))
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.25), .clear], startPoint: .top, endPoint: .bottom))

                PointMark(
                    x: .value("Date", session.date),
                    y: .value(metric.title, value(for: session))
                )
                .foregroundStyle(by: .value("Phase", session.phaseName))
                .symbolSize(session.id == selectedSession?.id ? 120 : 40)
            }

            if let selectedSession {
                RuleMark(x: .value("Selected", selectedSession.date))
                    .foregroundStyle(Theme.secondaryText.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
        }
        .chartYScale(domain: lower...max(upper, lower + 1))
        .chartForegroundStyleScale(domain: phaseNames, range: phaseColors)
        .chartLegend(phaseNames.count > 1 ? .visible : .hidden)
        .chartXSelection(value: $selectedDate)
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisGridLine().foregroundStyle(Theme.separator)
                AxisValueLabel()
            }
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .frame(height: 220)
    }
}
