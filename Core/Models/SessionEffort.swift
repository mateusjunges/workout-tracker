import Foundation

/// Session RPE: one rating of how hard a whole workout felt, on Foster's 0 to 10 CR-10 scale.
/// Multiplied by the workout's minutes it gives the session load, in arbitrary units, which summed
/// per week follows how much training someone is doing better than volume does across phases with
/// different sets and reps.
enum SessionEffort {
    static let range = 0...10

    /// The scale's verbal anchors. Foster's scale leaves 6, 8 and 9 without a word of their own;
    /// they sit between the anchors around them.
    static func label(for effort: Int) -> String {
        switch effort {
        case ...0: "Rest"
        case 1: "Very, very easy"
        case 2: "Easy"
        case 3: "Moderate"
        case 4: "Somewhat hard"
        case 5: "Hard"
        case 6: "Hard to very hard"
        case 7: "Very hard"
        case 8, 9: "Very hard to maximal"
        default: "Maximal"
        }
    }

    /// Effort times minutes, rounded to whole minutes and at least one.
    static func load(effort: Int, duration: TimeInterval) -> Int {
        let minutes = max(Int((duration / 60).rounded()), 1)
        return min(max(effort, range.lowerBound), range.upperBound) * minutes
    }
}

/// Optional context picked with a rating: a few of the wellness items coaches ask about (sleep,
/// energy, soreness) and the session feedback lifters give each other (strength, pump, joints).
enum SessionFeeling: String, CaseIterable, Identifiable, Codable {
    case strong, pump, lowEnergy, poorSleep, sore, jointPain

    var id: String { rawValue }

    var title: String {
        switch self {
        case .strong: "Felt strong"
        case .pump: "Good pump"
        case .lowEnergy: "Low energy"
        case .poorSleep: "Slept badly"
        case .sore: "Sore"
        case .jointPain: "Joint pain"
        }
    }
}

extension Workout {
    var isRated: Bool { effort != nil }

    /// Sets or clears the rating, stamping when it changed.
    func rate(_ effort: Int?) {
        let clamped = effort.map { min(max($0, SessionEffort.range.lowerBound), SessionEffort.range.upperBound) }
        guard clamped != self.effort else { return }
        self.effort = clamped
        effortRatedAt = clamped == nil ? nil : .now
    }

    /// Effort times minutes, or nil for a workout that was not rated or is still running.
    var sessionLoad: Int? {
        guard let effort, finishedAt != nil else { return nil }
        return SessionEffort.load(effort: effort, duration: duration)
    }

    /// The picked feelings in the scale's order. Values from a newer version are kept in storage
    /// but not shown.
    var feelings: [SessionFeeling] {
        get {
            let raw = Set(feelingsRaw.split(separator: ",").map(String.init))
            return SessionFeeling.allCases.filter { raw.contains($0.rawValue) }
        }
        set {
            let known = Set(SessionFeeling.allCases.map(\.rawValue))
            let unknown = feelingsRaw.split(separator: ",").map(String.init).filter { !known.contains($0) }
            let picked = SessionFeeling.allCases.filter(newValue.contains).map(\.rawValue)
            let raw = (picked + unknown).joined(separator: ",")
            if raw != feelingsRaw { feelingsRaw = raw }
        }
    }

    /// Stores a note, keeping nil for an empty one.
    func setNote(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = trimmed.isEmpty ? nil : text
        if value != note { note = value }
    }
}

/// Session load added up per calendar week.
struct TrainingLoad {
    struct Week: Identifiable, Equatable {
        let start: Date
        /// The summed load of the rated sessions.
        let load: Int
        let sessions: Int
        let ratedSessions: Int
        /// The mean effort of the rated sessions, or nil without any.
        let averageEffort: Double?
        var id: Date { start }
    }

    /// The last `count` weeks up to the one containing `now`, oldest first. Weeks without any
    /// workout are included with no load.
    let weeks: [Week]
    /// Finished workouts from the last four weeks, this one included, newest first.
    let recentSessions: [Workout]

    init(_ workouts: [Workout], weeks count: Int, now: Date = .now, calendar: Calendar = .current) {
        guard count > 0, let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start else {
            weeks = []
            recentSessions = []
            return
        }
        let finished = workouts.filter { $0.finishedAt != nil }
        weeks = (0..<count).reversed().compactMap { offset in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -offset, to: thisWeek),
                  let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) else { return nil }
            let inWeek = finished.filter { $0.startedAt >= start && $0.startedAt < end }
            let loads = inWeek.compactMap(\.sessionLoad)
            let efforts = inWeek.compactMap(\.effort)
            return Week(
                start: start,
                load: loads.reduce(0, +),
                sessions: inWeek.count,
                ratedSessions: loads.count,
                averageEffort: efforts.isEmpty ? nil : Double(efforts.reduce(0, +)) / Double(efforts.count)
            )
        }
        let recentStart = calendar.date(byAdding: .weekOfYear, value: -3, to: thisWeek) ?? thisWeek
        recentSessions = finished
            .filter { $0.startedAt >= recentStart && $0.startedAt <= now }
            .sorted { $0.startedAt > $1.startedAt }
    }

    /// The mean effort of the rated sessions of the last four weeks.
    var recentAverageEffort: Double? {
        let efforts = recentSessions.compactMap(\.effort)
        guard !efforts.isEmpty else { return nil }
        return Double(efforts.reduce(0, +)) / Double(efforts.count)
    }

    var current: Week? { weeks.last }

    /// The mean weekly load of the four weeks before the current one. A week with workouts but no
    /// rating says nothing about its load and is left out; a week without workouts counts as none.
    /// Nil until at least one of those weeks has a rating.
    var recentAverage: Int? {
        let previous = weeks.dropLast().suffix(4).filter { $0.sessions == 0 || $0.ratedSessions > 0 }
        guard previous.contains(where: { $0.ratedSessions > 0 }) else { return nil }
        return Int((Double(previous.map(\.load).reduce(0, +)) / Double(previous.count)).rounded())
    }
}
