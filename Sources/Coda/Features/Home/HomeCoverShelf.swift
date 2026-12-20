import SwiftUI

/// Stable columns keep cards in place when another page is appended.
struct HomeCoverShelf<Item: Identifiable, Card: View>: View {
    let items: [Item]
    var loading = HorizontalPageLoading()
    var cardWidth: CGFloat = Theme.Layout.cardSize
    /// Cards stacked in each column.
    var rows = 2
    @ViewBuilder let card: (Item) -> Card

    var body: some View {
        HorizontalPagingScrollView(itemCount: items.count, resetKey: items.first?.id,
                                   loading: loading, paginatesLocally: false) { visibleCount in
            LazyHStack(alignment: .top, spacing: Theme.Spacing.component) {
                ForEach(0..<((visibleCount + rows - 1) / rows), id: \.self) { column in
                    VStack(alignment: .leading, spacing: Theme.Spacing.group) {
                        ForEach(column * rows..<min(column * rows + rows, visibleCount), id: \.self) { card(items[$0]) }
                    }
                }
            }
        } placeholder: {
            HorizontalCardLoadingColumn(rows: rows, width: cardWidth, cornerRadius: HomeLayout.coverCornerRadius)
        }
        .compatScrollClipDisabled()
    }
}


#if os(macOS)
/// The actual home viewport is measured once, outside the vertical scroller.
/// The independently hosted sections receive an explicit width rather than
/// relying on inherited navigation/hosting environment snapshots.
struct DesktopHomeViewport<Content: View>: View {
    @Environment(\.desktopWindowLiveResizing) private var resizing
    @ViewBuilder var content: (CGFloat) -> Content

    var body: some View {
        GeometryReader { viewport in
            content(DesktopHomeShelfLayout.stabilizedViewport(viewport.size.width, resizing: resizing))
                .frame(width: viewport.size.width, height: viewport.size.height, alignment: .topLeading)
        }
    }
}

/// Horizontal home shelves should scroll when there are more items than can
/// fit, and fill the available viewport when a finite group can fit. These
/// plans consume the actual home viewport; they must not create another
/// geometry observer for each shelf or card.
enum DesktopHomeShelfLayout {
    static func stabilizedViewport(_ width: CGFloat, resizing: Bool) -> CGFloat {
        guard width.isFinite, width > 0, resizing else { return width }
        return max(1, (width / 24).rounded(.down) * 24)
    }

    static func columns(itemCount: Int, rows: Int) -> Int {
        guard itemCount > 0 else { return 0 }
        return (itemCount - 1) / max(1, rows) + 1
    }

    static func fittedWidth(viewport: CGFloat, inset: CGFloat, columns: Int,
                            spacing: CGFloat, preferred: CGFloat, maxScale: CGFloat = 1.5) -> CGFloat {
        guard viewport.isFinite, viewport > 0, columns > 0, preferred > 0 else { return preferred }
        let available = max(0, viewport - 2 * inset)
        let proposed = (available - CGFloat(columns - 1) * spacing) / CGFloat(columns)
        // Keep the original design for horizontally scrolling shelves, or
        // when a tiny result set would otherwise produce enormous cards.
        return max(preferred, min(preferred * maxScale, proposed))
    }

    struct ListeningModes: Equatable {
        let rows: Int
        let columns: Int
        let side: CGFloat
    }

    static func listeningModes(viewport: CGFloat, inset: CGFloat, itemCount: Int,
                               spacing: CGFloat, preferredSide: CGFloat, maxRows: Int = 4) -> ListeningModes {
        let preferredRows = max(1, min(maxRows, itemCount))
        guard viewport.isFinite, viewport > 0, itemCount > 0, preferredSide > 0 else {
            return .init(rows: preferredRows, columns: columns(itemCount: itemCount, rows: preferredRows),
                         side: preferredSide)
        }
        let available = max(0, viewport - 2 * inset)
        let fittingColumns = max(1, Int(min(CGFloat(itemCount), floor((available + spacing) / (preferredSide + spacing)))))
        // A wider display fits more columns at the familiar card size. Reduce
        // the row count before growing squares, so an ultrawide window doesn't
        // push all of the song recommendations far below the fold.
        let rows = min(preferredRows, columns(itemCount: itemCount, rows: fittingColumns))
        let count = columns(itemCount: itemCount, rows: rows)
        return .init(rows: rows, columns: count,
                     side: fittedWidth(viewport: viewport, inset: inset, columns: count,
                                       spacing: spacing, preferred: preferredSide, maxScale: 1.4))
    }
}
#endif
