import Foundation

/// A catalog refresh updates the occupants of saved slots. Only apps with no
/// saved slot participate in automatic grouping and sorting.
enum CatalogGrouping {
    struct Refresh {
        var pages: [Page]
        var discovered: [AppItem]
        var changedFolders: Set<UUID>
    }

    static func refresh(_ saved: [Page], from scan: AppCatalogSnapshot, capacity: Int,
                        hidden: Set<String>, excluded: Set<String>) -> Refresh {
        var known = Set<String>()
        var folderLocations = [UUID: (page: Int, slot: Int)]()
        // Older layouts may still contain hidden icons occupying invisible slots.
        let retained = GridLayoutEditor.removing(hidden.union(scan.removedIDs), from: saved)
        var changedFolders = retained.changedFolders
        func updated(_ original: AppItem) -> AppItem {
            known.insert(original.id)
            guard var fresh = scan.apps[original.id] else {
                // Its directory was unavailable or its bundle is still present.
                var unavailable = original
                unavailable.isHidden = true
                return unavailable
            }
            fresh.lastSeenAt = original.lastSeenAt
            return fresh
        }
        var pages = retained.pages.enumerated().map { pageIndex, page in
            Page(id: page.id, items: page.items.enumerated().map { slot, item -> GridItem in
                switch item {
                case .app(let app):
                    return .app(updated(app))
                case .folder(var folder):
                    folderLocations[folder.id] = (pageIndex, slot)
                    let children = folder.children.map(updated)
                    if children != folder.children { changedFolders.insert(folder.id) }
                    folder.children = children
                    return .folder(folder)
                }
            })
        }
        let additions = scan.ordered.filter {
            !$0.isHidden && !hidden.contains($0.id) && known.insert($0.id).inserted
        }
        var loose = Dictionary(uniqueKeysWithValues: additions.map { ($0.id, $0) })
        var appended = [GridItem]()
        for group in scan.orderedFolders {
            let location = folderLocations[group.id]
            var folder = location.flatMap { pages[$0.page].items[$0.slot].folder }
                ?? FolderItem(id: group.id, name: group.name)
            let available = max(0, FolderItem.maxChildren - folder.children.count)
            let children = group.children.compactMap { excluded.contains($0.id) ? nil : loose[$0.id] }
                .prefix(available)
            guard !children.isEmpty, location != nil || children.count > 1 else { continue }
            folder.children.append(contentsOf: children)
            for child in children { loose.removeValue(forKey: child.id) }
            if let location {
                pages[location.page].items[location.slot] = .folder(folder)
                changedFolders.insert(folder.id)
            } else {
                appended.append(.folder(folder))
            }
        }
        appended.append(contentsOf: loose.values.map(GridItem.app))
        // Never insert a system page before user pages or fill earlier partial
        // pages: both would move existing apps in the continuous layout.
        let limit = max(1, capacity)
        for item in appended.sorted(by: CatalogOrder.older) {
            if pages.isEmpty || pages[pages.count - 1].count >= limit { pages.append(Page()) }
            pages[pages.count - 1].items.append(item)
        }
        return Refresh(pages: pages, discovered: additions, changedFolders: changedFolders)
    }
}
