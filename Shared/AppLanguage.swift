import Foundation
import Observation

/// The languages the app can be shown in. `system` follows the device's language list.
enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case system
    case english = "en"
    case portugueseBrazil = "pt-BR"

    var id: String { rawValue }

    /// The languages with strings of their own, in the order the picker lists them.
    static let translated: [AppLanguage] = [.english, .portugueseBrazil]

    /// The language's name in that language, so it can be found whatever the app is shown in.
    var nativeName: String {
        switch self {
        case .system: String(localized: "System default", bundle: .app, locale: .app)
        case .english: "English"
        case .portugueseBrazil: "Português (Brasil)"
        }
    }

    /// The translated language to show for a list of preferred languages, most preferred first:
    /// the first one the app has strings for, or English, the development language.
    static func resolved(from preferredLanguages: [String]) -> AppLanguage {
        for identifier in preferredLanguages {
            switch Locale(identifier: identifier).language.languageCode {
            case .portuguese: return .portugueseBrazil
            case .english: return .english
            default: continue
            }
        }
        return .english
    }

    /// The locale numbers, dates and weights are formatted with. English keeps the device's region,
    /// as iOS does, so a British lifter still sees day first dates. Brazilian Portuguese is always
    /// formatted for Brazil, with comma decimals, since Portuguese in another region (pt_US) would
    /// read "82.5 kg".
    func locale(region: Locale.Region?) -> Locale {
        switch self {
        case .system, .english:
            Locale(components: .init(languageCode: .english, languageRegion: region))
        case .portugueseBrazil:
            Locale(identifier: "pt_BR")
        }
    }
}

/// The language the app is shown in right now. Views read it through the `locale` environment set
/// at the root; code outside of views looks strings up in `Bundle.app` and formats with
/// `Locale.app`. Both are observed, so a view whose body reads them redraws when it changes.
@Observable
final class Localization {
    static let shared = Localization()

    /// Never `.system`: the language that system default resolved to.
    private(set) var language: AppLanguage
    private(set) var locale: Locale
    /// The localization folder of `language`, or the main bundle when it has none.
    private(set) var bundle: Bundle

    /// Starts in the language the app was launched in.
    init(language: AppLanguage = .resolved(from: Bundle.main.preferredLocalizations), region: Locale.Region? = Locale.current.region) {
        let language = language == .system ? AppLanguage.english : language
        self.language = language
        locale = language.locale(region: region)
        bundle = Self.bundle(for: language)
    }

    /// Shows the app in `language` from now on, without a relaunch.
    func apply(_ language: AppLanguage, region: Locale.Region? = Locale.current.region) {
        let language = language == .system ? AppLanguage.english : language
        self.language = language
        locale = language.locale(region: region)
        bundle = Self.bundle(for: language)
    }

    static func bundle(for language: AppLanguage) -> Bundle {
        guard let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return .main }
        return bundle
    }
}

extension Bundle {
    /// The strings of the language the app is shown in, which can differ from the one it launched in.
    static var app: Bundle { Localization.shared.bundle }
}

extension Locale {
    /// The locale of the language the app is shown in, for formatting outside of views.
    static var app: Locale { Localization.shared.locale }
}
