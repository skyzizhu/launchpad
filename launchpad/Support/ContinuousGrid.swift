import SwiftUI

enum LauncherScrollDirection: String {
    case horizontal, vertical

    static func preference(_ value: String?) -> Self {
        value.flatMap(Self.init(rawValue:)) ?? .horizontal
    }
}

/// Presentation only. A partially filled page must not leave empty rows or
/// shift the stored index of an app on a subsequent page.
struct ContinuousGrid {
    let pages: [Page]

    func location(of index: Int) -> IndexPath? {
        guard index >= 0 else { return nil }
        var remaining = index
        for (section, page) in pages.enumerated() {
            if remaining < page.count { return IndexPath(item: remaining, section: section) }
            remaining -= page.count
        }
        return nil
    }

    func index(of location: IndexPath) -> Int? {
        guard pages.indices.contains(location.section),
              pages[location.section].items.indices.contains(location.item) else { return nil }
        return pages.prefix(location.section).reduce(location.item) { $0 + $1.count }
    }

    func index(ofID id: String) -> Int? {
        var start = 0
        for page in pages {
            if let index = page.items.firstIndex(where: { $0.id == id }) { return start + index }
            start += page.count
        }
        return nil
    }

    static func reordered(pages: [Page], source: String, target: String) -> [Page]? {
        let grid = Self(pages: pages)
        guard let from = grid.index(ofID: source), let to = grid.index(ofID: target), from != to else { return nil }
        var items = pages.flatMap(\.items)
        if items[to].isVacant {
            items.swapAt(from, to)
        } else {
            let moving = items.remove(at: from)
            items.insert(moving, at: to)
        }
        var offset = 0
        return pages.map { page in
            defer { offset += page.count }
            return Page(id: page.id, items: Array(items[offset..<(offset + page.count)]))
        }
    }
}

extension GridGeometry {
    func continuous(itemCount: Int) -> Self {
        Self(columns: columns, rows: max(1, (itemCount + columns - 1) / columns),
             iconSize: iconSize, cellWidth: cellWidth, interitemSpacing: interitemSpacing,
             lineSpacing: lineSpacing, horizontalInset: horizontalInset, topInset: topInset,
             verticalPadding: verticalPadding, labelSpacing: labelSpacing)
    }

    func firstVisibleItem(offset: CGFloat) -> Int {
        let row = max(0, (offset - topInset + itemHeight / 2) / (itemHeight + lineSpacing))
        return Int(row) * columns
    }
}

/// Keep high-frequency wheel samples out of the launcher view's observation
/// graph. Only the scroll view observes programmatic position changes.
@MainActor @Observable
final class GridScrollState {
    var position = ScrollPosition(edge: .top)
    var fadeTop = false
    var fadeBottom = false
    @ObservationIgnored var offset: CGFloat = 0
    @ObservationIgnored var limit: CGFloat = 0
    @ObservationIgnored var panOrigin: CGFloat?
    @ObservationIgnored var viewport: CGFloat = 0

    func scroll(to y: CGFloat) {
        let clamped = min(limit, max(0, y))
        position.scrollTo(y: clamped)
    }

    func reset() {
        panOrigin = nil
        offset = 0
        position.scrollTo(edge: .top)
    }

    func pan(_ translation: CGFloat) {
        guard let panOrigin else { return }
        scroll(to: panOrigin - translation)
    }
}

struct ContinuousScrollView<Content: View>: View {
    @Bindable var state: GridScrollState
    let selectedID: String?
    var onScroll: (CGFloat) -> Void = { _ in }
    var onManualScroll: () -> Void = {}
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.vertical, content: content)
                .scrollBounceBehavior(.basedOnSize)
                .scrollPosition($state.position)
                .onScrollGeometryChange(for: ScrollSample.self) { geometry in
                    ScrollSample(offset: geometry.contentOffset.y,
                                 viewport: geometry.containerSize.height,
                                 limit: max(0, geometry.contentSize.height - geometry.containerSize.height))
                } action: { _, sample in
                    state.offset = sample.offset
                    state.viewport = sample.viewport
                    state.limit = sample.limit
                    state.fadeTop = sample.offset > 1
                    state.fadeBottom = sample.offset < sample.limit - 1
                    onScroll(sample.offset)
                }
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting { onManualScroll() }
                }
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [state.fadeTop ? .clear : .black, .black],
                                       startPoint: .top, endPoint: .bottom).frame(height: 14)
                        Color.black
                        LinearGradient(colors: [.black, state.fadeBottom ? .clear : .black],
                                       startPoint: .top, endPoint: .bottom).frame(height: 14)
                    }
                }
                .onChange(of: selectedID) { _, id in
                    if let id { reader.scrollTo(id) }
                }
        }
    }

    private struct ScrollSample: Equatable {
        let offset: CGFloat
        let viewport: CGFloat
        let limit: CGFloat
    }
}
