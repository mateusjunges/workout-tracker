import SwiftData
import SwiftUI

/// The watch app's services, mirroring the iPhone app's. The shared code in Core reads
/// `AppServices.container` and `AppServices.settings`.
@MainActor
enum AppServices {
    static let cloudContainerID = "iCloud.dev.junges.WorkoutTracker"

    static let schema = Schema([
        Exercise.self, Phase.self, PhaseOverride.self, PhaseStep.self, Program.self,
        Routine.self, RoutineItem.self, Workout.self, WorkoutEntry.self, WorkoutSet.self,
    ])

    /// The same private iCloud database as the iPhone app, so programs, days and workouts arrive on
    /// their own and workouts logged on the watch show up on the phone. The watch never seeds the
    /// library itself; it waits for the phone's.
    static let container: ModelContainer = {
        if CloudEntitlements.include(cloudContainerID) {
            do {
                let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .private(cloudContainerID))
                return try ModelContainer(for: schema, configurations: configuration)
            } catch {
                print("iCloud sync unavailable, using local storage only: \(error)")
            }
        } else {
            print("iCloud sync unavailable, using local storage only: this build has no iCloud entitlement")
        }
        do {
            let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            fatalError("Could not create the data store: \(error)")
        }
    }()

    static let settings = AppSettings()
    /// Follows the language picked on the iPhone.
    static let language = LanguagePreference()
    static let restTimer = RestTimer(notifies: !isDemo)

    /// Debug builds launched with `-demo` use sample data and skip permission prompts, for screenshots.
    static var isDemo: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-demo")
        #else
        false
        #endif
    }
    static let session = WorkoutSession(container: container, settings: settings, restTimer: restTimer)
    static let health = WorkoutHealth()
}

@main
struct WorkoutWatchApp: App {
    init() {
        _ = AppServices.language
        let context = AppServices.container.mainContext
        #if DEBUG
        // Sample data for the simulator, which has no iCloud data to sync.
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-demo") {
            SeedData.seedIfNeeded(context, ignoringOtherDevices: true)
            SeedData.seedDemoHistory(context)
        }
        // A workout in progress with two sets logged, resting only with -demoRest. The day is the
        // next one, or the one named by -demoDay.
        let dayName = arguments.firstIndex(of: "-demoDay").flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
        let program = Program.active(in: context)
        let demoDay = program?.sortedRoutines.first { $0.displayName == dayName } ?? program?.nextRoutine
        if arguments.contains("-demoWorkout"),
           AppServices.session.activeWorkout() == nil,
           let routine = demoDay {
            let workout = WorkoutBuilder.start(routine: routine, in: context, settings: AppServices.settings)
            for set in workout.sortedEntries.first?.sortedSets.prefix(2) ?? [] {
                AppServices.session.log(set, weightKg: set.weightKg, reps: set.reps)
            }
            if !arguments.contains("-demoRest") { AppServices.restTimer.skip() }
        }
        #endif
        DataMaintenance.stampUpdates(on: context)
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(AppServices.settings)
                .environment(AppServices.restTimer)
                .environment(AppServices.session)
                .environment(AppServices.health)
                .appLocale()
                .tint(Theme.accent)
        }
        .modelContainer(AppServices.container)
    }
}
