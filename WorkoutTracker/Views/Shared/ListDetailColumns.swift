import SwiftUI

extension View {
    /// Keeps a list-detail split view showing what fits. Wider than tall, as on the open inner
    /// display of iPhone Duo, both columns stay, so a partly folded phone puts one on each side of
    /// the fold. Taller than wide, it collapses to one stack as it does on the outer display:
    /// shown as columns there, the list would cover the detail.
    func listDetailColumns(_ visibility: Binding<NavigationSplitViewVisibility>) -> some View {
        modifier(ListDetailColumns(visibility: visibility))
    }
}

private struct ListDetailColumns: ViewModifier {
    @Binding var visibility: NavigationSplitViewVisibility

    @Environment(\.horizontalSizeClass) private var widthClass
    @State private var isWide = true

    func body(content: Content) -> some View {
        content
            .environment(\.horizontalSizeClass, isWide ? widthClass : .compact)
            .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { wide in
                isWide = wide
                visibility = .all
            }
    }
}

/// Bridges a selection stored as text, as `@SceneStorage` requires, to the model's UUID.
extension Binding where Value == UUID? {
    init(storage: Binding<String?>) {
        self.init(
            get: { storage.wrappedValue.flatMap(UUID.init(uuidString:)) },
            set: { storage.wrappedValue = $0?.uuidString }
        )
    }
}
