import SwiftUI

extension View {
    /// Keeps a list-detail split view showing what fits. Wider than tall, as on the open inner
    /// display of iPhone Duo, both columns stay, so a partly folded phone puts one on each side of
    /// the fold. Taller than wide, the selected item gets the whole window and the list comes back
    /// with the sidebar button. A collapsed split view, as on the outer display, ignores this.
    func listDetailColumns(_ visibility: Binding<NavigationSplitViewVisibility>, hasSelection: Bool) -> some View {
        modifier(ListDetailColumns(visibility: visibility, hasSelection: hasSelection))
    }
}

private struct ListDetailColumns: ViewModifier {
    @Binding var visibility: NavigationSplitViewVisibility
    let hasSelection: Bool

    @State private var isWide = true

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { wide in
                isWide = wide
                update()
            }
            .onChange(of: hasSelection, initial: true) { update() }
    }

    private func update() {
        visibility = isWide || !hasSelection ? .all : .detailOnly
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
