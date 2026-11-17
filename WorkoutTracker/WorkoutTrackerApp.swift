import SwiftData
import SwiftUI
import UIKit

enum AppTab: Hashable {
    case train, programs, history, progress, settings
}

enum OnboardingMode: String, Identifiable {
    /// A new install: ends by starting the first workout.
    case firstRun
    /// Opened again from Settings, with an option to keep the current program.
    case replay

    var id: String { rawValue }
}

@Observable
final class AppRouter {
    var tab: AppTab = .train
    /// The setup flow, shown over everything while set.
    var onboarding: OnboardingMode?
    /// A day for the Train tab to open in the day editor, set when setup ends on a new day.
    var routineToEdit: UUID?
    /// The screens pushed in Settings, kept here so the Language screen stays open while the tabs
    /// are rebuilt in the language just picked.
    var settingsPath = NavigationPath()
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
    static let language = LanguagePreference()
    static let onboarding = OnboardingStore()
    static let restTimer = RestTimer()
    static let session = WorkoutSession(container: container, settings: settings, restTimer: restTimer)
}

@main
struct WorkoutTrackerApp: App {
    @State private var router: AppRouter

    init() {
        _ = AppServices.language
        let context = AppServices.container.mainContext
        // Read before seeding, which fills an empty store and marks the library as seeded.
        let storeHadData = Self.hasRecords(in: context)
        let seededElsewhere = SeedData.librarySeededBefore
        SeedData.seedIfNeeded(context)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") {
            SeedData.seedDemoHistory(context)
        }
        #endif
        let router = AppRouter()
        if !AppServices.isRunningTests {
            #if DEBUG
            // `-onboarding` shows setup whatever the store holds; `-skipOnboarding` never shows it.
            let arguments = ProcessInfo.processInfo.arguments
            let forced = arguments.contains("-onboarding")
            if forced { AppServices.onboarding.reset() }
            if arguments.contains("-skipOnboarding") { AppServices.onboarding.markCompleted() }
            #else
            let forced = false
            #endif
            let shows = forced || AppServices.onboarding.resolve(.init(
                storeHadData: storeHadData,
                librarySeededOnAnotherDevice: seededElsewhere,
                hasWorkouts: ((try? context.fetchCount(FetchDescriptor<Workout>())) ?? 0) > 0
            ))
            router.onboarding = shows ? .firstRun : nil
        }
        _router = State(initialValue: router)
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
                .environment(AppServices.language)
                .appLocale()
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .task { AppServices.session.refreshLiveActivity() }
        }
        .modelContainer(AppServices.container)
    }
}

extension WorkoutTrackerApp {
    /// Whether the store held anything before this launch's seeding.
    @MainActor
    private static func hasRecords(in context: ModelContext) -> Bool {
        let counts = [
            (try? context.fetchCount(FetchDescriptor<Exercise>())) ?? 0,
            (try? context.fetchCount(FetchDescriptor<Program>())) ?? 0,
            (try? context.fetchCount(FetchDescriptor<Workout>())) ?? 0,
        ]
        return counts.contains { $0 > 0 }
    }
}

/// Side by side wheel pickers otherwise share an oversized touch area.
extension UIPickerView {
    open override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: super.intrinsicContentSize.height)
    }
}
