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

enum LayoutTransferError: LocalizedError {
    case unsupportedVersion(Int)

    var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            return "This layout was created by a newer LaunchSpace version (schema \(version))."
        }
    }
}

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

    func resetToDefaultLayout() async throws {
        let snapshot: AppCatalogSnapshot
        if let latestSnapshot {
            snapshot = latestSnapshot
        } else {
            snapshot = await catalog.scan()
            latestSnapshot = snapshot
            lastCatalogRefreshAt = Date()
        }

        catalogById = snapshot.apps
        layout = .empty
        resetTransientState()
        buildInitialLayout(from: snapshot)
        try await repository.saveImmediately(layout)
    }

    func exportLayoutData() throws -> Data {
        var snapshot = layout
        snapshot.version = LayoutState.currentVersion
        snapshot.pages = pages
        snapshot.lastSelectedPage = currentPage

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(snapshot)
    }

    func importLayoutData(_ data: Data) async throws {
        let decoded = try JSONDecoder().decode(LayoutState.self, from: data)
        guard decoded.version <= LayoutState.currentVersion else {
            throw LayoutTransferError.unsupportedVersion(decoded.version)
        }

        layout = sanitizedImportedLayout(decoded)
        pages = layout.pages
        resetTransientState(keepPages: true)
        currentPage = min(layout.lastSelectedPage, max(0, pages.count - 1))

        if let latestSnapshot {
            catalogById = latestSnapshot.apps
            merge(scan: latestSnapshot)
        } else {
            normalizePagesToCurrentCapacity()
            commitLayout()
        }
        try await repository.saveImmediately(layout)
    }

    func layoutFileURL() async -> URL {
        await repository.location()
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

    private func resetTransientState(keepPages: Bool = false) {
        if !keepPages { pages = [] }
        currentPage = 0
        searchQuery = ""
        searchResults = []
        isEditing = false
        openFolder = nil
        selection = nil
        clearReorderTransaction()
    }

    private func sanitizedImportedLayout(_ imported: LayoutState) -> LayoutState {
        var seenAppIds = Set<String>()
        var seenFolderIds = Set<UUID>()
        var seenPageIds = Set<UUID>()
        var pages = imported.pages.map { page in
            let items = page.items.compactMap { item -> GridItem? in
                switch item {
                case .app(let app):
                    guard seenAppIds.insert(app.id).inserted else { return nil }
                    return .app(app)
                case .folder(var folder):
                    if !seenFolderIds.insert(folder.id).inserted {
                        folder.id = UUID()
                        seenFolderIds.insert(folder.id)
                    }
                    folder.children = Array(folder.children.prefix(FolderItem.maxChildren)).filter {
                        seenAppIds.insert($0.id).inserted
                    }
                    if folder.children.count == 1, let child = folder.children.first {
                        return .app(child)
                    }
                    return folder.children.isEmpty ? nil : .folder(folder)
                }
            }
            let pageId = seenPageIds.insert(page.id).inserted ? page.id : UUID()
            seenPageIds.insert(pageId)
            return Page(id: pageId, items: items)
        }
        pages.removeAll(where: { $0.items.isEmpty })
        if pages.isEmpty { pages = [Page()] }

        return LayoutState(
            version: LayoutState.currentVersion,
            pages: pages,
            hiddenBundleIdentifiers: imported.hiddenBundleIdentifiers,
            lastSelectedPage: min(imported.lastSelectedPage, max(0, pages.count - 1))
        )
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

    /// Items worth warming for a page transition, ordered with the selected
    /// page first so its artwork becomes available before its neighbors.
    func pageItems(around page: Int, radius: Int = 1) -> [GridItem] {
        guard !pages.isEmpty else { return [] }
        let center = min(max(0, page), pages.count - 1)
        var indices = [center]
        if radius > 0 {
            for distance in 1...radius {
                let previous = center - distance
                let next = center + distance
                if pages.indices.contains(previous) { indices.append(previous) }
                if pages.indices.contains(next) { indices.append(next) }
            }
        }
        return indices.flatMap { pages[$0].items }
    }

    var selectedItem: GridItem? {
        guard let selection else { return nil }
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
            selection = nil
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
        selection = nil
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

    @discardableResult
    func launchSelected() -> GridItem? {
        guard let item = selectedItem else { return nil }
        selection = nil
        switch item {
        case .app(let app): launch(app)
        case .folder(let folder): openFolderItem(folder)
        }
        return item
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

    /// Move the dragged item around the live grid without persisting. Every
    /// preview is derived from the drag-start baseline, preventing accumulated
    /// hover updates from drifting or later snapping back to an older order.
    func previewReorder(droppedId: String, targetId: String) {
        guard let baseline = dragReorderBaseline,
              dragReorderItemId == droppedId,
              dragReorderTargetId != targetId,
              let preview = GridLayoutEditor.reordered(
                pages: baseline,
                droppedId: droppedId,
                targetId: targetId
              ) else { return }
        pages = preview
        dragReorderTargetId = targetId
    }

    /// Commit the last preview, applying one final move if the pointer was
    /// released over a target that did not yet produce a preview.
    @discardableResult
    func completeReorder(droppedId: String, targetId: String) -> Bool {
        let baseline = transactionBaseline(for: droppedId)
        guard let committed = GridLayoutEditor.reordered(
            pages: baseline,
            droppedId: droppedId,
            targetId: targetId
        ) else {
            restoreAndClearReorderTransaction(fallback: baseline)
            return false
        }
        pages = committed
        clearReorderTransaction()
        trimEmptyPages()
        commitLayout()
        return true
    }

    /// Commit a drag over an unused slot by appending the item to that page.
    /// The page must still have capacity when the pointer is released.
    @discardableResult
    func completeMoveToPage(droppedId: String, destinationPage: Int) -> Bool {
        let baseline = transactionBaseline(for: droppedId)
        guard let committed = GridLayoutEditor.movedToPage(
            pages: baseline,
            droppedId: droppedId,
            destinationPage: destinationPage,
            capacity: geometry.capacity
        ) else {
            restoreAndClearReorderTransaction(fallback: baseline)
            return false
        }
        pages = committed
        clearReorderTransaction()
        trimEmptyPages()
        commitLayout()
        return true
    }

    /// Commit a folder drop against the drag-start layout. Reorder previews may
    /// have moved both views, but they must not change the merge result.
    @discardableResult
    func completeFolderDrop(droppedId: String, targetId: String) -> Bool {
        let baseline = transactionBaseline(for: droppedId)
        guard let result = GridLayoutEditor.mergedApp(
            pages: baseline,
            droppedId: droppedId,
            targetId: targetId,
            folderName: AppSettings.currentText(.folderPlaceholder)
        ) else {
            restoreAndClearReorderTransaction(fallback: baseline)
            return false
        }
        pages = result.pages
        clearReorderTransaction()
        IconCache.shared.invalidate(folderId: result.folderId)
        trimEmptyPages()
        commitLayout()
        return true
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
        guard let committed = GridLayoutEditor.reordered(
            pages: pages,
            droppedId: droppedId,
            targetId: targetId
        ) else { return }
        pages = committed
        trimEmptyPages()
        commitLayout()
    }

    private func transactionBaseline(for itemId: String) -> [Page] {
        guard dragReorderItemId == itemId, let dragReorderBaseline else { return pages }
        return dragReorderBaseline
    }

    private func restoreAndClearReorderTransaction(fallback: [Page]) {
        pages = dragReorderBaseline ?? fallback
        clearReorderTransaction()
    }

    private func clearReorderTransaction() {
        dragReorderBaseline = nil
        dragReorderItemId = nil
        dragReorderTargetId = nil
    }

    /// Move an item out of a folder, preferring the page the folder was opened from.
    @discardableResult
    func ejectFromFolder(folderId: UUID, childId: String, destinationPage: Int) -> Bool {
        guard let result = GridLayoutEditor.ejectedApp(
            pages: pages,
            folderId: folderId,
            childId: childId,
            destinationPage: destinationPage,
            capacity: geometry.capacity
        ) else { return false }
        pages = result.pages
        IconCache.shared.invalidate(folderId: result.folderId)
        trimEmptyPages()
        commitLayout()
        return true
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
        IconCache.shared.preloadAsync(apps: folder.children)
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
        if !searchQuery.isEmpty {
            moveSearchSelection(direction: direction)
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
            direction: direction
        ) else {
            selection = nil
            return
        }
        selection = IndexPath(item: nextIndex, section: currentPage)
    }

    enum MoveDirection { case left, right, up, down }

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
        direction: MoveDirection
    ) -> Int? {
        guard count > 0 else { return nil }
        guard let current, (0..<count).contains(current) else { return 0 }

        switch direction {
        case .left:
            return max(0, current - 1)
        case .right:
            return min(count - 1, current + 1)
        case .up:
            return max(0, current - max(1, columns))
        case .down:
            return min(count - 1, current + max(1, columns))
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
