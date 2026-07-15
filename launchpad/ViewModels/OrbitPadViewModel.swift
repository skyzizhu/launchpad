//
//  OrbitPadViewModel.swift
//  OrbitPad
//
//  Bridges the catalog/layout services with the SwiftUI layer. Owns the live
//  page array, search state, drag state and folder presentation state.
//

import AppKit
import Combine
import Foundation
import OSLog

@MainActor
final class OrbitPadViewModel: ObservableObject {

    // MARK: - Published UI state

    /// Pages currently shown in the grid. Each element is one full screen.
    @Published private(set) var pages: [Page] = []
    /// Currently visible page index (drives the horizontal pager).
    @Published var currentPage: Int = 0
    /// Live search query.
    @Published var searchQuery: String = ""
    /// Flat search results, computed from the query.
    @Published private(set) var searchResults: [GridItem] = []
    /// True while icons should wiggle (edit mode).
    @Published var isEditing: Bool = false
    /// The folder currently open in the expanded view, if any.
    @Published var openFolder: FolderItem? = nil
    /// Index path of the keyboard-selected cell, if any.
    @Published var selection: IndexPath? = nil
    /// Grid geometry for the active screen.
    @Published var geometry: GridGeometry = .resolve(for: .init(width: 1280, height: 800))
    /// True during the initial background scan.
    @Published var isLoading: Bool = true

    // MARK: - Services

    private let catalog = AppCatalogService()
    private let repository = LayoutRepository.shared
    private let log = Logger(subsystem: "com.iashes.orbitpad", category: "ViewModel")

    /// The canonical catalog, used for refresh + merge. Keyed by app id.
    private var catalogById: [String: AppItem] = [:]
    /// Last persisted layout. Mutated in-memory and saved on change.
    private var layout: LayoutState = .empty
    private var isCatalogRefreshInFlight = false
    private var latestSnapshot: AppCatalogSnapshot?
    private var lastCatalogRefreshAt: Date = .distantPast
    private let catalogRefreshInterval: TimeInterval = 8
    private var dragReorderBaseline: [Page]?
    private var dragReorderItemId: String?
    private var dragReorderTargetId: String?

    init() {}

    // MARK: - Boot

    /// Load persisted layout immediately, then merge in fresh scan results.
    func bootstrap() async {
        layout = await repository.load()
        let shouldGenerateInitialLayout = isPristine(layout)
        pages = shouldGenerateInitialLayout ? [] : layout.pages
        currentPage = min(layout.lastSelectedPage, max(0, pages.count - 1))
        isLoading = true

        let snapshot = await catalog.scan()
        lastCatalogRefreshAt = Date()
        latestSnapshot = snapshot
        catalogById = snapshot.apps
        if shouldGenerateInitialLayout {
            buildInitialLayout(from: snapshot)
        } else {
            merge(scan: snapshot)
        }
        isLoading = false
    }

    func refreshCatalog(force: Bool = false) async {
        guard !isCatalogRefreshInFlight else { return }
        guard force || Date().timeIntervalSince(lastCatalogRefreshAt) >= catalogRefreshInterval else { return }
        isCatalogRefreshInFlight = true
        defer { isCatalogRefreshInFlight = false }

        let snapshot = await catalog.scan()
        lastCatalogRefreshAt = Date()
        latestSnapshot = snapshot
        catalogById = snapshot.apps
        merge(scan: snapshot)
        if !searchQuery.isEmpty {
            updateSearch()
        }
    }

    // MARK: - Scan merge

    /// Reconcile persisted layout with freshly scanned apps:
    ///  - drop apps that have been missing for two consecutive scans
    ///  - mark currently-missing apps with a placeholder
    ///  - append newly discovered apps to the last page with room
    private func merge(scan: AppCatalogSnapshot) {
        let now = Date()

        // 1) Refresh existing references and prune long-missing apps.
        for pageIndex in pages.indices {
            pages[pageIndex].items = pages[pageIndex].items.compactMap { item in
                switch item {
                case .app(var app):
                    if let fresh = scan.apps[app.id] {
                        app.bundleURL = fresh.bundleURL
                        app.displayName = fresh.displayName
                        app.lastSeenAt = now
                        return .app(app)
                    } else {
                        guard app.lastSeenAt != .distantPast else { return nil }
                        app.lastSeenAt = .distantPast
                        return .app(app)
                    }
                case .folder(var folder):
                    folder.children = folder.children.compactMap { child in
                        var c = child
                        if let fresh = scan.apps[c.id] {
                            c.bundleURL = fresh.bundleURL
                            c.displayName = fresh.displayName
                            c.lastSeenAt = now
                            return c
                        }
                        guard c.lastSeenAt != .distantPast else { return nil }
                        c.lastSeenAt = .distantPast
                        return c
                    }
                    return folder.children.isEmpty ? nil : .folder(folder)
                }
            }
        }

        // 2) Discover apps not yet in any page/folder. Catalog folders are only
        // used for a pristine first layout; after that the user's page/folder
        // choices are the source of truth and must not be rebuilt by refreshes.
        let knownIds = Set(collectAllAppIds())
        let newApps = scan.ordered.filter {
            !knownIds.contains($0.id)
                && !$0.isHidden
                && !layout.hiddenBundleIdentifiers.contains($0.bundleIdentifier)
        }
        for app in newApps {
            append(app: .app(app))
        }

        // 3) Drop trailing empty pages (keep at least one).
        while pages.count > 1, pages.last?.items.isEmpty == true {
            pages.removeLast()
        }

        commitLayout()
    }

    private func buildInitialLayout(from scan: AppCatalogSnapshot) {
        let hidden = layout.hiddenBundleIdentifiers
        let catalogFolders = scan.orderedFolders
            .map { folder -> GridItem? in
                let children = Array(folder.children.filter {
                    !$0.isHidden && !hidden.contains($0.bundleIdentifier)
                }.prefix(FolderItem.maxChildren))
                guard children.count > 1 else { return nil }
                return .folder(FolderItem(id: folder.id, name: folder.name, children: children))
            }
            .compactMap { $0 }

        let groupedIds = Set(catalogFolders.flatMap { item -> [String] in
            guard case .folder(let folder) = item else { return [] }
            return folder.children.map(\.id)
        })

        let looseApps = scan.ordered.filter {
            !$0.isHidden
                && !hidden.contains($0.bundleIdentifier)
                && !groupedIds.contains($0.id)
        }

        let systemItems = (catalogFolders.filter { item in
            guard case .folder(let folder) = item else { return false }
            return folder.children.allSatisfy(\.isSystemApp)
        } + looseApps.filter(\.isSystemApp).map(GridItem.app))
            .sorted(by: initialLayoutSort)

        let userItems = (catalogFolders.filter { item in
            guard case .folder(let folder) = item else { return false }
            return !folder.children.allSatisfy(\.isSystemApp)
        } + looseApps.filter { !$0.isSystemApp }.map(GridItem.app))
            .sorted(by: initialLayoutSort)

        pages = paginate(systemItems)
        if !userItems.isEmpty {
            pages.append(contentsOf: paginate(userItems))
        }
        if pages.isEmpty { pages = [Page()] }
        currentPage = 0
        commitLayout()
    }

    private func initialLayoutSort(_ lhs: GridItem, _ rhs: GridItem) -> Bool {
        let left = Self.initialLayoutSortKey(lhs.displayName)
        let right = Self.initialLayoutSortKey(rhs.displayName)
        if left == right {
            return lhs.displayName.localizedStandardCompare(rhs.displayName) == .orderedAscending
        }
        return left < right
    }

    private nonisolated static func initialLayoutSortKey(_ value: String) -> String {
        let latin = value.applyingTransform(.toLatin, reverse: false) ?? value
        return latin
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
            .filter { $0.isLetter || $0.isNumber }
            .lowercased()
    }

    private func paginate(_ items: [GridItem]) -> [Page] {
        guard !items.isEmpty else { return [] }
        let cap = max(1, geometry.capacity)
        return stride(from: 0, to: items.count, by: cap).map { start in
            let end = min(start + cap, items.count)
            return Page(items: Array(items[start..<end]))
        }
    }

    private func isPristine(_ state: LayoutState) -> Bool {
        state.hiddenBundleIdentifiers.isEmpty
            && state.lastSelectedPage == 0
            && state.pages.allSatisfy { $0.items.isEmpty }
    }

    /// Collect every app id currently visible (loose or inside a folder).
    private func collectAllAppIds() -> [String] {
        pages.flatMap { page in
            page.items.flatMap { item -> [String] in
                switch item {
                case .app(let app): return [app.id]
                case .folder(let folder): return folder.children.map(\.id)
                }
            }
        }
    }

    // MARK: - Mutation helpers

    /// Append a grid item to the last page with room, creating a page if needed.
    private func append(app item: GridItem) {
        let cap = geometry.capacity
        if let lastPage = pages.last, lastPage.items.count < cap {
            pages[pages.count - 1].items.append(item)
        } else {
            pages.append(Page(items: [item]))
        }
    }

    /// Append near a preferred page, then fall back to the next page with room.
    private func append(app item: GridItem, startingAt preferredPage: Int) {
        guard !pages.isEmpty else {
            pages = [Page(items: [item])]
            return
        }

        let cap = max(1, geometry.capacity)
        let start = min(max(0, preferredPage), pages.count - 1)
        if let destination = (start..<pages.count).first(where: { pages[$0].items.count < cap }) {
            pages[destination].items.append(item)
        } else {
            pages.append(Page(items: [item]))
        }
    }

    /// Persist current state debounced.
    private func commitLayout() {
        layout.pages = pages
        layout.lastSelectedPage = currentPage
        Task { await repository.save(layout) }
    }

    private func commitSelectedPage() {
        layout.lastSelectedPage = currentPage
        Task { await repository.save(layout) }
    }

    var visibleItems: [GridItem] {
        searchQuery.isEmpty ? (pages[safe: currentPage]?.items ?? []) : searchResults
    }

    var selectedItem: GridItem? {
        guard let selection else { return searchResults.first }
        if searchQuery.isEmpty {
            return pages[safe: selection.section]?.items[safe: selection.item]
        }
        return searchResults[safe: selection.item]
    }

    func selectPage(_ index: Int) {
        let bounded = min(max(0, index), max(0, pages.count - 1))
        guard currentPage != bounded else { return }
        currentPage = bounded
        commitSelectedPage()
    }

    // MARK: - Geometry

    /// Recompute grid density for a screen without changing the saved page order.
    func updateGeometry(for screen: NSScreen) {
        let next = GridGeometry.resolve(forScreen: screen)
        guard next != geometry else { return }
        geometry = next
        normalizePagesToCurrentCapacity()
        currentPage = min(currentPage, max(0, pages.count - 1))
    }

    // MARK: - Search

    /// Recompute search results when the query changes.
    func updateSearch() {
        let q = Self.normalizedSearchText(searchQuery)
        guard !q.isEmpty else {
            searchResults = []
            return
        }
        // Gather all loose apps and folders, search both.
        var results: [GridItem] = []
        for page in pages {
            for item in page.items {
                if matches(item, query: q) {
                    results.append(item)
                } else if case .folder(let folder) = item {
                    // Search inside folder children too.
                    for child in folder.children where matches(child, query: q) {
                        results.append(.app(child))
                    }
                }
            }
        }
        // Dedupe by id.
        var seen = Set<String>()
        searchResults = results.filter { seen.insert($0.id).inserted }
        selection = searchResults.isEmpty ? nil : IndexPath(item: 0, section: 0)
    }

    private func matches(_ item: GridItem, query: String) -> Bool {
        switch item {
        case .app(let app):
            return matches(app, query: query)
        case .folder(let folder):
            return Self.searchKeys(for: folder.name).contains { $0.contains(query) }
        }
    }

    private func matches(_ app: AppItem, query: String) -> Bool {
        let values = [app.displayName, app.bundleIdentifier] + app.aliases
        return values.contains { value in
            Self.searchKeys(for: value).contains { $0.contains(query) }
        }
    }

    private nonisolated static func searchKeys(for value: String) -> [String] {
        let normalized = normalizedSearchText(value)
        guard !normalized.isEmpty else { return [] }

        var keys = [normalized]
        if let latin = value.applyingTransform(.toLatin, reverse: false) {
            let folded = normalizedSearchText(latin)
            if !folded.isEmpty {
                keys.append(folded)
                let initials = latin
                    .split { !$0.isLetter && !$0.isNumber }
                    .compactMap { $0.first }
                    .map { String($0).lowercased() }
                    .joined()
                if !initials.isEmpty {
                    keys.append(initials)
                }
            }
        }

        return Array(Set(keys))
    }

    private nonisolated static func normalizedSearchText(_ value: String) -> String {
        value
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
            .filter { !$0.isWhitespace && !$0.isPunctuation }
            .lowercased()
    }

    // MARK: - Launch

    func launch(_ app: AppItem) {
        Task {
            do {
                try await LauncherService.launch(url: app.bundleURL)
            } catch {
                log.error("Launch failed: \(error.localizedDescription)")
            }
        }
    }

    func launchSelected() {
        guard let item = selectedItem else { return }
        switch item {
        case .app(let app): launch(app)
        case .folder(let folder): openFolderItem(folder)
        }
    }

    // MARK: - Drag / reorder

    /// Start an in-memory reorder transaction. Hover previews can now update
    /// the grid without writing the layout on every pointer movement.
    func beginReorderPreview(itemId: String) {
        guard dragReorderBaseline == nil else { return }
        dragReorderBaseline = pages
        dragReorderItemId = itemId
        dragReorderTargetId = nil
    }

    /// Move the dragged item around the live grid without persisting. Repeated
    /// updates for the same target are ignored to keep slot animations stable.
    func previewReorder(droppedId: String, targetId: String) {
        guard dragReorderBaseline != nil,
              dragReorderItemId == droppedId,
              dragReorderTargetId != targetId,
              moveItemInMemory(droppedId: droppedId, targetId: targetId) else { return }
        dragReorderTargetId = targetId
    }

    /// Commit the last preview, applying one final move if the pointer was
    /// released over a target that did not yet produce a preview.
    func completeReorder(droppedId: String, targetId: String) {
        if dragReorderTargetId != targetId {
            _ = moveItemInMemory(droppedId: droppedId, targetId: targetId)
        }
        clearReorderTransaction()
        trimEmptyPages()
        commitLayout()
    }

    /// Commit a drag over an unused slot by appending the item to that page.
    /// The page must still have capacity when the pointer is released.
    @discardableResult
    func completeMoveToPage(droppedId: String, destinationPage: Int) -> Bool {
        guard let source = locate(droppedId),
              pages.indices.contains(destinationPage) else { return false }

        let destinationCountAfterRemoval = pages[destinationPage].items.count
            - (source.page == destinationPage ? 1 : 0)
        guard destinationCountAfterRemoval < max(1, geometry.capacity) else { return false }

        let moving = pages[source.page].items.remove(at: source.slot)
        pages[destinationPage].items.append(moving)
        clearReorderTransaction()
        trimEmptyPages()
        commitLayout()
        return true
    }

    /// Commit a folder drop against the current preview ordering.
    func completeFolderDrop(droppedId: String, targetId: String) {
        clearReorderTransaction()
        dropOnItem(droppedId: droppedId, targetId: targetId)
    }

    /// Restore the exact layout from drag start when a drag ends outside a
    /// valid target or is otherwise cancelled.
    func cancelReorderPreview() {
        guard let baseline = dragReorderBaseline else { return }
        pages = baseline
        clearReorderTransaction()
    }

    /// Move an item from one slot to another across pages.
    func moveItem(from source: IndexPath, to destination: IndexPath) {
        guard source.section < pages.count, source.item < pages[source.section].items.count else { return }
        let moving = pages[source.section].items.remove(at: source.item)
        if destination.section < pages.count {
            let dest = min(destination.item, pages[destination.section].items.count)
            pages[destination.section].items.insert(moving, at: dest)
        } else {
            pages.append(Page(items: [moving]))
        }
        // Drop empty pages except keep at least one.
        while pages.count > 1, pages.last?.items.isEmpty == true {
            pages.removeLast()
        }
        commitLayout()
    }

    /// Move a dragged item to the target item's slot and persist the user's order.
    func moveItem(droppedId: String, targetId: String) {
        guard moveItemInMemory(droppedId: droppedId, targetId: targetId) else { return }
        trimEmptyPages()
        commitLayout()
    }

    @discardableResult
    private func moveItemInMemory(droppedId: String, targetId: String) -> Bool {
        guard let sourceLoc = locate(droppedId), let targetLoc = locate(targetId) else { return false }
        guard sourceLoc != targetLoc else { return false }

        let moving = pages[sourceLoc.page].items.remove(at: sourceLoc.slot)
        // Keep the target's original slot. When the source was before the
        // target, removal shifts the target left; inserting at the original
        // index places the moving item after it instead of producing no-op.
        let boundedSlot = min(targetLoc.slot, pages[targetLoc.page].items.count)
        pages[targetLoc.page].items.insert(moving, at: boundedSlot)
        return true
    }

    private func clearReorderTransaction() {
        dragReorderBaseline = nil
        dragReorderItemId = nil
        dragReorderTargetId = nil
    }

    /// Move an item out of a folder, preferring the page the folder was opened from.
    @discardableResult
    func ejectFromFolder(folderId: UUID, childId: String, destinationPage: Int) -> Bool {
        for fpageIndex in pages.indices {
            for slotIndex in pages[fpageIndex].items.indices {
                if case .folder(var folder) = pages[fpageIndex].items[slotIndex], folder.id == folderId {
                    if let idx = folder.children.firstIndex(where: { $0.id == childId }) {
                        let ejected = folder.children.remove(at: idx)
                        if folder.children.isEmpty {
                            pages[fpageIndex].items.remove(at: slotIndex)
                        } else if folder.children.count == 1, let only = folder.children.first {
                            // Dissolve a folder that no longer groups multiple apps.
                            pages[fpageIndex].items[slotIndex] = .app(only)
                        } else {
                            pages[fpageIndex].items[slotIndex] = .folder(folder)
                        }
                        append(app: .app(ejected), startingAt: destinationPage)
                        IconCache.shared.invalidate(folderId: folderId)
                        commitLayout()
                        return true
                    }
                }
            }
        }
        return false
    }

    /// Drop `droppedId` onto `targetId` to create or merge into a folder.
    func dropOnItem(droppedId: String, targetId: String) {
        // Locate both source and target across pages.
        guard let sourceLoc = locate(droppedId), let targetLoc = locate(targetId) else { return }
        guard sourceLoc != targetLoc else { return }

        let sourceItem = pages[sourceLoc.page].items[sourceLoc.slot]
        var targetItem = pages[targetLoc.page].items[targetLoc.slot]

        // Remove source first.
        pages[sourceLoc.page].items.remove(at: sourceLoc.slot)

        // If source was on the same page and before target, target slot shifted left.
        var adjustedTargetSlot = targetLoc.slot
        if sourceLoc.page == targetLoc.page, sourceLoc.slot < targetLoc.slot {
            adjustedTargetSlot -= 1
        }
        targetItem = pages[targetLoc.page].items[adjustedTargetSlot]

        let movedApp: AppItem
        switch sourceItem {
        case .app(let app): movedApp = app
        case .folder:
            // Don't support folder-into-folder; restore.
            pages[sourceLoc.page].items.insert(sourceItem, at: sourceLoc.slot)
            return
        }

        switch targetItem {
        case .app(let host):
            // Create new folder.
            let folder = FolderItem(name: AppSettings.currentText(.folderPlaceholder), children: [host, movedApp])
            pages[targetLoc.page].items[adjustedTargetSlot] = .folder(folder)
        case .folder(var folder):
            guard !folder.isFull else {
                // Restore source on full folder.
                pages[sourceLoc.page].items.insert(sourceItem, at: sourceLoc.slot)
                return
            }
            folder.children.append(movedApp)
            pages[targetLoc.page].items[adjustedTargetSlot] = .folder(folder)
        }

        if case .folder(let target) = targetItem {
            IconCache.shared.invalidate(folderId: target.id)
        }
        // Drop empty pages.
        while pages.count > 1, pages.last?.items.isEmpty == true {
            pages.removeLast()
        }
        commitLayout()
    }

    private struct Location: Equatable { let page: Int; let slot: Int }

    private func locate(_ itemId: String) -> Location? {
        for (pageIndex, page) in pages.enumerated() {
            for (slotIndex, item) in page.items.enumerated() where item.id == itemId {
                return Location(page: pageIndex, slot: slotIndex)
            }
        }
        return nil
    }

    // MARK: - Folder operations

    func openFolderItem(_ folder: FolderItem) {
        IconCache.shared.preload(apps: folder.children)
        openFolder = folder
    }

    func closeFolder() {
        openFolder = nil
    }

    /// Launch an app that lives inside the open folder.
    func launchInside(folder: FolderItem, app: AppItem) {
        launch(app)
    }

    /// Rename the open folder and persist.
    func rename(folder folderId: UUID, to name: String) {
        for pageIndex in pages.indices {
            for slotIndex in pages[pageIndex].items.indices {
                if case .folder(var folder) = pages[pageIndex].items[slotIndex], folder.id == folderId {
                    folder.name = name.isEmpty ? AppSettings.currentText(.folderPlaceholder) : name
                    pages[pageIndex].items[slotIndex] = .folder(folder)
                    if folderId == openFolder?.id { openFolder = folder }
                    commitLayout()
                    return
                }
            }
        }
    }

    // MARK: - Remove / trash

    /// Hide an app from OrbitPad only (does not uninstall).
    func hideFromGrid(itemId: String) {
        guard let removed = removeItem(itemId: itemId) else { return }
        switch removed {
        case .app(let app):
            layout.hiddenBundleIdentifiers.insert(app.bundleIdentifier)
        case .folder(let folder):
            for child in folder.children {
                layout.hiddenBundleIdentifiers.insert(child.bundleIdentifier)
            }
        }
        trimEmptyPages()
        commitLayout()
    }

    /// Move an app bundle to Trash.
    func trash(itemId: String) throws {
        guard let loc = locate(itemId),
              case .app(let app) = pages[loc.page].items[loc.slot] else {
            return
        }
        try LauncherService.moveToTrash(app.bundleURL)
        pages[loc.page].items.remove(at: loc.slot)
        trimEmptyPages()
        commitLayout()
    }

    // MARK: - Selection / keyboard nav

    func moveSelection(direction: MoveDirection) {
        let grid = geometry
        if !searchQuery.isEmpty {
            moveSearchSelection(direction: direction)
            return
        }
        switch direction {
        case .left:
            if let sel = selection, pages.indices.contains(sel.section), !pages[sel.section].items.isEmpty {
                selection = IndexPath(item: max(0, sel.item - 1), section: sel.section)
            } else if pages.indices.contains(currentPage), !pages[currentPage].items.isEmpty {
                selection = IndexPath(item: 0, section: currentPage)
            } else {
                selection = nil
            }
        case .right:
            if let sel = selection, pages.indices.contains(sel.section), !pages[sel.section].items.isEmpty {
                let cap = pages[sel.section].items.count
                selection = IndexPath(item: min(cap - 1, sel.item + 1), section: sel.section)
            } else if pages.indices.contains(currentPage), !pages[currentPage].items.isEmpty {
                selection = IndexPath(item: 0, section: currentPage)
            } else {
                selection = nil
            }
        case .up:
            if let sel = selection, pages.indices.contains(sel.section), !pages[sel.section].items.isEmpty {
                selection = IndexPath(item: max(0, sel.item - grid.columns), section: sel.section)
            } else {
                selection = nil
            }
        case .down:
            if let sel = selection, pages.indices.contains(sel.section), !pages[sel.section].items.isEmpty {
                let cap = pages[sel.section].items.count
                selection = IndexPath(item: min(cap - 1, sel.item + grid.columns), section: sel.section)
            } else {
                selection = nil
            }
        }
    }

    enum MoveDirection { case left, right, up, down }

    private func moveSearchSelection(direction: MoveDirection) {
        guard !searchResults.isEmpty else {
            selection = nil
            return
        }
        let current = selection?.item ?? 0
        let next: Int
        switch direction {
        case .left: next = max(0, current - 1)
        case .right: next = min(searchResults.count - 1, current + 1)
        case .up: next = max(0, current - geometry.columns)
        case .down: next = min(searchResults.count - 1, current + geometry.columns)
        }
        selection = IndexPath(item: next, section: 0)
    }

    @discardableResult
    private func removeItem(itemId: String) -> GridItem? {
        for pageIndex in pages.indices {
            if let slotIndex = pages[pageIndex].items.firstIndex(where: { $0.id == itemId }) {
                return pages[pageIndex].items.remove(at: slotIndex)
            }
            for slotIndex in pages[pageIndex].items.indices {
                guard case .folder(var folder) = pages[pageIndex].items[slotIndex],
                      let childIndex = folder.children.firstIndex(where: { "app:\($0.id)" == itemId || $0.id == itemId }) else {
                    continue
                }
                let child = folder.children.remove(at: childIndex)
                if folder.children.count == 1, let only = folder.children.first {
                    pages[pageIndex].items[slotIndex] = .app(only)
                } else {
                    pages[pageIndex].items[slotIndex] = .folder(folder)
                }
                IconCache.shared.invalidate(folderId: folder.id)
                return .app(child)
            }
        }
        return nil
    }

    private func trimEmptyPages() {
        let selectedPageId = pages[safe: currentPage]?.id
        if pages.count > 1 {
            pages.removeAll(where: { $0.items.isEmpty })
        }
        if pages.isEmpty {
            pages = [Page()]
        }
        if let selectedPageId,
           let selectedIndex = pages.firstIndex(where: { $0.id == selectedPageId }) {
            currentPage = selectedIndex
        } else {
            currentPage = min(max(0, currentPage), max(0, pages.count - 1))
        }
    }

    /// Keep persisted pages within the active screen capacity. This preserves
    /// the user's visible order while preventing an old larger page from
    /// rendering as an extra row after the grid density changes.
    private func normalizePagesToCurrentCapacity() {
        let cap = max(1, geometry.capacity)
        guard pages.contains(where: { $0.items.count > cap }) else { return }

        let flattened = pages.flatMap(\.items)
        pages = stride(from: 0, to: flattened.count, by: cap).map { start in
            let end = min(start + cap, flattened.count)
            return Page(items: Array(flattened[start..<end]))
        }
        if pages.isEmpty { pages = [Page()] }
        trimEmptyPages()
        commitLayout()
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
