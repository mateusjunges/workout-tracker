import Foundation
import Testing
@testable import WorkoutTracker

/// The string catalogs and the language setting. These tests never change `Localization.shared`,
/// since other suites run in parallel and read English strings through it.
struct LocalizationTests {
    private static let repository = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    private static let portuguese = Localization.bundle(for: .portugueseBrazil)
    private static let english = Localization.bundle(for: .english)

    private static func strings(in path: String) throws -> [String: [String: Any]] {
        let data = try Data(contentsOf: repository.appending(path: path))
        let catalog = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try #require(catalog["strings"] as? [String: [String: Any]])
    }

    /// Format specifiers without their positions, so "%2$@ de %1$lld" matches "%lld of %@".
    private static func specifiers(_ text: String) -> [String] {
        let pattern = /%(?:\d+\$)?(lld|ld|d|lf|f|@)/
        return text.matches(of: pattern).map { String($0.output.1) }.sorted()
    }

    // MARK: Catalogs

    @Test(arguments: ["Shared/Localizable.xcstrings", "Shared/BuiltInNames.xcstrings", "WorkoutWatch/InfoPlist.xcstrings"])
    func everyStringHasABrazilianPortugueseTranslation(path: String) throws {
        let strings = try Self.strings(in: path)
        #expect(!strings.isEmpty)
        for (key, entry) in strings {
            if entry["shouldTranslate"] as? Bool == false || entry["extractionState"] as? String == "stale" { continue }
            let localizations = entry["localizations"] as? [String: Any]
            guard let portuguese = localizations?["pt-BR"] as? [String: Any] else {
                Issue.record("No pt-BR translation for \"\(key)\" in \(path)")
                continue
            }
            let checksSpecifiers = path.hasSuffix("Localizable.xcstrings")
            if let unit = portuguese["stringUnit"] as? [String: Any] {
                let value = unit["value"] as? String ?? ""
                #expect(unit["state"] as? String == "translated", "\"\(key)\" is not marked translated")
                #expect(!value.isEmpty, "\"\(key)\" has an empty translation")
                if checksSpecifiers {
                    #expect(Self.specifiers(value) == Self.specifiers(key), "\"\(key)\" -> \"\(value)\" changes its arguments")
                }
            } else {
                let plural = try #require(
                    (portuguese["variations"] as? [String: Any])?["plural"] as? [String: [String: Any]],
                    "\"\(key)\" has neither a string nor plural forms"
                )
                #expect(plural["one"] != nil && plural["other"] != nil, "\"\(key)\" lacks the one or other form")
                let other = (plural["other"]?["stringUnit"] as? [String: Any])?["value"] as? String ?? ""
                #expect(Self.specifiers(other) == Self.specifiers(key), "\"\(key)\" -> \"\(other)\" changes its arguments")
                // The English text needs the same forms, or "1 sets" shows up.
                let english = (localizations?["en"] as? [String: Any])?["variations"] as? [String: Any]
                #expect(english?["plural"] != nil, "\"\(key)\" has Portuguese plural forms but no English ones")
            }
        }
    }

    @Test func pluralsFollowTheCount() {
        #expect(String(localized: "\(1) sets", bundle: Self.portuguese) == "1 série")
        #expect(String(localized: "\(4) sets", bundle: Self.portuguese) == "4 séries")
        #expect(String(localized: "\(1) sets", bundle: Self.english) == "1 set")
        #expect(String(localized: "\(4) sets", bundle: Self.english) == "4 sets")
        #expect(String(localized: "\(1) workouts", bundle: Self.portuguese) == "1 treino")
        #expect(String(localized: "\(2) weeks", bundle: Self.portuguese) == "2 semanas")
    }

    @Test func argumentsCanChangeOrder() {
        #expect(String(localized: "Set \(2) of \(4)", bundle: Self.portuguese) == "Série 2 de 4")
        #expect(String(localized: "Set \(2) of \(4)", bundle: Self.english) == "Set 2 of 4")
    }

    // MARK: Built-in names

    /// Every name the app can seed: the library, its phases and days, the starter program, and every
    /// day of every template for every number of days a week.
    private static var builtInNames: Set<String> {
        var names = Set(SeedData.exercises.map(\.0))
        names.formUnion(SeedData.phases.map(\.name))
        names.formUnion(SeedData.routines.map(\.0))
        names.insert("My program")
        for template in ProgramTemplate.allCases {
            for count in ProgramTemplate.dayCounts {
                for day in template.days(forDaysPerWeek: count) {
                    names.insert(day.name)
                    names.formUnion(day.exercises)
                }
            }
        }
        return names
    }

    @Test func everyBuiltInNameIsTranslated() {
        let missing = "\u{0}missing"
        for name in Self.builtInNames {
            let translated = Self.portuguese.localizedString(forKey: name, value: missing, table: BuiltInName.table)
            #expect(translated != missing, "No pt-BR name for the built-in \"\(name)\"")
        }
    }

    @Test func builtInNamesAreShownInTheLanguageAndStoredInEnglish() {
        #expect(BuiltInName.localized("Bench Press", bundle: Self.portuguese) == "Supino reto")
        #expect(BuiltInName.localized("Strength", bundle: Self.portuguese) == "Força")
        #expect(BuiltInName.localized("Leg Press", bundle: Self.portuguese) == "Leg press")
        #expect(BuiltInName.localized("Bench Press", bundle: Self.english) == "Bench Press")
        // A name the user typed is shown as typed.
        #expect(BuiltInName.localized("Supino com pausa", bundle: Self.portuguese) == "Supino com pausa")

        // A field left showing the translated name keeps the English one, so it stays translatable.
        #expect(BuiltInName.edited("Supino reto", stored: "Bench Press", bundle: Self.portuguese) == "Bench Press")
        #expect(BuiltInName.edited(" Supino reto ", stored: "Bench Press", bundle: Self.portuguese) == "Bench Press")
        #expect(BuiltInName.edited("Supino com pausa", stored: "Bench Press", bundle: Self.portuguese) == "Supino com pausa")
    }

    // MARK: Formatting

    @Test func brazilianPortugueseFormatsWithCommaDecimals() {
        // Pinned to Brazil even in another region, where Portuguese would format 82.5.
        let portuguese = AppLanguage.portugueseBrazil.locale(region: .unitedStates)
        #expect(portuguese.identifier == "pt_BR")
        #expect(82.5.formatted(.number.precision(.fractionLength(0...2)).locale(portuguese)) == "82,5")
        #expect(7370.0.formatted(.number.precision(.fractionLength(0)).locale(portuguese)) == "7.370")
        let english = AppLanguage.english.locale(region: .unitedStates)
        #expect(82.5.formatted(.number.precision(.fractionLength(0...2)).locale(english)) == "82.5")

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let date = calendar.date(from: DateComponents(year: 2026, month: 11, day: 17, hour: 12))!
        let style = Date.FormatStyle(timeZone: .gmt).month(.wide)
        #expect(date.formatted(style.locale(portuguese)) == "novembro")
        #expect(date.formatted(style.locale(english)) == "November")
    }

    // MARK: Language

    @Test func resolvesTheDeviceLanguages() {
        #expect(AppLanguage.resolved(from: ["pt-BR", "en-US"]) == .portugueseBrazil)
        #expect(AppLanguage.resolved(from: ["pt-PT"]) == .portugueseBrazil)
        #expect(AppLanguage.resolved(from: ["es-ES", "pt-BR"]) == .portugueseBrazil)
        #expect(AppLanguage.resolved(from: ["en-GB", "pt-BR"]) == .english)
        #expect(AppLanguage.resolved(from: ["de-DE"]) == .english)
        #expect(AppLanguage.resolved(from: []) == .english)
    }

    @Test func applyingALanguageSwitchesStringsAndFormatting() {
        let localization = Localization(language: .english, region: .unitedStates)
        #expect(String(localized: "Rest is over", bundle: localization.bundle) == "Rest is over")

        localization.apply(.portugueseBrazil)
        #expect(localization.language == .portugueseBrazil)
        #expect(localization.locale.identifier == "pt_BR")
        #expect(String(localized: "Rest is over", bundle: localization.bundle) == "Fim do descanso")

        localization.apply(.english)
        #expect(String(localized: "Rest is over", bundle: localization.bundle) == "Rest is over")
    }

    /// A preference over its own defaults domain, never the app's.
    private struct Harness {
        let domain = "LocalizationTests.\(UUID().uuidString)"
        let defaults: UserDefaults
        let localization = Localization(language: .english, region: .unitedStates)
        var device = ["en-US"]

        init() {
            defaults = UserDefaults(suiteName: domain)!
        }

        func preference() -> LanguagePreference {
            let device = device
            return LanguagePreference(defaults: defaults, domain: domain, cloud: nil, localization: localization) { device }
        }

        var stored: [String]? {
            defaults.persistentDomain(forName: domain)?[LanguagePreference.appleLanguagesKey] as? [String]
        }

        func tearDown() {
            defaults.removePersistentDomain(forName: domain)
        }
    }

    @Test func aPickedLanguageIsKeptAcrossLaunches() {
        let harness = Harness()
        defer { harness.tearDown() }
        let preference = harness.preference()
        #expect(preference.choice == .system)

        preference.select(.portugueseBrazil)
        #expect(preference.choice == .portugueseBrazil)
        // The same preference the Settings app writes, so the next launch starts in it.
        #expect(harness.stored == ["pt-BR"])
        #expect(harness.localization.language == .portugueseBrazil)

        let relaunched = harness.preference()
        #expect(relaunched.choice == .portugueseBrazil)
        #expect(relaunched.resolved == .portugueseBrazil)
    }

    @Test func systemDefaultRemovesTheOverrideAndFollowsTheDevice() {
        var harness = Harness()
        defer { harness.tearDown() }
        harness.device = ["pt-BR"]
        let preference = harness.preference()
        preference.select(.english)
        #expect(harness.stored == ["en"])
        #expect(harness.localization.language == .english)

        preference.select(.system)
        #expect(harness.stored == nil)
        #expect(preference.choice == .system)
        #expect(preference.resolved == .portugueseBrazil)
        #expect(harness.localization.language == .portugueseBrazil)
        #expect(harness.preference().choice == .system)
    }

    @Test func readsALanguagePickedInTheSettingsApp() {
        let harness = Harness()
        defer { harness.tearDown() }
        harness.defaults.set(["pt-BR"], forKey: LanguagePreference.appleLanguagesKey)
        #expect(harness.preference().choice == .portugueseBrazil)
    }
}
