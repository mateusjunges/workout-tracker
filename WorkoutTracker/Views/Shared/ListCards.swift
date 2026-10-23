import SwiftUI

extension View {
    /// Lays a card out as a plain list row: no separator or row background, with the same spacing
    /// the screens use elsewhere. Lists are used where cards need swipe actions.
    func cardRow(top: CGFloat = 8, bottom: CGFloat = 8) -> some View {
        listRowInsets(EdgeInsets(top: top, leading: 20, bottom: bottom, trailing: 20))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

/// A navigation link that keeps the card's own look; inside a list a plain link would add a
/// disclosure chevron and row highlight.
struct CardLink<Value: Hashable, Label: View>: View {
    let value: Value
    @ViewBuilder let label: () -> Label

    var body: some View {
        ZStack {
            NavigationLink(value: value) { EmptyView() }
                .opacity(0)
            label()
        }
    }
}
