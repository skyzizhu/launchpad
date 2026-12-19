import Foundation

/// Initial sorting is only used for a new or explicitly reset layout.
/// Refreshes preserve the user's slots via CatalogGrouping.refresh.
enum CatalogLayout {
    static func initialPages(from scan: AppCatalogSnapshot, hidden: Set<String>, capacity: Int) -> [Page] {
        var system: [GridItem] = []
        var user: [GridItem] = []
        var grouped = Set<String>()

        func visible(_ app: AppItem) -> Bool { !app.isHidden && !hidden.contains(app.id) }

        for folder in scan.orderedFolders {
            let children = Array(folder.children.lazy.filter(visible).prefix(FolderItem.maxChildren))
            guard children.count > 1 else { continue }
            grouped.formUnion(children.map(\.id))
            let item = GridItem.folder(FolderItem(id: folder.id, name: folder.name, children: children))
            if folder.isSystemGroup { system.append(item) } else { user.append(item) }
        }
        for app in scan.ordered where visible(app) && !grouped.contains(app.id) {
            if app.isSystemApp { system.append(.app(app)) } else { user.append(.app(app)) }
        }

        // Transliteration is costly. Compute each key once instead of twice per comparison.
        let sorted = system.map { (item: $0, key: sortKey($0.displayName)) }.sorted { lhs, rhs in
            if lhs.key != rhs.key { return lhs.key < rhs.key }
            return lhs.item.displayName.localizedStandardCompare(rhs.item.displayName) == .orderedAscending
        }
        let pages = paginate(sorted.map(\.item), capacity: capacity)
            + paginate(user.sorted(by: CatalogOrder.older), capacity: capacity)
        return pages.isEmpty ? [Page()] : pages
    }

    /// Append overflow from older grids without repacking existing pages.
    static func repairOverflow(in pages: inout [Page], capacity: Int) {
        let limit = max(1, capacity)
        var overflow = [GridItem]()
        for index in pages.indices where pages[index].count > limit {
            overflow.append(contentsOf: pages[index].items.dropFirst(limit))
            pages[index].items.removeSubrange(limit...)
        }
        if !overflow.isEmpty { pages.append(contentsOf: paginate(overflow, capacity: limit)) }
        if pages.isEmpty { pages = [Page()] }
    }

    private static func paginate(_ items: [GridItem], capacity: Int) -> [Page] {
        let limit = max(1, capacity)
        return stride(from: 0, to: items.count, by: limit).map { start in
            Page(items: Array(items[start...].prefix(limit)))
        }
    }

    private static func sortKey(_ value: String) -> String {
        let latin = value.applyingTransform(.toLatin, reverse: false) ?? value
        return latin
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
            .filter { $0.isLetter || $0.isNumber }
            .lowercased()
    }
}
