#if os(iOS)
import ActivityKit
#endif
import Foundation
import Observation
import SwiftData

/// Owns the flow of the active workout: which set comes next, logging sets and the rest that follows,
/// and on iPhone keeping the Live Activity in sync. Used by the workout screens on iPhone and Apple
/// Watch and by Live Activity buttons.
@MainActor
@Observable
final class WorkoutSession {
    let container: ModelContainer
    let settings: AppSettings
    let restTimer: RestTimer

    /// Exercise currently shown on the workout screen. Tracked by `uuid`, which unlike SwiftData's
    /// identifier does not change when a newly added exercise is saved for the first time.
    var selectedEntryID: UUID?

    #if os(iOS)
    /// A workout that just finished, waiting for the summary screen. It stays set when the workout
    /// is finished from the lock screen, so the summary is there when the app opens.
    var finishedWorkout: Workout?

    @ObservationIgnored private var activity: Activity<WorkoutActivityAttributes>?
    @ObservationIgnored private var lastState: WorkoutActivityAttributes.ContentState?
    /// The Live Activity left on the lock screen with the recap of a finished workout.
    @ObservationIgnored private var closingActivityID: String?
    #endif

    init(container: ModelContainer, settings: AppSettings, restTimer: RestTimer) {
        self.container = container
        self.settings = settings
        self.restTimer = restTimer
        #if os(iOS)
        activity = Activity<WorkoutActivityAttributes>.activities.first
        #endif
    }

    private var context: ModelContext { container.mainContext }

    func activeWorkout() -> Workout? {
        var descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.finishedAt == nil },
            sortBy: [SortDescriptor(\.startedAt)]
        )
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    /// Clears what a workout leaves running once it stops being active, on this device or another.
    func workoutEnded() {
        restTimer.skip()
        selectedEntryID = nil
        #if os(iOS)
        refreshLiveActivity()
        #endif
    }

    func selectedEntry(in workout: Workout) -> WorkoutEntry? {
        let entries = workout.sortedEntries
        return entries.first { $0.uuid == selectedEntryID } ?? entries.first
    }

    /// The set most likely to be performed next, following the selected exercise and its group.
    func currentSet(in workout: Workout) -> WorkoutSet? {
        let entries = workout.sortedEntries
        guard let entry = selectedEntry(in: workout) else { return nil }
        if let set = entry.sortedSets.first(where: { !$0.isDone }) {
            return set
        }
        let group = SetGroups.group(containing: entry, in: entries)
        if let set = SetGroups.nextSet(in: group) {
            return set
        }
        let runs = SetGroups.runs(entries)
        let lastOrder = group.last?.order ?? entry.order
        let later = runs.filter { ($0.first?.order ?? 0) > lastOrder }
        let earlier = runs.filter { ($0.first?.order ?? 0) < lastOrder }
        for run in later + earlier {
            if let set = SetGroups.nextSet(in: run) { return set }
        }
        return nil
    }

    // MARK: Logging

    func log(_ set: WorkoutSet, weightKg: Double, reps: Int) {
        let oldWeight = set.weightKg
        let wasDone = set.isDone

        if abs(oldWeight - weightKg) > 0.0001 {
            carryForward(from: set, oldWeight: oldWeight, newWeight: weightKg)
        }

        set.weightKg = weightKg
        set.reps = reps
        set.isDone = true
        if set.completedAt == nil { set.completedAt = .now }
        // Save right away so a logged set survives the app being killed and syncs promptly.
        defer { try? context.save() }

        guard !wasDone, let entry = set.entry, let workout = entry.workout else { return }
        let entries = workout.sortedEntries
        let group = SetGroups.group(containing: entry, in: entries)
        let round = entry.sortedSets.firstIndex { $0 === set } ?? 0
        let roundComplete = group.count == 1 || SetGroups.isRoundComplete(round, in: group)

        // In a biset or triset, go straight to the next exercise and only rest once the round is done.
        if group.count > 1, let next = SetGroups.nextSet(in: group), let nextEntry = next.entry {
            selectedEntryID = nextEntry.uuid
        }
        if roundComplete && settings.autoStartRest {
            // In a biset or triset the longest rest of the group applies after the round.
            let seconds = group.map { $0.restSeconds ?? settings.restSeconds }.max() ?? settings.restSeconds
            restTimer.start(seconds: seconds)
        }
    }

    /// Moves a set's reps by `delta`, within 0 to 100.
    func adjustReps(of set: WorkoutSet, by delta: Int) {
        set.reps = min(max(set.reps + delta, 0), 100)
    }

    /// Moves a set's weight along its exercise's weight scale, carrying the change to the later sets
    /// that still had the old weight. A set without a weight moves from where the scale starts, the
    /// bar on a barbell.
    func adjustWeight(of set: WorkoutSet, bySteps steps: Int) {
        let scale = settings.weightScale(for: set.entry?.exercise?.equipment)
        let current = set.weightKg > 0 ? scale.index(nearest: settings.display(set.weightKg)) : scale.index(nearest: scale.start)
        let newWeight = settings.kilograms(fromDisplay: scale.value(at: current + steps))
        carryForward(from: set, oldWeight: set.weightKg, newWeight: newWeight)
        set.weightKg = newWeight
    }

    /// Applies a weight change to the following unlogged sets that still had the old weight.
    private func carryForward(from set: WorkoutSet, oldWeight: Double, newWeight: Double) {
        guard let entry = set.entry else { return }
        for later in entry.sortedSets where later.order > set.order && !later.isDone && abs(later.weightKg - oldWeight) < 0.0001 {
            later.weightKg = newWeight
        }
    }

    #if os(iOS)
    // MARK: Finishing

    func finish(_ workout: Workout) {
        WorkoutBuilder.finish(workout, in: context)
        finishedWorkout = workout
        workoutEnded()
    }

    // MARK: Live Activity actions

    func handle(_ action: WorkoutLiveAction) {
        guard let workout = activeWorkout() else {
            endLiveActivity()
            return
        }
        let set = currentSet(in: workout)

        switch action {
        case .logSet:
            if let set {
                selectedEntryID = set.entry?.uuid
                log(set, weightKg: set.weightKg, reps: set.reps)
            }
        case .adjustReps(let delta):
            if let set { adjustReps(of: set, by: delta) }
        case .adjustWeight(let steps):
            if let set { adjustWeight(of: set, bySteps: steps) }
        case .skipRest:
            restTimer.skip()
        case .finishWorkout:
            // The button shows once every set is logged. A set added on another device since then
            // would be dropped, so the Live Activity moves on to it instead.
            if set == nil && !workout.doneSets.isEmpty {
                closeLiveActivity(recapping: workout)
                finish(workout)
                return
            }
        }

        try? context.save()
        refreshLiveActivity()
    }

    // MARK: Live Activity

    func liveState(for workout: Workout) -> WorkoutActivityAttributes.ContentState {
        let set = currentSet(in: workout)
        let entry = set?.entry
        let exercise = entry?.exercise
        let allSets = workout.allSets

        var detail = ""
        if let set, let entry {
            let position = (entry.sortedSets.firstIndex { $0 === set } ?? 0) + 1
            let group = SetGroups.group(containing: entry, in: workout.sortedEntries)
            let setText = String(localized: "Set \(position) of \(entry.sortedSets.count)", bundle: .app, locale: .app)
            detail = group.count > 1 ? "\(SetGroups.name(forCount: group.count)) · \(setText)" : setText
        }

        let restEnd = restTimer.endDate
        return WorkoutActivityAttributes.ContentState(
            workoutName: workout.displayName,
            exerciseName: exercise?.displayName ?? workout.displayName,
            detail: detail,
            load: set.map { settings.load($0.weightKg, equipment: exercise?.equipment) } ?? "",
            reps: set?.reps ?? 0,
            unit: settings.unit.rawValue,
            plates: exercise?.equipment == .barbell ? set.flatMap { settings.plateText(forKg: $0.weightKg) } : nil,
            restStart: restEnd.map { $0.addingTimeInterval(-restTimer.total) },
            restEnd: restEnd,
            doneSets: allSets.filter(\.isDone).count,
            totalSets: allSets.count,
            allDone: set == nil,
            language: Localization.shared.language
        )
    }

    /// Starts, updates or ends the Live Activity to match the active workout.
    func refreshLiveActivity() {
        guard let workout = activeWorkout() else {
            endLiveActivity()
            return
        }
        let state = liveState(for: workout)
        let content = ActivityContent(state: state, staleDate: state.restEnd)

        if let activity, activity.attributes.startedAt == workout.startedAt,
           activity.activityState == .active || activity.activityState == .stale {
            guard state != lastState else { return }
            lastState = state
            Task { await activity.update(content) }
            return
        }

        closingActivityID = nil
        endLiveActivity()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            activity = try Activity.request(
                attributes: WorkoutActivityAttributes(startedAt: workout.startedAt),
                content: content
            )
            lastState = state
        } catch {
            activity = nil
        }
    }

    /// Ends every Live Activity except one showing the recap of a finished workout, which goes away
    /// on its own or when the next workout starts.
    func endLiveActivity() {
        for running in Activity<WorkoutActivityAttributes>.activities where running.id != closingActivityID {
            Task { await running.end(nil, dismissalPolicy: .immediate) }
        }
        activity = nil
        lastState = nil
    }

    /// Ends the Live Activity with a recap, since finishing from the lock screen shows no summary
    /// screen. It stops showing in the Dynamic Island right away.
    private func closeLiveActivity(recapping workout: Workout) {
        guard let activity else { return }
        var state = liveState(for: workout)
        state.restStart = nil
        state.restEnd = nil
        state.recap = WorkoutActivityAttributes.Recap(
            duration: workout.durationText,
            volume: settings.volume(workout.volumeKg),
            records: WorkoutRecap(workout).records.count
        )
        closingActivityID = activity.id
        let content = ActivityContent(state: state, staleDate: nil)
        Task { await activity.end(content, dismissalPolicy: .after(.now.addingTimeInterval(30 * 60))) }
    }
    #endif
}
