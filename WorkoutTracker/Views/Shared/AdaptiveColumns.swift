import SwiftUI

/// Lays cards out in one column, or two when the view is wide enough, as on the inner display of
/// iPhone Duo. Two columns are always an even count, so a fold falls between them: on a display
/// with a fold, the gap between the columns sits on it, flat or partly folded, so no card runs
/// across the crease. Cards in a row share the taller card's height.
struct AdaptiveColumns<Item: Identifiable, Cell: View>: View {
    let items: [Item]
    var spacing: CGFloat = 24
    @ViewBuilder let cell: (Item) -> Cell

    @State private var layout = ColumnLayout.single

    var body: some View {
        VStack(spacing: spacing) {
            if layout.isSingle {
                ForEach(items) { item in
                    cell(item)
                }
            } else {
                ForEach(pairs, id: \.first.id) { pair in
                    HStack(alignment: .top, spacing: layout.gap) {
                        cell(pair.first)
                            .frame(minWidth: layout.leadingWidth, maxWidth: layout.leadingWidth ?? .infinity, maxHeight: .infinity, alignment: .top)
                        Group {
                            if let second = pair.second {
                                cell(second)
                            } else {
                                Color.clear
                            }
                        }
                        .frame(minWidth: layout.trailingWidth, maxWidth: layout.trailingWidth ?? .infinity, maxHeight: .infinity, alignment: .top)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        // Reads only the width and the fold's horizontal position, so scrolling never changes it.
        .onGeometryChange(for: ColumnLayout.self, of: ColumnLayout.init) { layout = $0 }
    }

    private var pairs: [(first: Item, second: Item?)] {
        stride(from: 0, to: items.count, by: 2).map { index in
            (items[index], index + 1 < items.count ? items[index + 1] : nil)
        }
    }
}

/// How `AdaptiveColumns` splits its width. Kept `nonisolated` so `onGeometryChange` can compare it.
nonisolated struct ColumnLayout: Equatable, Sendable {
    /// Below this width a card is too narrow to share a row.
    static let twoColumnMinWidth: CGFloat = 560
    static let single = ColumnLayout(isSingle: true, leadingWidth: nil, trailingWidth: nil, gap: 0)

    var isSingle: Bool
    /// Fixed column widths when the gap is placed on a fold, nil for two equal columns.
    var leadingWidth: CGFloat?
    var trailingWidth: CGFloat?
    var gap: CGFloat

    init(isSingle: Bool, leadingWidth: CGFloat?, trailingWidth: CGFloat?, gap: CGFloat) {
        self.isSingle = isSingle
        self.leadingWidth = leadingWidth
        self.trailingWidth = trailingWidth
        self.gap = gap
    }

    init(_ proxy: GeometryProxy) {
        let width = proxy.size.width
        guard width >= Self.twoColumnMinWidth else {
            self = .single
            return
        }
        if #available(iOS 27.1, *),
           let fold = Self.verticalFold(in: proxy) {
            self.init(isSingle: false, leadingWidth: fold.minX, trailingWidth: width - fold.maxX, gap: fold.width)
        } else {
            self.init(isSingle: false, leadingWidth: nil, trailingWidth: nil, gap: 16)
        }
    }

    /// The fold running top to bottom through this view, its margins included. Inactive folds
    /// count too, so the columns stay put when the phone goes from flat to partly folded.
    @available(iOS 27.1, *)
    private static func verticalFold(in proxy: GeometryProxy) -> CGRect? {
        let width = proxy.size.width
        let minimumColumn = width / 4
        return proxy.reservedRegions(kind: .division, options: .includeInactive)
            .map(\.frame)
            .first { frame in
                frame.height > frame.width && frame.minX >= minimumColumn && frame.maxX <= width - minimumColumn
            }
    }
}
