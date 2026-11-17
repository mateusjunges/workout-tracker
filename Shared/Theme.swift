import SwiftUI

/// Things counted in the interface, each with its plural forms in the string catalog.
enum CountedNoun {
    case days, weeks, workouts, sets, exercises
}

/// "1 day", "3 days", in the app's language.
func counted(_ count: Int, _ noun: CountedNoun) -> String {
    switch noun {
    case .days: String(localized: "\(count) days", bundle: .app, locale: .app)
    case .weeks: String(localized: "\(count) weeks", bundle: .app, locale: .app)
    case .workouts: String(localized: "\(count) workouts", bundle: .app, locale: .app)
    case .sets: String(localized: "\(count) sets", bundle: .app, locale: .app)
    case .exercises: String(localized: "\(count) exercises", bundle: .app, locale: .app)
    }
}

enum Theme {
    static let background = Color.black
    static let card = Color(white: 0.11)
    static let raised = Color(white: 0.19)
    static let separator = Color(white: 0.2)
    static let accent = Color(red: 0.84, green: 0.95, blue: 0.33)
    static let accentMuted = Color(red: 0.66, green: 0.76, blue: 0.29)
    static let secondaryText = Color(white: 0.55)
    static let tertiaryText = Color(white: 0.38)
}

struct CardBackground: ViewModifier {
    var radius: CGFloat = 28

    func body(content: Content) -> some View {
        content.background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

extension View {
    func card(radius: CGFloat = 28) -> some View {
        modifier(CardBackground(radius: radius))
    }
}

/// Round icon button used in headers and sheets, mirroring the screenshot's controls.
struct CircleIconButton: View {
    let systemName: String
    var prominent = false
    var size: CGFloat = 52
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.36, weight: .semibold))
                .foregroundStyle(prominent ? Color.black : Color.white)
                .frame(width: size, height: size)
                .background(prominent ? Theme.accent : Theme.raised, in: Circle())
        }
        .buttonStyle(.plain)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(Theme.accent, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.semibold))
            .foregroundStyle(Theme.accentMuted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 22)
            .background(Theme.card, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
