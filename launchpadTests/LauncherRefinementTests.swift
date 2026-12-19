import XCTest
@testable import OrbitPad

final class LauncherRefinementTests: XCTestCase {
    private func app(_ id: String) -> AppItem {
        AppItem(bundleIdentifier: id, displayName: id, bundleURL: URL(filePath: "/Apps/\(id).app"),
                isSystemApp: false)
    }

    private func group(_ children: [AppItem]) -> CatalogFolder {
        CatalogFolder(id: UUID(), name: "Tools", sourceURL: URL(filePath: "/Apps/Tools"), children: children)
    }

    private func refresh(_ pages: [Page], group: CatalogFolder, hidden: Set<String> = [],
                         excluded: Set<String> = []) -> [Page] {
        var apps = Dictionary(uniqueKeysWithValues: group.children.map { ($0.id, $0) })
        for item in pages.flatMap(\.items) {
            for app in item.folder?.children ?? [item.app].compactMap({ $0 }) { apps[app.id] = app }
        }
        let scan = AppCatalogSnapshot(apps: apps, ordered: Array(apps.values), orderedFolders: [group])
        return CatalogGrouping.refresh(pages, from: scan, capacity: 35, hidden: hidden, excluded: excluded).pages
    }

    func testRefreshNeverRegroupsExistingLooseAppsAcrossPages() {
        let a = app("A"), b = app("B"), other = app("Other")
        let tools = group([a, b])
        let pages = [Page(items: [.app(other), .app(b)]), Page(items: [.app(a)])]
        XCTAssertEqual(refresh(pages, group: tools), pages)
        let initial = [Page(items: [.app(other)])]
        let result = refresh(initial, group: tools)
        XCTAssertEqual(result[0].items, [.app(other), .folder(FolderItem(id: tools.id, name: "Tools", children: [a, b]))])
        XCTAssertEqual(refresh(result, group: tools), result)
    }

    func testRefreshOnlyAppendsNewChildrenAndPreservesCustomFoldersRenamesAndEjections() {
        let a = app("A"), b = app("B"), c = app("C"), d = app("D"), e = app("E"), f = app("F")
        let tools = group([a, b, c, d, e, f])
        let original = FolderItem(id: tools.id, name: "My tools", children: [b, a])
        let manual = FolderItem(name: "Custom", children: [d, app("X")])
        let pages = [Page(items: [.folder(manual), .app(c), .folder(original), .app(e)])]
        let result = refresh(pages, group: tools, excluded: [e.id])
        XCTAssertEqual(result[0].items, [.folder(manual), .app(c), .folder(FolderItem(id: tools.id,
                                     name: "My tools", children: [b, a, f])), .app(e)])
    }

    func testFullFoldersLeaveOverflowVisibleAndSingleAppsStayLoose() {
        let apps = (0...FolderItem.maxChildren).map { app("tool-\($0)") }
        let tools = group(apps)
        let result = refresh([Page()], group: tools)
        XCTAssertEqual(result[0].items.first?.folder?.children.count, FolderItem.maxChildren)
        XCTAssertEqual(result[0].items.last?.app, apps.last)
        let singleton = [Page(items: [.app(apps[1])])]
        XCTAssertEqual(refresh(singleton, group: group([apps[0], apps[1]]), hidden: [apps[0].id]), singleton)
    }

    func testRemovalCompactsOnlyAffectedPagesAndFoldersIncludingLegacyHiddenSlots() {
        let a = app("A"), b = app("B"), c = app("C"), d = app("D"), e = app("E"), f = app("F")
        var legacy = b
        legacy.isHidden = true
        let folder = FolderItem(name: "Tools", children: [d, e, f])
        let pages = [Page(items: [.app(a), .app(legacy), .app(c)]), Page(items: [.folder(folder)])]
        let compacted = refresh(pages, group: group([b, e]), hidden: [b.id, e.id])
        XCTAssertEqual(compacted.map(\.id), pages.map(\.id))
        XCTAssertEqual(compacted[0].items, [.app(a), .app(c)])
        XCTAssertEqual(compacted[1].items.first?.folder?.children, [d, f])
        let removed = GridLayoutEditor.removing([a.id, c.id], from: compacted)
        XCTAssertEqual(removed.pages, [compacted[1]])
        let empty = GridLayoutEditor.removing([d.id, f.id], from: removed.pages)
        XCTAssertEqual(empty.pages.count, 1)
        XCTAssertTrue(empty.pages[0].items.isEmpty)
        XCTAssertEqual(empty.changedFolders, [folder.id])
    }

    func testLayoutWritesAreOrderedAndFlushedWithoutDebounce() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = LayoutRepository(directory: directory)
        let empty = try await repository.load()
        XCTAssertTrue(empty.pages[0].items.isEmpty)
        var layout = LayoutState.empty
        for index in 0..<10 {
            layout.pages[0].items = [.app(app("app-\(index)"))]
            repository.save(layout)
        }
        repository.flush()
        let restored = try await LayoutRepository(directory: directory).load()
        XCTAssertEqual(restored.pages, layout.pages)
    }

    @MainActor
    func testUnreadableAndNewerLayoutsAreNotReplacedOnLaunch() async throws {
        let suite = UUID().uuidString
        let directory = FileManager.default.temporaryDirectory.appending(path: suite)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: directory)
            defaults.removePersistentDomain(forName: suite)
        }
        let repository = LayoutRepository(directory: directory)
        let file = directory.appending(path: "layout.json")
        var future = LayoutState.empty
        future.version += 1
        for original in [Data("{".utf8), try JSONEncoder().encode(future)] {
            try original.write(to: file)
            let model = OrbitPadViewModel(catalog: AppCatalogService(searchRoots: []),
                                          repository: repository, defaults: defaults)
            await model.bootstrap()
            repository.flush()
            XCTAssertEqual(try Data(contentsOf: file), original)
        }
    }

    @MainActor
    func testKeyboardAndDraggedAppsRespectReservedSlots() throws {
        var missing = app("missing")
        missing.isHidden = true
        let a = GridItem.app(app("A")), b = GridItem.app(app("B")), gap = GridItem.app(missing)
        let pages = [Page(items: [a, b, gap])]
        let moved = try XCTUnwrap(GridLayoutEditor.reordered(pages: pages, droppedId: a.id, targetId: gap.id))
        XCTAssertEqual(moved[0].items, [gap, b, a])
        XCTAssertEqual(ContinuousGrid.reordered(pages: pages, source: a.id, target: gap.id), moved)
        XCTAssertEqual(OrbitPadViewModel.nextGridItemIndex(current: 0, count: 3, columns: 7, direction: .right,
                                                          selectable: { $0 != 1 }), 2)
        XCTAssertNil(OrbitPadViewModel.nextGridItemIndex(current: nil, count: 3, columns: 7, direction: .right,
                                                        selectable: { _ in false }))
    }

    func testLayoutWithoutGroupingMetadataCanBeUpgradedAndSaved() throws {
        let legacy = try JSONEncoder().encode(LayoutState.empty)
        var restored = try JSONDecoder().decode(LayoutState.self, from: legacy)
        XCTAssertNil(restored.ungroupedAppIDs)
        restored.ungroupedAppIDs = ["manual"]
        let exported = try JSONDecoder().decode(LayoutState.self, from: JSONEncoder().encode(restored))
        XCTAssertEqual(exported.ungroupedAppIDs, ["manual"])
    }

    func testWheelCoalescesBurstsAndAllowsImmediateReverse() {
        var input = PagingInput()
        XCTAssertEqual(input.wheel(x: 0, y: -1, time: 0), .step(1))
        XCTAssertNil(input.wheel(x: -3, y: 0, time: 0.1))
        XCTAssertEqual(input.wheel(x: 1, y: 0, time: 0.11), .step(-1))
        XCTAssertEqual(input.wheel(x: 0, y: 1, time: 0.5), .step(-1))
        XCTAssertNil(input.wheel(x: 0, y: 0, time: 1))
    }

    func testVerticalTouchDoesNotDriftIntoHorizontalPaging() {
        var input = PagingInput()
        XCTAssertNil(input.move(x: 1, y: 2, time: 0))
        XCTAssertNil(input.move(x: 2, y: 15, time: 0.02))
        XCTAssertNil(input.move(x: 120, y: 2, time: 0.04))
        XCTAssertNil(input.finish(at: 0.05))
        XCTAssertFalse(input.isTracking)
    }

    func testCancelledOrHeldGestureDoesNotFlickOrReleaseTwice() {
        var input = PagingInput()
        XCTAssertEqual(input.move(x: -50, y: 0, time: 1), .offset(-50))
        XCTAssertEqual(input.finish(at: 1.01, cancelled: true), .release(distance: 0, velocity: 0))
        XCTAssertNil(input.finish(at: 1.02))
        _ = input.move(x: -50, y: 0, time: 2)
        XCTAssertEqual(input.finish(at: 2.5), .release(distance: -50, velocity: 0))
    }

    func testFlickIsConsistentAcrossSampleRatesAndReversals() throws {
        for rate in [60, 120] {
            var input = PagingInput()
            for i in 0..<(rate / 12) {
                _ = input.move(x: -1200 / CGFloat(rate), y: 0, time: Double(i) / Double(rate))
            }
            guard case .release(let distance, let velocity) = input.finish(at: 0.09) else {
                return XCTFail("Missing gesture release")
            }
            XCTAssertEqual(PagingInput.step(distance: distance, velocity: velocity, width: 1400), 1)
            XCTAssertEqual(PagingInput.step(distance: distance, velocity: -velocity, width: 1400), 0)
        }
        XCTAssertEqual(PagingInput.step(distance: 4, velocity: 3000, width: 1000), 0)
        XCTAssertEqual(PagingInput.step(distance: 245, velocity: 0, width: 1000), -1)
    }

    func testOverscrollIsBoundedAndReversesImmediately() {
        for (page, direction) in [(0, CGFloat(1)), (2, CGFloat(-1))] {
            var motion = PagingMotion(page: page)
            motion.track(distance: direction * 3000, width: 1000, count: 3)
            let edge = motion.position
            XCTAssertLessThan(abs(edge - CGFloat(page)), 0.11)
            motion.track(distance: direction * 2990, width: 1000, count: 3)
            XCTAssertEqual(motion.position, edge + direction * 0.01, accuracy: 0.0001)
            XCTAssertEqual(motion.destination(distance: direction * 2990, speed: 0, width: 1000, count: 3), page)
        }
    }

    func testPagingBeginsInEmptySpaceButNotOnAnIcon() {
        for size in [CGSize(width: 1440, height: 775), CGSize(width: 750, height: 1400)] {
            let grid = GridGeometry.resolve(forPanel: size)
            XCTAssertEqual(grid.dragSource(at: grid.iconCenter(0), count: 1), 0)
            XCTAssertNil(grid.dragSource(at: CGPoint(x: 1, y: grid.iconCenter(0).y), count: 1))
            XCTAssertNil(grid.dragSource(at: grid.iconCenter(1), count: 1))
        }
    }
}
