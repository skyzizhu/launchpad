import SwiftUI

/// A gesture owns a private projection. The catalog and the saved layout never
/// see temporary pages, displaced neighbors or a provisional folder child.
@MainActor @Observable
final class GridDragOperation {
    struct Result {
        let pages: [Page]
        let page: Int
        let folderID: UUID?
        let ejectedID: String?
    }

    enum Placement: Equatable {
        case original
        case slot(String)
        case end(Int)
        case merge(String, Int?)
        case child(UUID, Int)
    }

    let item: GridItem
    let original: [Page]
    let sourcePage: Int
    let vertical: Bool
    let capacity: Int
    private(set) var pages: [Page]
    var page: Int
    private(set) var children: [AppItem]?
    @ObservationIgnored private var base: [Page]
    @ObservationIgnored private var folder: FolderItem?
    @ObservationIgnored private var ejectedID: String?
    @ObservationIgnored private var previewPlacement: Placement = .original
    @ObservationIgnored private var lastSlot: Int?
    @ObservationIgnored private var anchor: CGPoint?
    @ObservationIgnored private(set) var springTarget: String?

    var isInSourceGrid: Bool {
        page == sourcePage && springTarget == nil && ejectedID == nil
    }

    init(item: GridItem, pages: [Page], page: Int, folder: FolderItem? = nil,
         vertical: Bool = false, capacity: Int = 35) {
        self.item = item
        self.original = pages
        self.base = pages
        self.pages = pages
        self.sourcePage = page
        self.page = page
        self.folder = folder
        self.vertical = vertical
        self.capacity = capacity
    }

    func homeTarget(point: CGPoint, pointerX: CGFloat? = nil, width: CGFloat, geometry: GridGeometry,
                    previous: GridDragDestination, scrolling: Bool, releasing: Bool = false) -> GridDragDestination {
        guard base.indices.contains(page) else { return .inactive }
        let zone = min(64, max(24, width * 0.04))
        let edgeX = pointerX ?? point.x
        let step = edgeX < zone ? -1 : (edgeX > width - zone ? 1 : 0)
        let next = page + step
        if !vertical, step != 0, base.indices.contains(next) ||
            (next == base.count && GridLayoutEditor.canAppendDragPage(to: base, moving: item.id)) {
            lastSlot = nil
            return .edge(next)
        }

        let count = vertical ? base.reduce(0) { $0 + $1.count } : base[page].count
        let grid = vertical ? geometry.continuous(itemCount: count) : geometry
        lastSlot = grid.slot(at: point, keeping: lastSlot)
        guard let slot = lastSlot else { return .inactive }
        if slot >= count {
            if !vertical { return .blank(page) }
            guard let last = base.last(where: { !$0.items.isEmpty })?.items.last else { return .inactive }
            return last.id == item.id ? .origin : .reorder(last.id)
        }
        let path = vertical ? ContinuousGrid(pages: base).location(of: slot) : IndexPath(item: slot, section: page)
        guard let path, pages.indices.contains(path.section),
              pages[path.section].items.indices.contains(path.item) else { return .inactive }
        return GridDropPolicy.destination(moving: item, original: base[path.section].items[path.item],
                                          visible: pages[path.section].items[path.item], point: point,
                                          zone: grid.mergeZone(at: slot), previous: previous, scrolling: scrolling,
                                          releasing: releasing)
    }

    func folderTarget(point: CGPoint, iconCenter: CGPoint? = nil, metrics: FolderPanelMetrics, folderPage: Int,
                      offset: CGFloat, rtl: Bool, releasing: Bool = false) -> GridDragDestination {
        guard folder != nil else { return .inactive }
        if let anchor {
            // A folder may open away from the pointer. A stationary drop appends.
            if hypot(point.x - anchor.x, point.y - anchor.y) <= 9 { return .origin }
            self.anchor = nil
        }
        let rect = metrics.panelRect
        guard rect.insetBy(dx: -8, dy: -8).contains(point) else { return .eject }
        let edge = min(38, metrics.horizontalPadding)
        let x = rtl ? 2 * rect.midX - point.x : point.x
        let step = x < rect.minX + edge ? -1 : (x > rect.maxX - edge ? 1 : 0)
        // Releasing before the edge dwell completes should use the visible
        // page's nearest slot, without triggering a turn or cancelling the drop.
        if !releasing, !vertical, step != 0, (0..<metrics.pageCount).contains(folderPage + step) {
            lastSlot = nil
            return .folderEdge(folderPage + step)
        }
        // The pointer drives edge actions, while the lifted icon determines
        // the slot, even when it was picked up by its label.
        let center = iconCenter.flatMap { rect.contains($0) ? $0 : nil } ?? point
        lastSlot = metrics.dropIndex(at: center, page: folderPage, vertical: vertical,
                                     offset: offset, rtl: rtl, keeping: lastSlot)
        return lastSlot.map(GridDragDestination.folderSlot) ?? .inactive
    }

    func preparePage(_ next: Int) -> Bool {
        guard !vertical, abs(next - page) == 1 else { return false }
        if next == base.count, GridLayoutEditor.canAppendDragPage(to: base, moving: item.id) {
            base.append(Page())
        }
        guard base.indices.contains(next) else { return false }
        resetProjection()
        return true
    }

    func enterFolder(_ target: String, at point: CGPoint) -> FolderItem? {
        guard folder == nil, let app = item.app,
              var host = base.lazy.flatMap(\.items).first(where: { $0.id == target })?.folder,
              !host.isFull, !host.children.contains(where: { $0.id == app.id }) else { return nil }
        host.children.append(app)
        folder = host
        springTarget = target
        anchor = point
        lastSlot = nil
        return host
    }

    /// Exiting a spring-loaded folder merely cancels the proposed insertion.
    /// Exiting the source folder creates a new working base, never a disk write.
    func leaveFolder() -> Bool {
        guard let folder, let app = item.app else { return false }
        if springTarget == nil {
            guard let source = base.firstIndex(where: { $0.items.contains { $0.folder?.id == folder.id } }),
                  let result = GridLayoutEditor.ejectedApp(pages: base, folderId: folder.id, childId: app.id,
                                                            destinationPage: source, capacity: capacity) else { return false }
            base = result.pages
            ejectedID = app.id
            if !vertical { page = source }
        }
        self.folder = nil
        children = nil
        anchor = nil
        springTarget = nil
        resetProjection()
        return true
    }

    private func resetProjection() {
        previewPlacement = .original
        lastSlot = nil
        pages = base
    }

    func preview(_ target: GridDragDestination) {
        if case .folderSlot(let index) = target, let folder, let app = item.app {
            children = GridLayoutEditor.reorderedChildren(folder.children, moving: app.id, to: index)
            return
        }
        let placement: Placement
        switch target {
        case .blank(let page): placement = .end(page)
        case .reorder(let id): placement = .slot(id)
        case .hover(let id, let insertion, _):
            // A reversal can put the pointer over the displaced neighbor itself.
            // Restore it only when hovering its vacancy, never move it out
            // from under the pointer while the merge timer is running.
            guard insertion == id, previewPlacement == .slot(id) || previewPlacement == .end(page) else { return }
            placement = .original
        default: placement = .original
        }
        guard placement != previewPlacement, let projection = project(placement, folderName: "") else { return }
        previewPlacement = placement
        pages = projection.pages
    }

    func placement(for target: GridDragDestination, armed: Bool) -> Placement? {
        if let folder {
            let index: Int
            switch target {
            case .folderSlot(let slot): index = slot
            case .origin where springTarget != nil: index = folder.children.count - 1
            default: return nil
            }
            if let springTarget { return .merge(springTarget, index) }
            return .child(folder.id, index)
        }
        switch target {
        case .merge(let id): return .merge(id, nil)
        case .hover(let id, _, let existing) where existing || armed: return .merge(id, nil)
        case .hover(_, let insertion, _):
            guard let insertion, insertion != item.id else { return .original }
            return .slot(insertion)
        case .reorder(let id): return .slot(id)
        case .blank(let page): return .end(page)
        case .origin: return .original
        case .edge, .inactive:
            guard !vertical, page != sourcePage, base.indices.contains(page) else {
                return ejectedID == nil ? nil : .original
            }
            let items = base[page].items
            if items.count >= capacity, let neighbor = page > sourcePage ? items.first : items.last {
                return .slot(neighbor.id)
            }
            return .end(page)
        default: return nil
        }
    }

    private func project(_ placement: Placement, folderName: String) -> (pages: [Page], folderID: UUID?)? {
        switch placement {
        case .original: return (base, nil)
        case .slot(let id):
            let reordered = vertical
                ? ContinuousGrid.reordered(pages: base, source: item.id, target: id)
                : GridLayoutEditor.reordered(pages: base, droppedId: item.id, targetId: id, capacity: capacity)
            return reordered.map { ($0, nil) }
        case .end(let index):
            return GridLayoutEditor.movedToPage(pages: base, droppedId: item.id, destinationPage: index,
                                                capacity: capacity).map { ($0, nil) }
        case .merge(let target, let index):
            return GridLayoutEditor.mergedApp(pages: base, droppedId: item.id, targetId: target,
                                              folderName: folderName, insertionIndex: index).map { ($0.pages, $0.folderId) }
        case .child(let id, let index):
            guard let app = item.app, let folder, folder.id == id,
                  let ordered = GridLayoutEditor.reorderedChildren(folder.children, moving: app.id, to: index),
                  let section = base.firstIndex(where: { $0.items.contains { $0.folder?.id == id } }),
                  let slot = base[section].items.firstIndex(where: { $0.folder?.id == id }) else { return nil }
            var result = base
            result[section].items[slot] = .folder(FolderItem(id: id, name: folder.name, children: ordered))
            return (result, id)
        }
    }

    func result(for placement: Placement, folderName: String) -> Result? {
        guard let projection = project(placement, folderName: folderName) else { return nil }
        let final = projection.pages.filter { !$0.items.isEmpty }
        guard !final.isEmpty, final.allSatisfy({ $0.count <= capacity }) else { return nil }
        let destination = final.firstIndex { page in
            page.items.contains { entry in
                if let id = projection.folderID { return entry.folder?.id == id }
                return entry.id == item.id
            }
        }
        guard let destination else { return nil }
        return Result(pages: final, page: vertical ? min(sourcePage, final.count - 1) : destination,
                      folderID: projection.folderID, ejectedID: ejectedID)
    }
}
