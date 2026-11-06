import SwiftData
import SwiftUI

struct RootView: View {
    @Query(filter: #Predicate<Workout> { $0.finishedAt == nil }, sort: \Workout.startedAt)
    private var activeWorkouts: [Workout]

    @Environment(AppRouter.self) private var router
    @Environment(WorkoutSession.self) private var session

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
    }
}
