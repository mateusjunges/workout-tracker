import AppIntents
import Foundation

enum WorkoutLiveAction {
    case logSet
    case adjustReps(Int)
    case adjustWeight(Int)
    case skipRest
    case finishWorkout
}

/// Live Activity intents run in the app's process. The app registers the handler at launch;
/// the widget extension only needs the intent types to build its buttons.
@MainActor
enum LiveActivityBridge {
    static var handler: ((WorkoutLiveAction) -> Void)?

    static func perform(_ action: WorkoutLiveAction) {
        handler?(action)
    }
}

struct LogSetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Log set"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await LiveActivityBridge.perform(.logSet)
        return .result()
    }
}

struct AdjustRepsIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Adjust reps"
    static let isDiscoverable = false

    @Parameter(title: "Change")
    var delta: Int

    init() {}

    init(delta: Int) {
        self.delta = delta
    }

    func perform() async throws -> some IntentResult {
        await LiveActivityBridge.perform(.adjustReps(delta))
        return .result()
    }
}

struct AdjustWeightIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Adjust weight"
    static let isDiscoverable = false

    /// Number of weight wheel steps to move, negative to decrease.
    @Parameter(title: "Steps")
    var steps: Int

    init() {}

    init(steps: Int) {
        self.steps = steps
    }

    func perform() async throws -> some IntentResult {
        await LiveActivityBridge.perform(.adjustWeight(steps))
        return .result()
    }
}

struct SkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip rest"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await LiveActivityBridge.perform(.skipRest)
        return .result()
    }
}

struct FinishWorkoutIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Finish workout"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await LiveActivityBridge.perform(.finishWorkout)
        return .result()
    }
}
