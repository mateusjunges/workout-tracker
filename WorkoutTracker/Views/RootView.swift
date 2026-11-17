import SwiftData
import SwiftUI

struct RootView: View {
    @Query(filter: #Predicate<Workout> { $0.finishedAt == nil }, sort: \Workout.startedAt)
    private var activeWorkouts: [Workout]
    @Query(filter: #Predicate<Program> { $0.endedAt == nil }, sort: \Program.startedAt, order: .reverse)
    private var activePrograms: [Program]
    @Query(RootView.anyFinishedWorkout) private var finishedWorkouts: [Workout]

    @Environment(AppRouter.self) private var router
    @Environment(WorkoutSession.self) private var session
    @Environment(AppSettings.self) private var settings

    /// One finished workout at most: only whether there is any matters here.
    private static var anyFinishedWorkout: FetchDescriptor<Workout> {
        var descriptor = FetchDescriptor<Workout>(predicate: #Predicate { $0.finishedAt != nil })
        descriptor.fetchLimit = 1
        return descriptor
    }

    var body: some View {
        @Bindable var router = router
        @Bindable var session = session

        TabView(selection: $router.tab) {
            Tab("Train", systemImage: "dumbbell.fill", value: AppTab.train) {
                TrainView()
            }
            Tab("Programs", systemImage: "square.stack.3d.up.fill", value: AppTab.programs) {
                ProgramsTab()
            }
            Tab("History", systemImage: "calendar", value: AppTab.history) {
                HistoryView()
            }
            Tab("Progress", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.progress) {
                ProgressOverviewView()
            }
            Tab("Settings", systemImage: "gearshape.fill", value: AppTab.settings) {
                SettingsView()
            }
        }
        // Navigation titles and toolbars keep the string they were first given, so the tabs are
        // rebuilt when the language changes. Selection and Settings' path live in the router.
        .id(Localization.shared.language)
        // Here rather than on the Train tab, which is not always on screen when the workout ends on
        // Apple Watch.
        .onChange(of: activeWorkouts.first?.uuid) { previous, _ in
            if let previous, !activeWorkouts.contains(where: { $0.uuid == previous }) {
                session.workoutEnded()
            }
        }
        // Here for the same reason: a workout finished from the Live Activity can leave the app on
        // any tab, or start it without the Train tab ever loading.
        .sheet(item: $session.finishedWorkout) { workout in
            WorkoutSummaryView(workout: workout)
        }
        .fullScreenCover(item: $router.onboarding) { mode in
            OnboardingView(mode: mode)
        }
        // A returning user whose history was still on its way from iCloud at launch: their
        // workouts arriving means they never needed setup.
        .onChange(of: finishedWorkouts.isEmpty) { _, isEmpty in
            if !isEmpty, router.onboarding == .firstRun {
                AppServices.onboarding.markCompleted()
                router.onboarding = nil
            }
        }
        .task(id: PhaseReminder.key(for: activePrograms.first, enabled: settings.phaseReminders)) {
            await PhaseReminder.update(for: activePrograms.first, enabled: settings.phaseReminders)
        }
    }
}
