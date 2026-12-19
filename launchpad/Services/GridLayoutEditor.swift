//
//  GridLayoutEditor.swift
//  OrbitPad
//
//  Pure, atomic layout mutations used by drag and drop. Each operation works
//  on a copy and returns a complete result, so a rejected drop cannot leave the
//  live grid half-mutated.
//

import Foundation

struct GridLayoutEditor {
    /// Close gaps only in the affected page or folder. A partial page is a
    /// user-defined boundary, so never borrow icons from the following page.
    static func removing(_ ids: Set<String>, from pages: [Page]) -> (pages: [Page], changedFolders: Set<UUID>) {
        guard !ids.isEmpty else { return (pages, []) }
        var changed = Set<UUID>()
        var result = pages.compactMap { page -> Page? in
            let items = page.items.compactMap { item -> GridItem? in
                switch item {
                case .app(let app):
                    return ids.contains(app.id) ? nil : item
                case .folder(var folder):
                    let count = folder.children.count
                    folder.children.removeAll { ids.contains($0.id) }
                    guard folder.children.count != count else { return item }
                    changed.insert(folder.id)
                    return folder.children.isEmpty ? nil : .folder(folder)
                }
            }
            return items.isEmpty ? nil : Page(id: page.id, items: items)
        }
        if result.isEmpty { result = [Page(id: pages.first?.id ?? UUID())] }
        return (result, changed)
    }

    static func canAppendDragPage(to pages: [Page], moving id: String) -> Bool {
        guard let last = pages.last, !last.items.isEmpty else { return false }
        return last.count > 1 || last.items.first?.id != id
    }

    static func reorderedChildren(_ children: [AppItem], moving id: String, to index: Int) -> [AppItem]? {
        guard children.indices.contains(index), let source = children.firstIndex(where: { $0.id == id }) else {
            return nil
        }
        var result = children
        if result[index].isHidden {
            result.swapAt(source, index)
            return result
        }
        let moving = result.remove(at: source)
        result.insert(moving, at: index)
        return result
    }

    struct MergeResult {
        let pages: [Page]
        let folderId: UUID
    }

    struct EjectionResult {
        let pages: [Page]
        let app: AppItem
        let folderId: UUID
    }

    static func reordered(
        pages: [Page],
        droppedId: String,
        targetId: String,
        capacity: Int = 35
    ) -> [Page]? {
        guard let source = locate(droppedId, in: pages),
              let target = locate(targetId, in: pages),
              source != target else { return nil }

        var result = pages
        if pages[target.page].items[target.slot].isVacant {
            result[target.page].items[target.slot] = pages[source.page].items[source.slot]
            result[source.page].items[source.slot] = pages[target.page].items[target.slot]
            return result
        }
        let moving = result[source.page].items.remove(at: source.slot)
        let targetSlot = min(target.slot, result[target.page].items.count)
        result[target.page].items.insert(moving, at: targetSlot)
        // On a full page, exchange the trailing item with the vacancy.
        // No sixth row, hidden icon, or reshuffle of unrelated pages.
        if source.page != target.page, result[target.page].items.count > max(1, capacity) {
            let displaced = result[target.page].items.removeLast()
            result[source.page].items.insert(displaced, at: source.slot)
        }
        return result
    }

    static func movedToPage(
        pages: [Page],
        droppedId: String,
        destinationPage: Int,
        capacity: Int
    ) -> [Page]? {
        guard let source = locate(droppedId, in: pages),
              pages.indices.contains(destinationPage) else { return nil }

        let destinationCount = pages[destinationPage].items.count
            - (source.page == destinationPage ? 1 : 0)
        guard destinationCount < max(1, capacity) else { return nil }

        var result = pages
        let moving = result[source.page].items.remove(at: source.slot)
        result[destinationPage].items.append(moving)
        return result
    }

    static func mergedApp(
        pages: [Page],
        droppedId: String,
        targetId: String,
        folderName: String,
        insertionIndex: Int? = nil
    ) -> MergeResult? {
        guard droppedId != targetId, let source = locate(droppedId, in: pages),
              locate(targetId, in: pages) != nil,
              case .app(let movedApp) = pages[source.page].items[source.slot] else {
            return nil
        }

        var result = pages
        result[source.page].items.remove(at: source.slot)
        guard let adjustedTarget = locate(targetId, in: result) else { return nil }

        switch result[adjustedTarget.page].items[adjustedTarget.slot] {
        case .app(let host):
            let folder = FolderItem(name: folderName, children: [host, movedApp])
            result[adjustedTarget.page].items[adjustedTarget.slot] = .folder(folder)
            return MergeResult(pages: result, folderId: folder.id)

        case .folder(var folder):
            guard !folder.isFull,
                  !folder.children.contains(where: { $0.id == movedApp.id }) else {
                return nil
            }
            let index = insertionIndex ?? folder.children.count
            guard (0...folder.children.count).contains(index) else { return nil }
            folder.children.insert(movedApp, at: index)
            result[adjustedTarget.page].items[adjustedTarget.slot] = .folder(folder)
            return MergeResult(pages: result, folderId: folder.id)
        }
    }

    static func ejectedApp(
        pages: [Page],
        folderId: UUID,
        childId: String,
        destinationPage: Int,
        capacity: Int
    ) -> EjectionResult? {
        guard let folderLocation = locate(folderId: folderId, in: pages),
              case .folder(var folder) = pages[folderLocation.page].items[folderLocation.slot],
              let childIndex = folder.children.firstIndex(where: { $0.id == childId }) else {
            return nil
        }

        var result = pages
        let app = folder.children.remove(at: childIndex)
        if folder.children.isEmpty {
            result[folderLocation.page].items.remove(at: folderLocation.slot)
        } else if folder.children.count == 1, let remainingApp = folder.children.first {
            result[folderLocation.page].items[folderLocation.slot] = .app(remainingApp)
        } else {
            result[folderLocation.page].items[folderLocation.slot] = .folder(folder)
        }

        append(
            .app(app),
            to: &result,
            startingAt: destinationPage,
            capacity: capacity
        )
        return EjectionResult(pages: result, app: app, folderId: folderId)
    }

    private static func append(
        _ item: GridItem,
        to pages: inout [Page],
        startingAt preferredPage: Int,
        capacity: Int
    ) {
        guard !pages.isEmpty else {
            pages = [Page(items: [item])]
            return
        }

        let start = min(max(0, preferredPage), pages.count - 1)
        let pageCapacity = max(1, capacity)
        if let destination = (start..<pages.count).first(where: {
            pages[$0].items.count < pageCapacity
        }) {
            pages[destination].items.append(item)
        } else {
            pages.append(Page(items: [item]))
        }
    }

    private struct Location: Equatable {
        let page: Int
        let slot: Int
    }

    private static func locate(_ itemId: String, in pages: [Page]) -> Location? {
        for (pageIndex, page) in pages.enumerated() {
            if let slotIndex = page.items.firstIndex(where: { $0.id == itemId }) {
                return Location(page: pageIndex, slot: slotIndex)
            }
        }
        return nil
    }

    private static func locate(folderId: UUID, in pages: [Page]) -> Location? {
        for (pageIndex, page) in pages.enumerated() {
            for (slotIndex, item) in page.items.enumerated() {
                if case .folder(let folder) = item, folder.id == folderId {
                    return Location(page: pageIndex, slot: slotIndex)
                }
            }
        }
        return nil
    }
}
