import SwiftData
import SwiftUI
import UIKit

enum AppTab: Hashable {
    case train, programs, history, progress, settings
}

@Observable
final class AppRouter {
    var tab: AppTab = .train
}

/// App wide services. Kept outside of SwiftUI state so Live Activity intents can reach them
/// even when the system launches the app in the background to run one.
@MainActor
enum AppServices {
    static let cloudContainerID = "iCloud.dev.junges.WorkoutTracker"

    /// Syncs through the user's private iCloud database. Falls back to a local store, the same file
    /// on disk, if CloudKit cannot be set up, so the app never loses access to its data.
    static let models: [any PersistentModel.Type] = [
        Exercise.self, Phase.self, PhaseOverride.self, PhaseStep.self, Program.self,
        Routine.self, RoutineItem.self, Workout.self, WorkoutEntry.self, WorkoutSet.self,
    ]
    static let schema = Schema(models)

    /// Unit tests run inside the app, and on CI without the iCloud entitlement. CloudKit stops the
    /// process when its container is missing from the entitlements, so the test host keeps its
    /// store in memory and off iCloud; the tests create their own stores anyway.
    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    static let container: ModelContainer = {
        if isRunningTests {
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            do {
                return try ModelContainer(for: schema, configurations: configuration)
            } catch {
                fatalError("Could not create the test data store: \(error)")
            }
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-initCloudKitSchema") {
            CloudKitSchema.initialize(models: models, containerID: cloudContainerID)
        }
        #endif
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
    static let restTimer = RestTimer()
    static let session = WorkoutSession(container: container, settings: settings, restTimer: restTimer)
}

@main
struct WorkoutTrackerApp: App {
    @State private var router = AppRouter()

    init() {
        let context = AppServices.container.mainContext
        SeedData.seedIfNeeded(context)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") {
            SeedData.seedDemoHistory(context)
        }
        #endif
        DataMaintenance.run(context)
        DataMaintenance.tidyRoutines(context)
        DataMaintenance.stampUpdates(on: context)
        DataMaintenance.runAfterCloudImports()
        LiveActivityBridge.handler = { action in
            AppServices.session.handle(action)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(AppServices.settings)
                .environment(AppServices.restTimer)
                .environment(AppServices.session)
                .environment(router)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .task { AppServices.session.refreshLiveActivity() }
        }
        .modelContainer(AppServices.container)
    }
}

/// Side by side wheel pickers otherwise share an oversized touch area.
extension UIPickerView {
    open override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: super.intrinsicContentSize.height)
    }
}
