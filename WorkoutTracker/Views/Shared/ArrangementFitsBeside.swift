import SwiftUI

extension View {
    /// Tracks whether a horizontal split arrangement shows both of its views. Apple's split rule:
    /// side by side when wider than tall at regular width. Anywhere else only the primary view
    /// shows, so it has to carry what the secondary view would.
    func arrangementFitsBeside(_ fitsBeside: Binding<Bool>) -> some View {
        modifier(ArrangementFitsBeside(fitsBeside: fitsBeside))
    }
}

private struct ArrangementFitsBeside: ViewModifier {
    @Binding var fitsBeside: Bool

    @Environment(\.horizontalSizeClass) private var widthClass
    @State private var isWide = false

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { wide in
                isWide = wide
                update()
            }
            .onChange(of: widthClass, initial: true) { update() }
    }

    private func update() {
        fitsBeside = widthClass == .regular && isWide
    }
}
