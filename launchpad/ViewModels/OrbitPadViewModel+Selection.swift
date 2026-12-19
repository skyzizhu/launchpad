import AppKit

extension OrbitPadViewModel {
    nonisolated static func keyboardPageTarget(
        currentPage: Int,
        pendingTarget: Int?,
        pageCount: Int,
        step: Int
    ) -> Int {
        guard pageCount > 0 else { return 0 }
        let base = pendingTarget ?? currentPage
        return min(max(0, base + step), pageCount - 1)
    }

    // MARK: - Selection / keyboard nav

    func moveSelection(direction: MoveDirection, continuous: Bool = false) {
        if !searchQuery.isEmpty {
            moveSearchSelection(direction: direction)
            return
        }
        if continuous {
            let grid = ContinuousGrid(pages: pages)
            let items = pages.flatMap(\.items)
            let next = Self.nextGridItemIndex(
                current: selection.flatMap { grid.index(of: $0) }, count: items.count,
                columns: geometry.columns, direction: direction, start: firstVisibleIndex,
                selectable: { !items[$0].isVacant }
            )
            selection = next.flatMap { grid.location(of: $0) }
            return
        }
        guard pages.indices.contains(currentPage) else {
            selection = nil
            return
        }

        let currentIndex = selection?.section == currentPage ? selection?.item : nil
        guard let nextIndex = Self.nextGridItemIndex(
            current: currentIndex,
            count: pages[currentPage].items.count,
            columns: geometry.columns,
            direction: direction,
            selectable: { !pages[currentPage].items[$0].isVacant }
        ) else {
            selection = nil
            return
        }
        selection = IndexPath(item: nextIndex, section: currentPage)
    }

    enum MoveDirection {
        case left, right, up, down

        // Grid indices follow reading order. Arrow keys follow the screen.
        init?(keyCode: Int, rightToLeft: Bool) {
            switch keyCode {
            case 123: self = rightToLeft ? .right : .left
            case 124: self = rightToLeft ? .left : .right
            case 125: self = .down
            case 126: self = .up
            default: return nil
            }
        }
    }

    /// Move the explicit keyboard highlight through search results. Search
    /// starts without a highlighted item, so the first Tab selects item zero.
    func advanceSearchSelection(reverse: Bool = false) {
        guard !searchQuery.isEmpty else { return }
        selection = Self.nextSearchSelection(
            current: selection,
            count: searchResults.count,
            reverse: reverse
        )
    }

    nonisolated static func nextSearchSelection(
        current: IndexPath?,
        count: Int,
        reverse: Bool
    ) -> IndexPath? {
        guard count > 0 else { return nil }
        guard let current, current.section == 0, (0..<count).contains(current.item) else {
            return IndexPath(item: reverse ? count - 1 : 0, section: 0)
        }
        let next = reverse
            ? (current.item - 1 + count) % count
            : (current.item + 1) % count
        return IndexPath(item: next, section: 0)
    }

    nonisolated static func nextGridItemIndex(
        current: Int?,
        count: Int,
        columns: Int,
        direction: MoveDirection,
        start: Int = 0,
        selectable: (Int) -> Bool = { _ in true }
    ) -> Int? {
        guard count > 0 else { return nil }
        guard let current, (0..<count).contains(current), selectable(current) else {
            let first = min(max(0, start), count - 1)
            return (first..<count).first(where: selectable) ?? (0..<first).last(where: selectable)
        }
        let step = switch direction {
        case .left: -1
        case .right: 1
        case .up: -max(1, columns)
        case .down: max(1, columns)
        }
        var index = current
        while true {
            let next = min(count - 1, max(0, index + step))
            if next == index { return current }
            if selectable(next) { return next }
            index = next
        }
    }

    private func moveSearchSelection(direction: MoveDirection) {
        guard let next = Self.nextGridItemIndex(
            current: selection?.section == 0 ? selection?.item : nil,
            count: searchResults.count,
            columns: geometry.columns,
            direction: direction
        ) else {
            selection = nil
            return
        }
        selection = IndexPath(item: next, section: 0)
    }
}
