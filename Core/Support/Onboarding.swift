import Foundation

enum OnboardingStatus: String {
    /// A new user who has not finished or skipped setup yet; setup shows at every launch.
    case pending
    /// Finished, skipped, or a user who had data before setup existed. Never shown again by itself.
    case completed
}

/// Decides at launch whether the first-run setup shows, and remembers the answer.
final class OnboardingStore {
    private let defaults: UserDefaults
    /// Mirrors completion to iCloud key-value storage, so a second device of the same person skips
    /// setup; nil keeps it on this device only.
    private let cloud: NSUbiquitousKeyValueStore?
    private static let statusKey = "onboardingStatus"
    private static let cloudCompletedKey = "didCompleteOnboarding"

    init(defaults: UserDefaults = .standard, cloud: NSUbiquitousKeyValueStore? = .default) {
        self.defaults = defaults
        self.cloud = cloud
    }

    var status: OnboardingStatus? {
        defaults.string(forKey: Self.statusKey).flatMap(OnboardingStatus.init(rawValue:))
    }

    /// What is known at launch, read before the library is seeded.
    struct LaunchFacts {
        /// The store held exercises, programs or workouts before this launch: someone who used the
        /// app before setup existed.
        var storeHadData = false
        /// Another device already seeded the library through iCloud: a returning user on a new device.
        var librarySeededOnAnotherDevice = false
        /// Any workout, logged here or arrived from iCloud.
        var hasWorkouts = false
    }

    /// The pure rule behind `resolve(_:)`. Existing users with data never see setup; a new user
    /// keeps seeing it until they finish or skip it, even if the app is closed halfway.
    static func status(stored: OnboardingStatus?, completedOnAnotherDevice: Bool, facts: LaunchFacts) -> OnboardingStatus {
        if stored == .completed || completedOnAnotherDevice || facts.hasWorkouts { return .completed }
        if stored == .pending { return .pending }
        if facts.storeHadData || facts.librarySeededOnAnotherDevice { return .completed }
        return .pending
    }

    /// Works out and stores the status for this launch. Returns true when setup should show.
    @discardableResult
    func resolve(_ facts: LaunchFacts) -> Bool {
        let completedElsewhere = cloud?.bool(forKey: Self.cloudCompletedKey) ?? false
        let status = Self.status(stored: status, completedOnAnotherDevice: completedElsewhere, facts: facts)
        defaults.set(status.rawValue, forKey: Self.statusKey)
        return status == .pending
    }

    func markCompleted() {
        defaults.set(OnboardingStatus.completed.rawValue, forKey: Self.statusKey)
        cloud?.set(true, forKey: Self.cloudCompletedKey)
    }

    /// Debug builds: `-onboarding` shows setup at the next resolve.
    func reset() {
        defaults.set(OnboardingStatus.pending.rawValue, forKey: Self.statusKey)
        cloud?.removeObject(forKey: Self.cloudCompletedKey)
    }
}
