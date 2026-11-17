import SwiftUI
import UIKit

/// Settings, Language: system default or one of the translated languages. The app redraws in the
/// picked language right away; iOS keeps the same choice under Settings, Apps, Workouts, Language.
struct LanguageView: View {
    @Environment(LanguagePreference.self) private var language
    @Environment(WorkoutSession.self) private var session
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            Section {
                row(.system) {
                    Text("System default")
                    Text(verbatim: language.systemLanguage.nativeName)
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                }
                ForEach(AppLanguage.translated) { option in
                    row(option) {
                        Text(verbatim: option.nativeName)
                    }
                }
            } footer: {
                Text("The app switches right away. System default follows your iPhone's language. Your Apple Watch follows the language picked here.")
            }

            Section {
                Button("Open the Settings app", systemImage: "gear") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .listRowBackground(Theme.card)
            } footer: {
                Text("iOS keeps the same choice under Settings, Apps, Workouts, Language when your iPhone has more than one preferred language. Changing it there reopens the app.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Language")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row<Label: View>(_ option: AppLanguage, @ViewBuilder label: () -> Label) -> some View {
        let isSelected = language.choice == option
        return Button {
            guard !isSelected else { return }
            language.select(option)
            // The Live Activity shows its labels in the language the app sends along.
            session.refreshLiveActivity()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2, content: label)
                    .foregroundStyle(.white)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Theme.card)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
