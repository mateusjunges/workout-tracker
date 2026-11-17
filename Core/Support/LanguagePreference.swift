import Foundation
import Observation

/// The language picked in Settings.
///
/// On iPhone and iPad the pick lives in the app's own `AppleLanguages` preference, which is the one
/// iOS's per-app Language setting (Settings, Apps, Workouts, Language) writes. The two always agree, and
/// the system launches the app, its menus and its alerts in that language. Picking one in the app
/// also applies it at once through `Localization`, without a relaunch.
///
/// Apple Watch has no picker. The phone mirrors its pick to iCloud key-value storage and the watch
/// app follows it, falling back to the watch's own language for system default.
@Observable
final class LanguagePreference {
    static let appleLanguagesKey = "AppleLanguages"
    static let cloudKey = "appLanguage"

    private let defaults: UserDefaults
    /// The preferences domain holding the app's own `AppleLanguages`, apart from the device's list.
    private let domain: String
    private let cloud: NSUbiquitousKeyValueStore?
    private let localization: Localization
    /// The device's languages, most preferred first, ignoring any pick for this app.
    private let deviceLanguages: () -> [String]

    private(set) var choice: AppLanguage

    init(
        defaults: UserDefaults = .standard,
        domain: String = Bundle.main.bundleIdentifier ?? "",
        cloud: NSUbiquitousKeyValueStore? = .default,
        localization: Localization = .shared,
        deviceLanguages: @escaping () -> [String] = LanguagePreference.deviceLanguages
    ) {
        self.defaults = defaults
        self.domain = domain
        self.cloud = cloud
        self.localization = localization
        self.deviceLanguages = deviceLanguages
        #if os(watchOS)
        choice = AppLanguage(rawValue: cloud?.string(forKey: Self.cloudKey) ?? "") ?? .system
        localization.apply(resolved)
        if let cloud {
            _ = NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: cloud,
                queue: .main
            ) { [weak self] _ in
                self?.followPhone()
            }
        }
        #else
        let stored = (defaults.persistentDomain(forName: domain)?[Self.appleLanguagesKey] as? [String])?.first
        choice = stored.map { AppLanguage.resolved(from: [$0]) } ?? .system
        // A pick made in the Settings app since the last launch reaches the watch too.
        if cloud?.string(forKey: Self.cloudKey) != choice.rawValue {
            cloud?.set(choice.rawValue, forKey: Self.cloudKey)
        }
        #endif
    }

    /// The language the app is shown in for the current choice, never `.system`.
    var resolved: AppLanguage {
        choice == .system ? systemLanguage : choice
    }

    /// The language system default stands for on this device.
    var systemLanguage: AppLanguage {
        AppLanguage.resolved(from: deviceLanguages())
    }

    /// Stores the pick and shows the app in it right away.
    func select(_ language: AppLanguage) {
        #if !os(watchOS)
        if language == .system {
            defaults.removeObject(forKey: Self.appleLanguagesKey)
        } else {
            defaults.set([language.rawValue], forKey: Self.appleLanguagesKey)
        }
        cloud?.set(language.rawValue, forKey: Self.cloudKey)
        #endif
        choice = language
        localization.apply(resolved)
    }

    #if os(watchOS)
    private func followPhone() {
        let language = AppLanguage(rawValue: cloud?.string(forKey: Self.cloudKey) ?? "") ?? .system
        guard language != choice else { return }
        choice = language
        localization.apply(resolved)
    }
    #endif

    /// The device's language list from the global preferences, which an `AppleLanguages` set for this
    /// app hides from `Locale.preferredLanguages` and `UserDefaults.standard`.
    static func deviceLanguages() -> [String] {
        CFPreferencesCopyAppValue(appleLanguagesKey as CFString, kCFPreferencesAnyApplication) as? [String]
            ?? Locale.preferredLanguages
    }
}
