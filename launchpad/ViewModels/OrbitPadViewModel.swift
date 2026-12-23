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
    @Published var openFolder: FolderItem? {
        didSet {
            if oldValue?.id != openFolder?.id { endFolderRename() }
        }
    }
    @Published private(set) var isRenamingFolder = false
    /// Index path of the keyboard-selected cell, if any.
    @Published var selection: IndexPath? = nil
    /// Grid geometry for the active screen.
    @Published var geometry: GridGeometry = .resolve(forPanel: .zero) {
        didSet { icons.prepare(for: geometry.iconSize) }
    }
    /// True during the initial background scan.
    @Published var isLoading: Bool = true

    var firstVisibleIndex = 0

    // MARK: - Services

    @Published private(set) var highlights = AppHighlights()
    @Published private(set) var excludedFromFrequent: Set<String>
    private static let frequentExclusionsKey = "LaunchSpace.frequent.excludedIDs"
    private var pendingLaunches = Set<String>()
    // Nil until a full layout exists. Presenting during boot must not prune
    // the saved history against an empty grid.
    private var layoutAppIDs: Set<String>?
    private var earlyOpens = [String: ContinuousClock.Instant]()
    private let defaults: UserDefaults
    private var discovery: AppDiscovery
    private var savedDiscovery: AppDiscovery?
    private let icons: IconCache
    private let catalog: AppCatalogService
    private let repository: LayoutRepository
    private let log = Logger(subsystem: "com.iashes.orbitpad", category: "ViewModel")

    /// The canonical catalog, used for refresh + merge. Keyed by app id.
    private var catalogById: [String: AppItem] = [:]
    /// Last persisted layout. Mutated in-memory and saved on change.
    private var layout: LayoutState = .empty
    private var canSaveLayout = true
    private var isCatalogRefreshInFlight = false
    private var lastScan: ContinuousClock.Instant?
    private var latestSnapshot: AppCatalogSnapshot?
    private var searchIndex: LauncherSearchIndex?
    var isPreparingSearch: Bool { searchIndex == nil || searchIndexTask != nil }
    private var searchIndexTask: Task<Void, Never>?
    private var refreshRequested = false
    private var removalRevision = 0
    private var deferredSnapshot: AppCatalogSnapshot?
    private var activeDrag: GridDragOperation?
    var hasActiveDrag: Bool { activeDrag != nil }

    init(catalog: AppCatalogService = AppCatalogService(), repository: LayoutRepository = .shared,
         defaults: UserDefaults = .standard, icons: IconCache? = nil) {
        self.icons = icons ?? .shared
        self.catalog = catalog
        self.repository = repository
        self.defaults = defaults
        excludedFromFrequent = Set(defaults.stringArray(forKey: Self.frequentExclusionsKey) ?? [])
        discovery = AppDiscovery.load(from: defaults)
    }

    // MARK: - Boot

    /// Load persisted layout immediately, then merge in fresh scan results.
    func bootstrap() async {
        do {
            layout = try await repository.load()
            canSaveLayout = true
        } catch {
            // An unreadable or newer file is not a first launch. Keep it intact.
            canSaveLayout = false
            log.error("Layout could not be loaded. Preserving the original file: \(error.localizedDescription)")
        }
        let shouldGenerateInitialLayout = isPristine(layout)
        pages = shouldGenerateInitialLayout ? [] : layout.pages
        // Start a new process on page one. Reopening the panel in this session
        // keeps the current page.
        currentPage = 0
        isLoading = true

        // Overlap saved-layout artwork with the directory scan. A clean
        // install has no saved pages and starts as soon as the scan returns.
        if !pages.isEmpty { icons.preloadAsync(pages: pages, around: currentPage) }
        let snapshot = await catalog.scan(checking: pages)
        lastScan = .now
        latestSnapshot = snapshot
        catalogById = snapshot.apps
        if shouldGenerateInitialLayout {
            if canSaveLayout { discovery = AppDiscovery() }
            buildInitialLayout(from: snapshot)
        } else {
            merge(scan: snapshot)
        }
        icons.preloadAsync(pages: pages, around: currentPage)
        isLoading = false
        if refreshRequested { await refreshCatalog() }
    }

    /// A launch immediately following bootstrap or another presentation can
    /// reuse that scan. Installation events and explicit refreshes always run.
    func refreshForPresentation() async {
        guard !isCatalogRefreshInFlight, !isLoading else { return }
        if let lastScan, lastScan.duration(to: .now) < .seconds(2) { return }
        await refreshCatalog()
    }

    func refreshCatalog() async {
        refreshRequested = true
        guard !isLoading, !isCatalogRefreshInFlight else { return }
        isCatalogRefreshInFlight = true
        defer { isCatalogRefreshInFlight = false }
        repeat {
            refreshRequested = false
            let revision = removalRevision
            let snapshot = await catalog.scan(checking: pages)
            guard revision == removalRevision else {
                refreshRequested = true
                continue
            }
            lastScan = .now
            if activeDrag != nil || openFolder != nil {
                deferredSnapshot = snapshot
            } else {
                deferredSnapshot = nil
                applyRefresh(snapshot)
            }
        } while refreshRequested
    }

    private func applyDeferredRefresh() {
        guard let snapshot = deferredSnapshot, activeDrag == nil, openFolder == nil else { return }
        deferredSnapshot = nil
        applyRefresh(snapshot)
    }

    private func applyRefresh(_ snapshot: AppCatalogSnapshot) {
        if let latestSnapshot, snapshot.matches(latestSnapshot) { return }
        // A path may be reused after an update, a reinstall or a volume
        // reconnect. A previously warmed placeholder is stale in all three.
        for (id, app) in snapshot.apps {
            let old = catalogById[id]
            if old?.bundleURL != app.bundleURL || old?.bundleModifiedAt != app.bundleModifiedAt
                || old?.installedAt != app.installedAt {
                icons.invalidate(app)
            }
        }
        latestSnapshot = snapshot
        catalogById = snapshot.apps
        merge(scan: snapshot)
    }

    func recordLaunch(id: String, source: AppDiscovery.LaunchSource) {
        guard id != AppItem.launcherID else { return }
        guard catalogById[id] != nil else {
            recordActivation(id: id)
            return
        }
        if source == .workspace && pendingLaunches.contains(id) { return }
        guard discovery.launched(id, source: source) else { return }
        updateHighlights()
    }

    func recordActivation(id: String) {
        // A newly installed app can open and quit before the directory scan
        // completes. Remember only unmatched notifications, briefly in memory.
        if catalogById[id] == nil, id != AppItem.launcherID {
            let now = ContinuousClock.now
            earlyOpens = earlyOpens.filter { $0.value > now }
            earlyOpens[id] = now + .seconds(60)
        }
        guard discovery.clearNewMarker(for: id) else { return }
        updateHighlights()
    }

    func setFrequentExclusion(_ excluded: Bool, for app: AppItem, showFrequentApps: Bool) {
        // A menu or accessibility action may outlive the settings state it displayed.
        guard showFrequentApps, !app.isLauncher, catalogById[app.id] != nil,
              excludedFromFrequent.contains(app.id) != excluded else { return }
        if excluded {
            excludedFromFrequent.insert(app.id)
        } else {
            excludedFromFrequent.remove(app.id)
        }
        defaults.set(excludedFromFrequent.sorted(), forKey: Self.frequentExclusionsKey)
        updateHighlights()
    }

    func togglePin(_ app: AppItem) {
        guard !hasActiveDrag, !app.isHidden, !layout.hiddenBundleIdentifiers.contains(app.id),
              catalogById[app.id] != nil else { return }
        var pins = layout.pinnedAppIDs ?? []
        if pins.contains(app.id) {
            pins.removeAll { $0 == app.id }
        } else {
            pins.append(app.id)
        }
        layout.pinnedAppIDs = pins
        updateHighlights()
        if canSaveLayout { repository.save(layout) }
    }

    func updateHighlights() {
        guard let ids = layoutAppIDs else { return }
        discovery.retain(visibleIDs: ids)
        if canSaveLayout, discovery != savedDiscovery {
            discovery.save(to: defaults)
            savedDiscovery = discovery
        }
        // Keep pins for temporarily unavailable volumes. A permanent removal
        // or an explicit hide also removes the shortcut from the saved layout.
        var seen = Set<String>()
        let pins = layout.pinnedAppIDs?.filter { ids.contains($0) && seen.insert($0).inserted }
        layout.pinnedAppIDs = pins
        let next = discovery.highlights(in: catalogById, pinnedIDs: pins ?? [],
                                        excludedFromFrequent: excludedFromFrequent)
        guard next != highlights else { return }
        // The header requests visible shortcuts on demand. Eagerly queueing
        // every pin here would give offscreen icons priority over the grid.
        highlights = next
    }

    func resetToDefaultLayout() async throws {
        let original = layout
        let snapshot: AppCatalogSnapshot
        if let latestSnapshot {
            snapshot = latestSnapshot
        } else {
            snapshot = await catalog.scan()
            latestSnapshot = snapshot
        }

        // A failed reset must leave the current grid, pins and search intact.
        // Persist one complete replacement before publishing it to SwiftUI.
        var replacement = LayoutState.empty
        replacement.pages = CatalogLayout.initialPages(from: snapshot, hidden: [], capacity: geometry.capacity)
        guard layout == original, !hasActiveDrag else { throw CocoaError(.userCancelled) }
        try await repository.saveImmediately(replacement)
        guard layout == original, !hasActiveDrag else {
            try await repository.saveImmediately(layout)
            throw CocoaError(.userCancelled)
        }
        layout = replacement
        catalogById = snapshot.apps
        deferredSnapshot = nil
        resetTransientState()
        pages = replacement.pages
        rebuildLayoutAppIDs()
        canSaveLayout = true
        rebuildSearchIndex()
        updateHighlights()
        icons.preloadAsync(pages: pages, around: currentPage)
    }

    // MARK: - Scan merge

    private func merge(scan: AppCatalogSnapshot) {
        let refresh = CatalogGrouping.refresh(pages, from: scan, capacity: geometry.capacity,
                                              hidden: layout.hiddenBundleIdentifiers,
                                              excluded: layout.ungroupedAppIDs ?? [])
        let now = ContinuousClock.now
        discovery.discover(refresh.discovered.filter { (earlyOpens[$0.id] ?? now) <= now })
        earlyOpens = earlyOpens.filter { $0.value > now && scan.apps[$0.key] == nil }
        // An app may have opened before the first scan or while its installation
        // was being indexed. Reconcile once, before publishing the new badges.
        if discovery.hasNewApps && (isLoading || !refresh.discovered.isEmpty) {
            for application in NSWorkspace.shared.runningApplications
                where application.isFinishedLaunching && application.activationPolicy == .regular {
                if let id = application.bundleIdentifier { discovery.clearNewMarker(for: id) }
            }
        }
        var updated = refresh.pages
        CatalogLayout.repairOverflow(in: &updated, capacity: geometry.capacity)
        applyPages(updated, changedFolders: refresh.changedFolders)
        commitLayout()
    }

    private func buildInitialLayout(from scan: AppCatalogSnapshot) {
        pages = CatalogLayout.initialPages(from: scan, hidden: layout.hiddenBundleIdentifiers,
                                           capacity: geometry.capacity)
        currentPage = 0
        commitLayout()
    }

    private func resetTransientState() {
        currentPage = 0
        firstVisibleIndex = 0
        searchQuery = ""
        searchResults = []
        isEditing = false
        openFolder = nil
        selection = nil
        activeDrag = nil
    }

    private func isPristine(_ state: LayoutState) -> Bool {
        state.hiddenBundleIdentifiers.isEmpty
            && state.lastSelectedPage == 0
            && state.pages.allSatisfy { $0.items.isEmpty }
    }

    /// Keep usage across temporary absences. The live catalog filters the
    /// highlights themselves, while manually hidden apps lose their history.
    private func rebuildLayoutAppIDs() {
        var ids = Set<String>()
        for item in pages.lazy.flatMap(\.items) {
            switch item {
            case .app(let app): ids.insert(app.id)
            case .folder(let folder): ids.formUnion(folder.children.lazy.map(\.id))
            }
        }
        ids.subtract(layout.hiddenBundleIdentifiers)
        layoutAppIDs = ids
    }

    // MARK: - Mutation helpers

    /// Only committed mutations write to disk. Paging alone is session state.
    private func commitLayout() {
        let pagesChanged = layout.pages != pages
        if pagesChanged || layoutAppIDs == nil { rebuildLayoutAppIDs() }
        if pagesChanged || (searchIndex == nil && searchIndexTask == nil) { rebuildSearchIndex() }
        updateHighlights()
        guard pagesChanged else { return }
        layout.pages = pages
        layout.lastSelectedPage = currentPage
        if canSaveLayout { repository.save(layout) }
    }

    var selectedItem: GridItem? {
        guard let selection else { return nil }
        if searchQuery.isEmpty {
            guard let item = pages[safe: selection.section]?.items[safe: selection.item], !item.isVacant else { return nil }
            return item
        }
        return searchResults[safe: selection.item]
    }

    func selectPage(_ index: Int) {
        let bounded = min(max(0, index), max(0, pages.count - 1))
        guard currentPage != bounded else { return }
        currentPage = bounded
        selection = nil
        if activeDrag == nil { layout.lastSelectedPage = currentPage }
    }

    // MARK: - Geometry

    /// Recompute grid density for a screen without changing the saved page order.
    func updateGeometry(forPanel size: CGSize, iconSize: LauncherIconSize) {
        let next = GridGeometry.resolve(forPanel: size, iconSize: iconSize)
        guard next != geometry else { return }
        geometry = next
    }

    // MARK: - Search

    private func rebuildSearchIndex() {
        searchIndexTask?.cancel()
        // Preserve the last complete cache across consecutive edits. It must
        // never answer new queries until the current layout is indexed.
        let previous = searchIndex
        // Keep unchanged matches visible while rebuilding. A removed app or
        // a folder with different children must stop accepting clicks now.
        if !searchResults.isEmpty {
            var visible = Set<GridItem>()
            for item in pages.lazy.flatMap(\.items) where !item.isVacant {
                visible.insert(item)
                for child in item.folder?.children ?? [] where !child.isHidden {
                    visible.insert(.app(child))
                }
            }
            replaceMatches(searchResults.filter(visible.contains))
        }
        searchIndexTask = Task { [weak self, pages] in
            let index = await LauncherSearchIndex.prepare(pages: pages, reusing: previous)
            guard !Task.isCancelled, let self else { return }
            searchIndexTask = nil
            searchIndex = index
            if !searchQuery.isEmpty { replaceMatches(index.results(for: searchQuery)) }
        }
    }

    private func replaceMatches(_ matches: [GridItem]) {
        // Publish empty results too, so the loading indicator can disappear.
        let selectedID = selectedItem?.id
        searchResults = matches
        if let selectedID {
            selection = matches.firstIndex { $0.id == selectedID }.map { IndexPath(item: $0, section: 0) }
        }
    }

    func updateSearch() {
        searchResults = searchQuery.isEmpty || isPreparingSearch ? [] : searchIndex?.results(for: searchQuery) ?? []
        selection = nil
    }

    // MARK: - Launch

    func launch(_ app: AppItem, source: AppDiscovery.LaunchSource,
                open: @MainActor (URL) async throws -> Void = LauncherService.launch) async {
        // Every launch path dismisses the panel. Reopening our own bundle would
        // also deliver a Dock reopen event and could immediately show it again.
        // A catalog refresh can finish during the icon's press animation.
        // Resolve the current bundle by identity before handing off to macOS.
        guard !app.isLauncher, let current = catalogById[app.id], !current.isHidden,
              layoutAppIDs?.contains(app.id) == true, pendingLaunches.insert(app.id).inserted else { return }
        defer { pendingLaunches.remove(app.id) }
        do {
            try await open(current.bundleURL)
            recordLaunch(id: app.id, source: source)
        } catch CocoaError.fileNoSuchFile {
            // Let the normal scan reconcile a moved app with its saved slot.
            await refreshCatalog()
        } catch {
            log.error("Launch failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Drag transactions

    func beginDrag(_ item: GridItem, vertical: Bool) -> GridDragOperation {
        let drag = GridDragOperation(item: item, pages: pages, page: currentPage, folder: openFolder,
                                     vertical: vertical, capacity: geometry.capacity)
        activeDrag = drag
        selection = nil
        return drag
    }

    /// The sole write path for all drag gestures. A stale operation cannot
    /// overwrite a layout reset, a rename, or the next gesture.
    @discardableResult
    func endDrag(_ drag: GridDragOperation, placement: GridDragOperation.Placement?) -> Bool {
        guard activeDrag === drag else { return false }
        activeDrag = nil
        defer {
            if deferredSnapshot != nil { Task { self.applyDeferredRefresh() } }
        }
        guard let placement, pages == drag.original,
              let result = drag.result(for: placement, folderName: AppSettings.currentText(.folderPlaceholder))
        else { return false }
        guard result.pages != pages else { return true }
        pages = result.pages
        currentPage = result.page
        if let id = result.ejectedID {
            layout.ungroupedAppIDs = (layout.ungroupedAppIDs ?? []).union([id])
        }
        if let id = result.folderID, openFolder?.id == id {
            openFolder = pages.lazy.flatMap(\.items).compactMap(\.folder).first { $0.id == id }
        }
        commitLayout()
        return true
    }

    // MARK: - Folder operations

    func beginFolderRename(_ id: UUID) {
        guard openFolder?.id == id, !hasActiveDrag else { return }
        isRenamingFolder = true
    }

    /// Escape and outside taps consume one level of the presentation at a time.
    @discardableResult
    func endFolderRename() -> Bool {
        guard isRenamingFolder else { return false }
        isRenamingFolder = false
        return true
    }

    func openFolderItem(_ folder: FolderItem) {
        icons.preloadAsync(apps: folder.children)
        openFolder = folder
    }

    func closeFolder() {
        openFolder = nil
        applyDeferredRefresh()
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

    /// Only hides launcher entries. No file operation is involved.
    func hideFromGrid(itemId: String) {
        for item in pages.lazy.flatMap(\.items) {
            switch item {
            case .app(let app) where item.id == itemId:
                removeApplications([app.id], hide: true)
                return
            case .folder(let folder):
                let ids = Set(folder.children.filter {
                    item.id == itemId || $0.id == itemId || GridItem.app($0).id == itemId
                }.map(\.id))
                if !ids.isEmpty {
                    removeApplications(ids, hide: true)
                    return
                }
            default: continue
            }
        }
    }

    func trash(_ request: TrashRequest,
               recycle: @MainActor (TrashTarget) async throws -> Void = LauncherService.moveToTrash) async throws {
        let app = request.app
        guard !app.isSystemApp else { throw LauncherError.trashForbiddenSystem(app.bundleURL) }
        // A rescan can replace the app while its confirmation sheet is open.
        guard let current = catalogById[app.id], current.canMoveToTrash,
              current.bundleURL == app.bundleURL, request.target.matches(current.bundleURL) else {
            throw LauncherError.trashFailed(app.bundleURL)
        }
        try await recycle(request.target)
        if let replacement = catalogById[app.id], replacement.bundleURL != app.bundleURL { return }
        if !app.isMissing, !request.target.matches(app.bundleURL) {
            // An updater installed another copy before the helper replied.
            await refreshCatalog()
            return
        }
        // An older in-flight scan may still contain the just-trashed bundle.
        removalRevision += 1
        deferredSnapshot = nil
        latestSnapshot = nil
        icons.invalidate(app)
        catalogById.removeValue(forKey: app.id)
        removeApplications([app.id], hide: false)
    }

    private func removeApplications(_ ids: Set<String>, hide: Bool) {
        if hide { layout.hiddenBundleIdentifiers.formUnion(ids) }
        let result = GridLayoutEditor.removing(ids, from: pages)
        applyPages(result.pages, changedFolders: result.changedFolders)
        commitLayout()
    }

    private func applyPages(_ updated: [Page], changedFolders: Set<UUID>) {
        guard pages != updated else { return }
        let selectedPage = pages[safe: currentPage]?.id
        pages = updated
        currentPage = pages.firstIndex { $0.id == selectedPage }
            ?? min(max(0, currentPage), max(0, pages.count - 1))
        selection = nil
        if let id = openFolder?.id, changedFolders.contains(id) {
            openFolder = pages.lazy.flatMap(\.items).compactMap(\.folder).first { $0.id == id }
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
