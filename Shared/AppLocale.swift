import SwiftUI

extension View {
    /// Shows the view in the app's language. SwiftUI looks up `Text` strings and formats dates and
    /// numbers in views with the environment's locale, so changing the language redraws them in it.
    func appLocale() -> some View {
        modifier(AppLocaleModifier())
    }

    /// Shows a widget or Live Activity in the language the app sent along, which can differ from the
    /// one the system runs the extension in.
    func locale(of language: AppLanguage?) -> some View {
        environment(\.locale, language.map { $0.locale(region: Locale.current.region) } ?? .current)
    }
}

private struct AppLocaleModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.environment(\.locale, Localization.shared.locale)
    }
}
