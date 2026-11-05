import Foundation
import HealthKit
import Observation

/// Runs a HealthKit strength training session while a workout is in progress on the watch. The
/// session keeps the app on screen during the workout, reads heart rate and active energy, and saves
/// the workout to Health when it is finished. Without Health access, training works the same.
@MainActor
@Observable
final class WorkoutHealth: NSObject {
    private(set) var heartRate: Double?
    private(set) var activeEnergy: Double = 0
    private(set) var isRunning = false

    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?
    @ObservationIgnored private var isStarting = false

    /// Starts a session for a workout that began at `date`, which can be in the past when the
    /// workout was started on the iPhone or before the app was relaunched.
    func start(at date: Date) async {
        if AppServices.isDemo {
            // Sample readings instead of the Health permission prompt, for screenshots.
            isRunning = true
            heartRate = 128
            activeEnergy = 214
            return
        }
        guard HKHealthStore.isHealthDataAvailable(), session == nil, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }

        let share: Set<HKSampleType> = [
            HKObjectType.workoutType(),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.heartRate),
        ]
        let read: Set<HKObjectType> = [
            HKQuantityType(.heartRate),
            HKQuantityType(.activeEnergyBurned),
        ]
        do {
            try await store.requestAuthorization(toShare: share, read: read)
        } catch {
            return
        }
        // The workout ended while the permission prompt was up.
        guard !Task.isCancelled else { return }

        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        do {
            let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: configuration)
            builder.delegate = self
            self.session = session
            self.builder = builder

            let start = min(date, .now)
            session.startActivity(with: start)
            try await builder.beginCollection(at: start)
            isRunning = true
        } catch {
            reset()
        }
    }

    /// Ends the session and saves the workout to Health as finished at `date`, which is in the past
    /// when the workout was finished on the iPhone and only just synced here.
    func finish(at date: Date) async {
        guard let session, let builder else { return }
        reset()
        session.end()
        do {
            try await builder.endCollection(at: min(date, .now))
            _ = try await builder.finishWorkout()
        } catch {
            builder.discardWorkout()
        }
    }

    /// Ends the session without saving anything to Health.
    func discard() {
        session?.end()
        builder?.discardWorkout()
        reset()
    }

    private func reset() {
        session = nil
        builder = nil
        isRunning = false
        heartRate = nil
        activeEnergy = 0
    }

    fileprivate func update(heartRate: Double?, activeEnergy: Double?) {
        if let heartRate { self.heartRate = heartRate }
        if let activeEnergy { self.activeEnergy = activeEnergy }
    }
}

extension WorkoutHealth: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let bpm = workoutBuilder.statistics(for: HKQuantityType(.heartRate))?
            .mostRecentQuantity()?
            .doubleValue(for: .count().unitDivided(by: .minute()))
        let energy = workoutBuilder.statistics(for: HKQuantityType(.activeEnergyBurned))?
            .sumQuantity()?
            .doubleValue(for: .kilocalorie())
        Task { @MainActor in
            self.update(heartRate: bpm, activeEnergy: energy)
        }
    }
}
