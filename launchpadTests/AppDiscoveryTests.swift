import SwiftUI
import XCTest
@testable import OrbitPad

final class AppDiscoveryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func app(_ id: String, age: TimeInterval = 0, system: Bool = false) -> AppItem {
        var item = AppItem(bundleIdentifier: id, displayName: id, bundleURL: URL(filePath: "/Apps/\(id).app"),
                           isSystemApp: system)
        item.installedAt = now.addingTimeInterval(-age)
        return item
    }

    private func refresh(_ saved: [Page], _ scanned: [AppItem], capacity: Int = 2) -> [Page] {
        let scan = AppCatalogSnapshot(apps: Dictionary(uniqueKeysWithValues: scanned.map { ($0.id, $0) }),
                                      ordered: scanned, orderedFolders: [])
        return CatalogGrouping.refresh(saved, from: scan, capacity: capacity, hidden: [], excluded: []).pages
    }

    @MainActor
    func testHeaderRenditionsFollowDisplayScaleAndKeepGridArtwork() async throws {
        let cache = IconCache.shared
        let item = AppItem(bundleIdentifier: "com.apple.calculator", displayName: "Calculator",
                           bundleURL: URL(filePath: "/System/Applications/Calculator.app"), isSystemApp: true)
        // Snapshot representations can report the screen's backing size
        // for both scales. Inspect the underlying raster instead.
        func width(_ image: NSImage) -> Int {
            image.cgImage(forProposedRect: nil, context: nil, hints: nil)?.width ?? 0
        }
        let deadline = ContinuousClock.now + .seconds(4)
        while ContinuousClock.now < deadline {
            let one = cache.shortcutIcon(for: item, displayScale: 1)
            let two = cache.shortcutIcon(for: item, displayScale: 2)
            if width(one) == 32, width(two) == 64 {
                XCTAssertEqual(one.size.width, 32)
                XCTAssertEqual(two.size.width, 32)
                XCTAssertTrue(one === cache.shortcutIcon(for: item, displayScale: 1))
                XCTAssertTrue(two === cache.shortcutIcon(for: item, displayScale: 2))
                XCTAssertGreaterThanOrEqual(width(cache.appIcon(for: item)), 160)
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Missing 1x or 2x shortcut rendition")
    }

    @MainActor
    func testReplacementDuringWarmupDiscardsTheOldIconAndReloadsOnce() async throws {
        let item = app("Replacement")
        let loaded = expectation(description: "Replaced app rendered")
        var renders = 0
        let cache = IconCache { _, _ in
            renders += 1
            if renders == 2 { loaded.fulfill() }
            return nil
        }
        // The first request has been scheduled but the renderer has not run yet.
        _ = cache.appIcon(for: item)
        cache.invalidate(item)
        cache.invalidate(item)
        _ = cache.appIcon(for: item)
        await fulfillment(of: [loaded], timeout: 2)
        _ = cache.appIcon(for: item)
        await Task.yield()
        XCTAssertEqual(renders, 2)
    }

    func testDuplicateScanEntriesOnlyDiscoverAndAppendAnAppOnce() {
        let a = app("A"), b = app("B")
        let scan = AppCatalogSnapshot(apps: [a.id: a, b.id: b], ordered: [a, b, b, a], orderedFolders: [])
        let result = CatalogGrouping.refresh([Page(items: [.app(a)])], from: scan,
                                             capacity: 2, hidden: [], excluded: [])
        XCTAssertEqual(result.discovered, [b])
        XCTAssertEqual(result.pages.map(\.items), [[.app(a), .app(b)]])
    }

    func testNewSystemAppsCannotInsertPagesOrShiftContinuousPositions() {
        let system = app("System", system: true)
        let a = app("A"), z = app("Z", age: 500)
        let original = [Page(items: [.app(system)]), Page(items: [.app(z), .app(a)])]
        let pages = refresh(original, [app("B"), a, app("C", system: true), z, system, app("D", system: true)])
        XCTAssertEqual(Array(pages.prefix(2)), original)
        XCTAssertEqual(pages.map { $0.items.map(\.displayName) }, [["System"], ["Z", "A"], ["B", "C"], ["D"]])
        XCTAssertEqual(ContinuousGrid(pages: pages).index(ofID: GridItem.app(a).id), 2)
    }

    func testLegacySafariClassificationUpdatesMetadataWithoutChangingItsSlot() throws {
        let system = app("System", system: true), user = app("User")
        let safari = app(AppItem.safariID)
        let old = [Page(items: [.app(system)]), Page(items: [.app(user), .app(safari)])]
        let legacy = LayoutState(version: 1, pages: old, hiddenBundleIdentifiers: [], lastSelectedPage: 1)
        let saved = try JSONDecoder().decode(LayoutState.self, from: JSONEncoder().encode(legacy))
        let pages = refresh(saved.pages, [app(AppItem.safariID, system: true), system, user])
        XCTAssertEqual(pages.map(\.id), old.map(\.id))
        XCTAssertEqual(pages.flatMap(\.items).map(\.id), old.flatMap(\.items).map(\.id))
        XCTAssertEqual(pages[1].items[1].app?.isSystemApp, true)
    }

    func testMissingAppsReserveSlotsAcrossScansRestartAndReinstallation() throws {
        let a = app("A"), b = app("B"), c = app("C"), d = app("D")
        let group = FolderItem(name: "Mine", children: [c, d])
        let before = [Page(items: [.app(a), .app(b)]), Page(items: [.folder(group)])]
        var pages = refresh(before, [b, d])
        pages = refresh(pages, [b, d])
        XCTAssertTrue(pages[0].items[0].isVacant)
        XCTAssertEqual(pages[0].items[1].app?.id, b.id)
        XCTAssertEqual(pages[1].items[0].folder?.children[1].id, d.id)
        XCTAssertEqual(pages[1].items[0].folder?.children.first?.isHidden, true)
        let saved = try JSONDecoder().decode([Page].self, from: JSONEncoder().encode(pages))
        XCTAssertEqual(refresh(saved, [d, b, c, a]), before)
        let empty = refresh(before, [])
        XCTAssertTrue(empty.flatMap(\.items).allSatisfy(\.isVacant))
        XCTAssertTrue(LauncherSearchIndex(pages: empty).results(for: "Mine").isEmpty)
        XCTAssertTrue(LauncherSearchIndex(pages: empty).results(for: "A").isEmpty)
        XCTAssertEqual(refresh(empty, [c, a, b, d]), before)
    }

    func testSafariIsSystemEvenIfSandboxCannotResolveCryptex() {
        let url = URL(fileURLWithPath: "/Applications/Safari.app")
        XCTAssertTrue(AppItem.isSystemBundle(url, identifier: AppItem.safariID, resolved: url))
        XCTAssertFalse(AppItem.isSystemBundle(url, identifier: "com.example.Browser", resolved: url))
        var discoveries = AppDiscovery()
        discoveries.discover([app(AppItem.safariID)], now: now)
        let updated = app(AppItem.safariID, system: true)
        let result = discoveries.highlights(in: [updated.id: updated], now: now)
        XCTAssertTrue(result.newIDs.isEmpty)
        XCTAssertTrue(result.recent.isEmpty)
    }

    func testFinderFolderUsesOldestChildAndLegacyDatesAreOptional() throws {
        let a = app("A", age: 5), b = app("B", age: 10), c = app("C")
        let folder = GridItem.folder(FolderItem(name: "Group", children: [c,b]))
        XCTAssertTrue(CatalogOrder.older(folder, .app(a)))
        var legacy = a
        legacy.installedAt = nil
        let decoded = try JSONDecoder().decode(AppItem.self, from: JSONEncoder().encode(legacy))
        XCTAssertNil(decoded.installedAt)
        XCTAssertTrue(CatalogOrder.older(.app(decoded), folder))
    }

    func testNewAppsSurviveRestartAndClearIndependentlyAfterLaunchOrExpiry() throws {
        let suite = "DiscoveryTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let a = app("A", age: 50), b = app("B"), c = app("C", system: true)
        let apps = [a.id:a, b.id:b, c.id:c]
        var state = AppDiscovery()
        XCTAssertTrue(state.highlights(in: apps, now: now).recent.isEmpty)
        state.discover([a,b,c], now: now)
        state.save(to: defaults)
        var next = AppDiscovery.load(from: defaults)
        XCTAssertEqual(next.highlights(in: apps, now: now).recent, [b,a])
        next.launched(b.id, now: now)
        next.discover([a,b], now: now.addingTimeInterval(4 * 86400))
        XCTAssertEqual(next.highlights(in: apps, now: now).newIDs, [a.id])
        next.retain(visibleIDs: Set(apps.keys), now: now.addingTimeInterval(7 * 86400))
        XCTAssertTrue(next.highlights(in: apps, now: now).newIDs.isEmpty)
    }

    func testLauncherIsNeverNewAndLegacyCleanupPreservesOtherAppsAndPins() throws {
        let suite = "DiscoveryTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let launcher = app(try XCTUnwrap(Bundle.main.bundleIdentifier))
        let other = app("test.other")
        let apps = [launcher.id: launcher, other.id: other]
        let legacy: [String: Any] = [
            "discoveries": [launcher.id: now.timeIntervalSinceReferenceDate,
                            other.id: now.timeIntervalSinceReferenceDate],
            "usage": [String: Any]()
        ]
        defaults.set(try JSONSerialization.data(withJSONObject: legacy), forKey: "LaunchSpace.discovery.v1")
        var state = AppDiscovery.load(from: defaults)
        XCTAssertEqual(state.highlights(in: apps, now: now).recent, [other])
        state.discover([launcher], now: now)
        state.save(to: defaults)
        let restored = AppDiscovery.load(from: defaults)
        XCTAssertEqual(restored, state)
        let highlights = restored.highlights(in: apps, pinnedIDs: [launcher.id], now: now)
        XCTAssertEqual(highlights.newIDs, [other.id])
        XCTAssertEqual(highlights.pinned, [launcher])
    }

    func testEveryNewAppHasBadgeEvenWhenHeaderIsFull() {
        let apps = (0..<10).map { app("App\($0)", age: Double($0)) }
        var state = AppDiscovery()
        state.discover(apps, now: now)
        let result = state.highlights(in: Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) }), now: now)
        XCTAssertEqual(result.recent, Array(apps.prefix(5)))
        XCTAssertEqual(result.newIDs.count, 10)
    }

    func testPinnedShortcutsKeepTheirOrderWithoutConsumingSuggestionsOrLosingBadges() {
        let a = app("A"), b = app("B"), c = app("C"), d = app("D")
        let apps = [a.id: a, b.id: b, c.id: c, d.id: d]
        var state = AppDiscovery()
        state.discover([a, b], now: now)
        for id in [c.id, d.id] {
            state.launched(id, now: now.addingTimeInterval(-10))
            state.launched(id, now: now.addingTimeInterval(-5))
            state.launched(id, now: now)
        }
        let result = state.highlights(in: apps, pinnedIDs: [c.id, "offline", a.id], now: now)
        XCTAssertEqual(result.pinned, [c, a])
        XCTAssertEqual(result.recent, [b])
        XCTAssertEqual(result.frequent, [d])
        XCTAssertEqual(result.newIDs, [a.id, b.id])
        XCTAssertTrue(state.highlights(in: apps, now: now).frequent.contains(c))
    }

    func testPinStripCanScrollToEveryAppAndShrinksToFit() {
        let compact = PinnedStripLayout(width: 44, count: 3)
        XCTAssertFalse(compact.showsPin)
        XCTAssertEqual(compact.viewport, 36)
        XCTAssertEqual(compact.limit, 76)
        let fit = PinnedStripLayout(width: 240, count: 3)
        XCTAssertEqual(fit.viewport, 112)
        XCTAssertEqual(fit.limit, 0)
        let overflow = PinnedStripLayout(width: 146, count: 12)
        XCTAssertTrue(overflow.showsPin)
        XCTAssertEqual(overflow.viewport, 112)
        XCTAssertEqual(overflow.limit, 9 * 38)
    }

    @MainActor
    func testIconWarmupStartsOnTheSelectedPageAndLooksAheadAtLaunch() {
        let apps = (0..<8).map { app(String($0)) }
        let pages = apps.map { Page(items: [.app($0)]) }
        for (center, order) in [(0, [0, 1, 2, 3, 4]), (4, [4, 5, 3, 6, 2]), (7, [7, 6, 5, 4, 3])] {
            XCTAssertEqual(IconCache.warmupPaths(pages: pages, around: center, pixels: 192),
                           order.map { apps[$0].bundleURL.path })
        }
        XCTAssertTrue(IconCache.warmupPaths(pages: [], around: 0, pixels: 192).isEmpty)
    }

    @MainActor
    func testIconWarmupSkipsHiddenAppsDuplicatesAndOffscreenFolderChildren() {
        var hidden = app("Hidden")
        hidden.isHidden = true
        let children = (0..<15).map { app(String($0)) }
        let folder = FolderItem(name: "Test", children: children)
        let pages = [Page(items: [.app(hidden), .app(children[0]), .folder(folder)])]
        let paths = IconCache.warmupPaths(pages: pages, around: 0, pixels: 224)
        XCTAssertEqual(paths, children.prefix(9).map { $0.bundleURL.path })
    }

    @MainActor
    func testIconWarmupLeavesCacheSpaceForFoldersAtLargestSize() {
        let pages = (0..<6).map { page in
            Page(items: (0..<35).map { .app(app("\(page)-\($0)")) })
        }
        let paths = IconCache.warmupPaths(pages: pages, around: 0, pixels: 256)
        XCTAssertGreaterThanOrEqual(paths.count, 3 * 35)
        XCTAssertLessThanOrEqual(paths.count * 256 * 256 * 4, 36 * 1024 * 1024)
    }

    func testHidingFrequentAppsKeepsPinsLatestAndBadges() {
        let latest = app("New")
        let highlights = AppHighlights(pinned: [app("Pin")], recent: [latest],
                                       frequent: [app("Used")], newIDs: [latest.id])
        let hidden = highlights.forHeader(showFrequentApps: false)
        XCTAssertTrue(hidden.frequent.isEmpty)
        XCTAssertEqual(hidden.pinned, highlights.pinned)
        XCTAssertEqual(hidden.recent, highlights.recent)
        XCTAssertEqual(hidden.newIDs, highlights.newIDs)
        XCTAssertEqual(highlights.forHeader(showFrequentApps: true).frequent.map(\.id), ["Used"])
    }

    func testLeftSuggestionsShareSpaceWithoutDisplacingFrequentApps() {
        let single = SuggestionLayout(width: 90, recentCount: 1, frequentCount: 3, titleWidth: 80)
        XCTAssertEqual(single.latest, 1)
        XCTAssertEqual(single.frequent, 0)
        let narrow = SuggestionLayout(width: 180, recentCount: 5, frequentCount: 5, titleWidth: 80)
        XCTAssertEqual(narrow.latest, 1)
        XCTAssertEqual(narrow.frequent, 3)
        XCTAssertFalse(narrow.titles)
        let medium = SuggestionLayout(width: 218, recentCount: 2, frequentCount: 5, titleWidth: 80)
        XCTAssertEqual(medium.latest, 1)
        XCTAssertEqual(medium.frequent, 4)
        let wide = SuggestionLayout(width: 490, recentCount: 5, frequentCount: 6, titleWidth: 80)
        XCTAssertEqual(wide.latest, 5)
        XCTAssertEqual(wide.frequent, 5)
        XCTAssertTrue(wide.titles)
        let opened = SuggestionLayout(width: 180, recentCount: 0, frequentCount: 3, titleWidth: 40)
        XCTAssertEqual(opened.latest, 0)
        XCTAssertEqual(opened.frequent, 3)
        XCTAssertTrue(opened.titles)
    }

    func testOldHelperScoresAreRemovedButExplicitHelperLaunchesSurviveRestart() throws {
        let suite = "DiscoveryTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let helper = app("com.apple.archiveutility", system: true)
        let ordinary = app("com.apple.Preview", system: true)
        let launcher = app(AppItem.launcherID)
        let apps = Dictionary(uniqueKeysWithValues: [helper, ordinary, launcher].map { ($0.id, $0) })
        let old = ["score": 4.0, "lastLaunch": now.timeIntervalSinceReferenceDate]
        let legacy = ["usage": [helper.id: old, ordinary.id: old, launcher.id: old], "discoveries": [:]]
        defaults.set(try JSONSerialization.data(withJSONObject: legacy), forKey: "LaunchSpace.discovery.v1")
        var state = AppDiscovery.load(from: defaults)
        for i in 1...10 {
            let time = now.addingTimeInterval(Double(i * 5))
            state.launched(helper.id, source: .workspace, now: time)
            state.launched(launcher.id, source: .search, now: time)
        }
        XCTAssertEqual(state.highlights(in: apps, now: now).frequent, [ordinary])
        for i in 1...3 { state.launched(helper.id, source: .launcher, now: now.addingTimeInterval(Double(i * 5 + 50))) }
        state.save(to: defaults)
        let restored = AppDiscovery.load(from: defaults)
        let later = now.addingTimeInterval(75)
        XCTAssertEqual(restored.highlights(in: apps, now: later).frequent, [ordinary, helper])
        XCTAssertEqual(restored.highlights(in: apps, excludedFromFrequent: [ordinary.id], now: later).frequent, [helper])
        XCTAssertEqual(restored.highlights(in: apps, pinnedIDs: [ordinary.id],
                                           excludedFromFrequent: [ordinary.id], now: later).pinned, [ordinary])
    }

    func testLaunchSourcesDeduplicateAndFavorSearchOverExternalOpens() {
        let search = app("search"), grid = app("grid"), external = app("external")
        let apps = Dictionary(uniqueKeysWithValues: [search, grid, external].map { ($0.id, $0) })
        let start = Calendar.current.startOfDay(for: now).addingTimeInterval(3600)
        var state = AppDiscovery()
        for i in 0..<2 {
            let time = start.addingTimeInterval(Double(i * 5))
            XCTAssertTrue(state.launched(search.id, source: .workspace, now: time))
            XCTAssertTrue(state.launched(search.id, source: .search, now: time))
            XCTAssertTrue(state.launched(grid.id, source: .launcher, now: time))
            XCTAssertFalse(state.launched(grid.id, source: .workspace, now: time))
            state.launched(external.id, source: .workspace, now: time)
        }
        XCTAssertTrue(state.highlights(in: apps, now: start.addingTimeInterval(6)).frequent.isEmpty)
        let third = start.addingTimeInterval(10)
        state.launched(search.id, source: .search, now: third)
        state.launched(grid.id, source: .launcher, now: third)
        state.launched(external.id, source: .workspace, now: third)
        XCTAssertEqual(state.highlights(in: apps, now: third).frequent, [search, grid])
    }

    func testReturningOnAnotherDayOutranksSameDayOpens() {
        let daily = app("daily"), burst = app("burst")
        let apps = [daily.id: daily, burst.id: burst]
        var state = AppDiscovery()
        let noon = Calendar.current.startOfDay(for: now).addingTimeInterval(12 * 3600)
        state.launched(daily.id, now: noon.addingTimeInterval(-86400))
        state.launched(daily.id, now: noon)
        state.launched(burst.id, now: noon.addingTimeInterval(-10))
        state.launched(burst.id, now: noon)
        XCTAssertEqual(state.highlights(in: apps, now: noon).frequent, [daily])
    }

    func testFrequentSuggestionsAreLimitedToFiveAfterFilteringPins() {
        var state = AppDiscovery()
        let apps = (0..<7).map { app("App\($0)") }
        for (index, app) in apps.enumerated() {
            for launch in 0..<(index + 2) {
                state.launched(app.id, now: now.addingTimeInterval(Double(launch * 5)))
            }
        }
        let result = state.highlights(in: Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) }),
                                      pinnedIDs: [apps[5].id], now: now.addingTimeInterval(40))
        XCTAssertEqual(result.frequent, [apps[6], apps[4], apps[3], apps[2], apps[1]])
    }

    func testLaunchDeduplicationRecencyAndHiddenAppRemoval() {
        let a = app("A"), b = app("B")
        let apps = [a.id:a, b.id:b]
        var state = AppDiscovery()
        state.launched(b.id, now: now.addingTimeInterval(-1))
        state.launched(b.id, now: now)
        XCTAssertTrue(state.highlights(in: apps, now: now).frequent.isEmpty)
        for i in 1...6 { state.launched(a.id, now: now.addingTimeInterval(-14 * 86400 + Double(i) * 5)) }
        for i in 1...3 { state.launched(b.id, now: now.addingTimeInterval(Double(i) * 5)) }
        XCTAssertEqual(state.highlights(in: apps, now: now.addingTimeInterval(20)).frequent, [b, a])
        state.retain(visibleIDs: [a.id], now: now.addingTimeInterval(20))
        XCTAssertEqual(state.highlights(in: apps, now: now.addingTimeInterval(20)).frequent, [a])
    }

    func testUnchangedCatalogIgnoresScanTimeButDetectsNewPaths() {
        func snapshot(_ item: AppItem) -> AppCatalogSnapshot {
            AppCatalogSnapshot(apps: [item.id:item], ordered: [item], orderedFolders: [])
        }
        var a = app("App")
        let first = snapshot(a)
        a.lastSeenAt = now
        XCTAssertTrue(first.matches(snapshot(a)))
        a.bundleModifiedAt = now
        XCTAssertFalse(first.matches(snapshot(a)))
        a.bundleModifiedAt = nil
        a.bundleURL = URL(filePath: "/Applications/New/App.app")
        XCTAssertFalse(first.matches(snapshot(a)))
    }

    @MainActor
    func testMonitorSeesChangesInsideExistingNestedSuite() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let suite = root.appending(path: "Suite/Utilities", directoryHint: .isDirectory)
        try fm.createDirectory(at: suite, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let monitor = ApplicationDirectoryMonitor()
        let change = expectation(description: "nested application detected")
        monitor.onChange = { change.fulfill() }
        monitor.start(roots: [root])
        defer { monitor.stop() }
        try fm.createDirectory(at: suite.appending(path: "Tool.app/Contents"), withIntermediateDirectories: true)
        await fulfillment(of: [change], timeout: 5)
    }

    func testHiddenFolderScrollViewAlwaysHasInvertibleTransform() {
        for size in [CGSize.zero, CGSize(width: 720, height: 420), CGSize(width: 1440, height: 775)] {
            let metrics = FolderPanelMetrics(size: size, itemCount: 36)
            for source in [CGRect.zero, .null, .infinite, CGRect(x: 5, y: 5, width: 72, height: 72)] {
                let scale = metrics.collapsedScale(from: source)
                XCTAssertTrue(scale.isFinite && scale > 0 && scale <= 1)
            }
        }
    }

    func testFolderShellInterpolatesFromIconWithoutChangingCenterPath() {
        let icon = CGRect(x: 100, y: 350, width: 70, height: 70)
        let panel = CGRect(x: 80, y: 60, width: 960, height: 540)
        for t: CGFloat in [0, 0.25, 0.5, 0.75, 1] {
            let bounds = FolderShell(source: icon, destination: panel, radius: 28, progress: t)
                .path(in: .zero).boundingRect
            XCTAssertEqual(bounds.midX, icon.midX + (panel.midX - icon.midX) * t, accuracy: 0.01)
            XCTAssertEqual(bounds.midY, icon.midY + (panel.midY - icon.midY) * t, accuracy: 0.01)
            XCTAssertEqual(bounds.width, icon.width + (panel.width - icon.width) * t, accuracy: 0.01)
        }
    }
}
