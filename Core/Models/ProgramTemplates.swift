import Foundation

/// Ready made weekly splits offered when setting up the app. Every exercise is one of the built-in
/// exercises in `SeedData.exercises`, so a template never needs exercises the library lacks.
enum ProgramTemplate: String, CaseIterable, Identifiable, Codable {
    case fullBody, upperLower, pushPullLegs, pushPullLegsUpperLower, oneMusclePerDay

    var id: String { rawValue }

    struct Day: Equatable {
        var name: String
        var exercises: [String]
        /// Exercises performed back to back as a biset.
        var biset: [String] = []
    }

    static let dayCounts = 2...6

    /// The templates offered for a number of training days a week, best fit first.
    static func options(forDaysPerWeek days: Int) -> [ProgramTemplate] {
        switch days {
        case ...2: [.fullBody, .upperLower]
        case 3: [.fullBody, .pushPullLegs]
        case 4: [.upperLower, .oneMusclePerDay]
        case 5: [.oneMusclePerDay, .pushPullLegsUpperLower]
        default: [.pushPullLegs, .upperLower]
        }
    }

    var title: String {
        switch self {
        case .fullBody: String(localized: "Full body", bundle: .app, locale: .app)
        case .upperLower: String(localized: "Upper / Lower", bundle: .app, locale: .app)
        case .pushPullLegs: String(localized: "Push / Pull / Legs", bundle: .app, locale: .app)
        case .pushPullLegsUpperLower: String(localized: "Push / Pull / Legs + Upper / Lower", bundle: .app, locale: .app)
        case .oneMusclePerDay: String(localized: "One muscle group a day", bundle: .app, locale: .app)
        }
    }

    var summary: String {
        switch self {
        case .fullBody: String(localized: "Every muscle each session. Great with fewer days.", bundle: .app, locale: .app)
        case .upperLower: String(localized: "Alternate upper and lower body days.", bundle: .app, locale: .app)
        case .pushPullLegs: String(localized: "Pressing, pulling and leg days in rotation.", bundle: .app, locale: .app)
        case .pushPullLegsUpperLower: String(localized: "Three focused days, then upper and lower.", bundle: .app, locale: .app)
        case .oneMusclePerDay: String(localized: "A classic split with one focus per day.", bundle: .app, locale: .app)
        }
    }

    /// The days of the template for a number of training days a week, in order.
    func days(forDaysPerWeek count: Int) -> [Day] {
        let D = Self.self
        switch self {
        case .fullBody:
            return count <= 2 ? [D.fullBodyA, D.fullBodyB] : [D.fullBodyA, D.fullBodyB, D.fullBodyC]
        case .upperLower:
            switch count {
            case ...3: return [D.named(D.upperA, "Upper"), D.named(D.lowerA, "Lower")]
            case 4, 5: return [D.upperA, D.lowerA, D.upperB, D.lowerB]
            default: return [D.upperA, D.lowerA, D.upperB, D.lowerB, D.upperC, D.lowerC]
            }
        case .pushPullLegs:
            let named = [D.named(D.pushA, "Push"), D.named(D.pullA, "Pull"), D.named(D.legsA, "Legs")]
            return count < 6 ? named : [D.pushA, D.pullA, D.legsA, D.pushB, D.pullB, D.legsB]
        case .pushPullLegsUpperLower:
            return [D.named(D.pushA, "Push"), D.named(D.pullA, "Pull"), D.named(D.legsA, "Legs"), D.named(D.upperB, "Upper"), D.named(D.lowerB, "Lower")]
        case .oneMusclePerDay:
            let split = SeedData.routines.map { name, exercises in
                Day(name: name, exercises: exercises, biset: SeedData.bisets[name] ?? [])
            }
            return count <= 4 ? Array(split.prefix(3)) + [D.shouldersAndArms] : split
        }
    }

    private static func named(_ day: Day, _ name: String) -> Day {
        var day = day
        day.name = name
        return day
    }

    // MARK: Days

    private static let fullBodyA = Day(name: "Full body A", exercises: ["Squat", "Bench Press", "Barbell Row", "Lateral Raise", "Hammer Curl"])
    private static let fullBodyB = Day(name: "Full body B", exercises: ["Romanian Deadlift", "Overhead Press", "Lat Pulldown", "Leg Curl", "Triceps Pushdown"])
    private static let fullBodyC = Day(name: "Full body C", exercises: ["Leg Press", "Incline Dumbbell Press", "Seated Cable Row", "Face Pull", "Cable Crunch"])

    private static let upperA = Day(
        name: "Upper A",
        exercises: ["Bench Press", "Barbell Row", "Overhead Press", "Lat Pulldown", "Barbell Curl", "Triceps Pushdown"],
        biset: ["Barbell Curl", "Triceps Pushdown"]
    )
    private static let lowerA = Day(name: "Lower A", exercises: ["Squat", "Romanian Deadlift", "Leg Press", "Leg Curl", "Calf Raise"])
    private static let upperB = Day(
        name: "Upper B",
        exercises: ["Incline Dumbbell Press", "Pull-up", "Seated Cable Row", "Dumbbell Shoulder Press", "Lateral Raise", "Hammer Curl"]
    )
    private static let lowerB = Day(name: "Lower B", exercises: ["Deadlift", "Hack Squat", "Bulgarian Split Squat", "Leg Curl", "Calf Raise"])
    private static let upperC = Day(
        name: "Upper C",
        exercises: ["Dumbbell Bench Press", "T-Bar Row", "Machine Shoulder Press", "Chin-up", "Cable Lateral Raise", "Skull Crusher"]
    )
    private static let lowerC = Day(name: "Lower C", exercises: ["Front Squat", "Hip Thrust", "Walking Lunge", "Leg Extension", "Cable Crunch"])

    private static let pushA = Day(
        name: "Push A",
        exercises: ["Bench Press", "Overhead Press", "Incline Dumbbell Press", "Lateral Raise", "Triceps Pushdown"]
    )
    private static let pullA = Day(name: "Pull A", exercises: ["Pull-up", "Barbell Row", "Seated Cable Row", "Face Pull", "Barbell Curl"])
    private static let legsA = Day(name: "Legs A", exercises: ["Squat", "Romanian Deadlift", "Leg Press", "Leg Curl", "Calf Raise"])
    private static let pushB = Day(
        name: "Push B",
        exercises: ["Incline Bench Press", "Dumbbell Shoulder Press", "Machine Chest Press", "Cable Lateral Raise", "Overhead Triceps Extension"]
    )
    private static let pullB = Day(name: "Pull B", exercises: ["Deadlift", "Lat Pulldown", "Dumbbell Row", "Rear Delt Fly", "Hammer Curl"])
    private static let legsB = Day(name: "Legs B", exercises: ["Hack Squat", "Hip Thrust", "Bulgarian Split Squat", "Leg Extension", "Calf Raise"])

    private static let shouldersAndArms = Day(
        name: "Shoulders & Arms",
        exercises: ["Overhead Press", "Lateral Raise", "Rear Delt Fly", "Barbell Curl", "Triceps Pushdown"],
        biset: ["Barbell Curl", "Triceps Pushdown"]
    )
}
