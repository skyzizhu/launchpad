import XCTest
@testable import OrbitPad

@MainActor
final class GridDragOperationTests: XCTestCase {
    private func app(_ name: String) -> GridItem {
        .app(AppItem(bundleIdentifier: name, displayName: name,
                     bundleURL: URL(filePath: "/Applications/\(name).app"), isSystemApp: false))
    }

    private func folder(_ names: [String]) -> FolderItem {
        FolderItem(name: "Tools", children: names.compactMap { app($0).app })
    }

    private func drop(_ drag: GridDragOperation, on target: GridDragDestination,
                      armed: Bool = false) throws -> GridDragOperation.Result {
        let placement = try XCTUnwrap(drag.placement(for: target, armed: armed))
        return try XCTUnwrap(drag.result(for: placement, folderName: "New"))
    }

    func testDirectCenterDropMergesButQuickOuterDropReordersAtEverySize() throws {
        let a = app("A"), b = app("B")
        for vertical in [false, true] {
            for size in LauncherIconSize.allCases {
                let grid = GridGeometry.resolve(forPanel: CGSize(width: 1440, height: 775), iconSize: size)
                let drag = GridDragOperation(item: a, pages: [Page(items: [a, b])], page: 0, vertical: vertical)
                let center = grid.iconCenter(1)
                func release(_ offset: CGFloat, scrolling: Bool = false) -> GridDragDestination {
                    drag.homeTarget(point: CGPoint(x: center.x + offset * grid.iconSize, y: center.y),
                                    width: 1440, geometry: grid, previous: .inactive,
                                    scrolling: scrolling, releasing: true)
                }
                let merged = try drop(drag, on: release(-0.18))
                XCTAssertEqual(merged.pages[0].items.first?.folder?.children.map(\.displayName), ["B", "A"])
                XCTAssertEqual(try drop(drag, on: release(-0.33)).pages[0].items, [b, a])
                XCTAssertNotNil(try drop(drag, on: release(-0.33), armed: true).folderID)
                XCTAssertEqual(try drop(drag, on: release(0.48), armed: true).pages[0].items, [b, a])
                XCTAssertEqual(release(0, scrolling: true), .reorder(b.id))
                drag.preview(.reorder(b.id))
                XCTAssertEqual(try drop(drag, on: release(0)).pages[0].items, [b, a])
            }
        }
    }

    func testCancelKeepsOnlyTheLiftedImageUntilLanding() {
        let a = app("A"), b = app("B")
        let pages = [Page(items: [a, b])]
        let session = GridDragSession()
        let operation = GridDragOperation(item: a, pages: pages, page: 0)
        session.begin(operation, offset: .zero, homeOffset: 0, folderOffset: 0)
        let pointer = CGPoint(x: 316, y: 102)
        session.move(to: pointer)
        operation.preview(.reorder(b.id))
        XCTAssertNotEqual(operation.pages, pages)
        XCTAssertTrue(session.cancelProjection(allowReturn: true, homeOffset: 0, folderOffset: 0))
        XCTAssertFalse(session.isDragging)
        XCTAssertEqual(session.appearance.itemID, a.id)
        XCTAssertEqual(session.item, a)
        XCTAssertEqual(session.position, pointer)
        XCTAssertEqual(operation.original, pages)
        session.land(at: .zero, reduceMotion: true)
        XCTAssertNil(session.appearance.itemID)
        XCTAssertNil(session.item)
    }

    func testCancelSkipsReturnAfterExportScrollOrFolderChange() {
        let a = app("A")
        let target = GridItem.folder(folder(["B", "C"]))
        let session = GridDragSession()
        func start() -> GridDragOperation {
            let operation = GridDragOperation(item: a, pages: [Page(items: [a, target])], page: 0, vertical: true)
            session.begin(operation, offset: .zero, homeOffset: 20, folderOffset: 0)
            return operation
        }
        func cancel(offset: CGFloat = 20) {
            XCTAssertFalse(session.cancelProjection(allowReturn: true, homeOffset: offset, folderOffset: 0))
            XCTAssertNil(session.item)
            XCTAssertNil(session.appearance.itemID)
            XCTAssertFalse(session.isExporting)
        }
        _ = start()
        session.isExporting = true
        cancel()
        _ = start()
        cancel(offset: 120)
        let operation = start()
        XCTAssertNotNil(operation.enterFolder(target.id, at: .zero))
        cancel()
    }

    func testExternalDragClearsHoverAndAllowsNextReorder() async throws {
        let a = app("A"), b = app("B")
        let pages = [Page(items: [a, b])]
        let session = GridDragSession()
        for vertical in [false, true] {
            let operation = GridDragOperation(item: a, pages: pages, page: 0, vertical: vertical)
            session.begin(operation, offset: .zero, homeOffset: 0, folderOffset: 0)
            XCTAssertFalse(session.isExporting)
            session.track(.hover(b.id, insertion: b.id)) { _ in XCTFail("Stale hover") }
            session.isExporting = true
            session.track(.inactive) { _ in XCTFail("Unexpected effect") }
            try await Task.sleep(for: .milliseconds(200))
            XCTAssertFalse(session.appearance.armed)
            XCTAssertEqual(operation.pages, pages)
            XCTAssertEqual(try drop(operation, on: .reorder(b.id)).pages.first?.items, [b, a])
            XCTAssertEqual(operation.original, pages)
            session.finish()
            XCTAssertFalse(session.isDragging)
            XCTAssertFalse(session.isExporting)
            XCTAssertNil(session.item)
        }
    }

    func testPassingOverNeighborDoesNotTriggerPrematureReorder() async throws {
        let a = app("A"), b = app("B")
        let drag = GridDragOperation(item: a, pages: [Page(items: [a, b])], page: 0)
        let session = GridDragSession()
        session.begin(drag, offset: .zero, homeOffset: 0, folderOffset: 0)
        defer { session.finish() }
        for x in [100, 110, 120] {
            session.move(to: CGPoint(x: x, y: 80))
            session.track(.reorder(b.id)) { _ in XCTFail("Unexpected effect") }
            try await Task.sleep(for: .milliseconds(65))
        }
        XCTAssertEqual(drag.pages, drag.original)
        let hover = GridDragDestination.hover(b.id, insertion: b.id)
        session.track(hover) { _ in }
        try await Task.sleep(for: .milliseconds(230))
        XCTAssertTrue(session.appearance.armed)
        XCTAssertEqual(drag.pages, drag.original)
        session.track(.reorder(b.id)) { _ in }
        XCTAssertFalse(session.appearance.armed)
        try await Task.sleep(for: .milliseconds(220))
        XCTAssertEqual(drag.pages[0].items, [b, a])
    }

    func testReversalKeepsVisibleNeighborUnderPointerWhileArming() throws {
        let a = app("A"), b = app("B"), c = app("C")
        let start = [Page(items: [a, b, c])]
        let drag = GridDragOperation(item: a, pages: start, page: 0)
        let grid = GridGeometry.resolve(forPanel: CGSize(width: 1440, height: 775))
        drag.preview(.reorder(c.id))
        XCTAssertEqual(drag.pages[0].items, [b, c, a])
        let target = drag.homeTarget(point: grid.iconCenter(1), width: 1440, geometry: grid,
                                     previous: .reorder(c.id), scrolling: false)
        XCTAssertEqual(target, .hover(c.id, insertion: b.id))
        let release = drag.homeTarget(point: grid.iconCenter(1), width: 1440, geometry: grid,
                                      previous: target, scrolling: false, releasing: true)
        XCTAssertEqual(release, .merge(c.id))
        drag.preview(target)
        XCTAssertEqual(drag.pages[0].items, [b, c, a])
        XCTAssertEqual(try drop(drag, on: target).pages[0].items, [b, a, c])
        let merged = try drop(drag, on: target, armed: true)
        XCTAssertEqual(merged.pages[0].items.last?.folder?.children.map(\.displayName), ["C", "A"])
        XCTAssertEqual(merged.pages[0].items.last?.folder?.name, "New")
        drag.preview(.hover(c.id, insertion: c.id))
        XCTAssertEqual(drag.pages, start)
        XCTAssertEqual(drag.original, start)
    }

    func testEveryReorderPreviewMatchesReleaseAcrossFullPages() throws {
        let items = (0..<70).map { app(String($0)) }
        let pages = [Page(items: Array(items.prefix(35))), Page(items: Array(items.suffix(35)))]
        for vertical in [false, true] {
            let drag = GridDragOperation(item: items[2], pages: pages, page: 0, vertical: vertical)
            for index in [34, 35, 68, 69, 1, 0, 3, 2] {
                let target: GridDragDestination = index == 2 ? .origin : .reorder(items[index].id)
                drag.preview(target)
                let result = try drop(drag, on: target)
                XCTAssertEqual(result.pages, drag.pages)
                XCTAssertEqual(result.pages.map(\.count), [35, 35])
                XCTAssertEqual(result.pages.flatMap(\.items)[index], items[2])
                XCTAssertEqual(Set(result.pages.flatMap(\.items)), Set(items))
                XCTAssertEqual(drag.original, pages)
            }
            XCTAssertEqual(drag.pages, pages)
        }
    }

    func testSpringLoadingCanAppendInsertOrLeaveWithoutEditingLayout() throws {
        let a = app("A"), tools = folder(["B", "C"])
        let target = GridItem.folder(tools).id
        let start = [Page(items: [a, .folder(tools)])]
        let drag = GridDragOperation(item: a, pages: start, page: 0)
        let direct = try drop(drag, on: .hover(target, insertion: target, folder: true))
        let anchor = CGPoint(x: 5, y: 5)
        let provisional = try XCTUnwrap(drag.enterFolder(target, at: anchor))
        let metrics = FolderPanelMetrics(size: CGSize(width: 1200, height: 700), itemCount: 3, iconPreference: .medium)
        let stationary = drag.folderTarget(point: anchor, metrics: metrics, folderPage: 0, offset: 0, rtl: false)
        XCTAssertEqual(stationary, .origin)
        XCTAssertEqual(try drop(drag, on: stationary).pages, direct.pages)
        XCTAssertEqual(provisional.children.map(\.displayName), ["B", "C", "A"])
        let point = metrics.iconCenter(at: 1, vertical: false, offset: 0, rtl: false)
        let slot = drag.folderTarget(point: point, metrics: metrics, folderPage: 0, offset: 0, rtl: false)
        XCTAssertEqual(slot, .folderSlot(1))
        drag.preview(slot)
        let inserted = try drop(drag, on: slot)
        XCTAssertEqual(inserted.pages[0].items.first?.folder?.children, drag.children)
        XCTAssertEqual(drag.children?.map(\.displayName), ["B", "A", "C"])
        XCTAssertTrue(drag.leaveFolder())
        XCTAssertNil(drag.children)
        XCTAssertNil(drag.springTarget)
        XCTAssertEqual(drag.pages, start)
        XCTAssertNil(drag.placement(for: .inactive, armed: false))
    }

    func testTransferBetweenFoldersOnFullPageRemovesOnlyTemporaryOverflow() throws {
        let source = folder(["A", "B"]), destination = folder(["C", "D"])
        let pages = [Page(items: [.folder(source), .folder(destination)])]
        let a = GridItem.app(source.children[0])
        let drag = GridDragOperation(item: a, pages: pages, page: 0, folder: source, capacity: 2)
        drag.preview(.folderSlot(1))
        XCTAssertEqual(try drop(drag, on: .folderSlot(1)).pages.first?.items.first?.folder?.children,
                       drag.children)
        XCTAssertTrue(drag.leaveFolder())
        XCTAssertEqual(drag.pages.map(\.count), [2, 1])
        let result = try drop(drag, on: .hover(GridItem.folder(destination).id, folder: true))
        XCTAssertEqual(result.pages.map(\.count), [2])
        XCTAssertEqual(result.pages[0].items.first, .app(source.children[1]))
        XCTAssertEqual(result.pages[0].items.last?.folder?.children.map(\.displayName), ["C", "D", "A"])
        XCTAssertEqual(result.ejectedID, a.app?.id)
        XCTAssertEqual(result.folderID, destination.id)
        XCTAssertEqual(drag.original, pages)
    }

    func testTemporaryPageSurvivesOnlyAnActualDrop() throws {
        let a = app("A"), b = app("B")
        let pages = [Page(items: [a, b])]
        let drag = GridDragOperation(item: a, pages: pages, page: 0)
        XCTAssertTrue(drag.preparePage(1))
        drag.page = 1
        XCTAssertFalse(drag.preparePage(2))
        drag.preview(.blank(1))
        XCTAssertEqual(try drop(drag, on: .blank(1)).pages.map(\.items), [[b], [a]])
        XCTAssertTrue(drag.preparePage(0))
        drag.page = 0
        XCTAssertEqual(try drop(drag, on: .origin).pages, pages)
        XCTAssertEqual(drag.original, pages)
    }

    func testReleaseAtFolderEdgeBeforeDwellUsesVisiblePage() throws {
        let source = folder((0..<36).map { String($0) })
        let drag = GridDragOperation(item: .app(source.children[0]), pages: [Page(items: [.folder(source)])],
                                     page: 0, folder: source)
        let metrics = FolderPanelMetrics(size: CGSize(width: 800, height: 500), itemCount: 36, iconPreference: .large)
        XCTAssertGreaterThan(metrics.pageCount, 1)
        for rtl in [false, true] {
            let point = CGPoint(x: rtl ? metrics.panelRect.minX + 1 : metrics.panelRect.maxX - 1,
                                y: metrics.panelRect.midY)
            XCTAssertEqual(drag.folderTarget(point: point, metrics: metrics, folderPage: 0, offset: 0, rtl: rtl),
                           .folderEdge(1))
            let target = drag.folderTarget(point: point, metrics: metrics, folderPage: 0, offset: 0,
                                           rtl: rtl, releasing: true)
            guard case .folderSlot(let slot) = target else { return XCTFail("Expected current page slot") }
            XCTAssertTrue(metrics.pageRange(0).contains(slot))
            let result = try drop(drag, on: target)
            XCTAssertEqual(result.pages[0].items.first?.folder?.children[slot], source.children[0])
        }
    }

    func testCancelledOrSupersededGestureCannotCommit() {
        let model = OrbitPadViewModel()
        let first = model.beginDrag(app("A"), vertical: false)
        let next = model.beginDrag(app("B"), vertical: true)
        XCTAssertFalse(model.endDrag(first, placement: .original))
        XCTAssertTrue(model.hasActiveDrag)
        XCTAssertFalse(model.endDrag(next, placement: nil))
        XCTAssertFalse(model.hasActiveDrag)
        XCTAssertFalse(model.endDrag(next, placement: .original))
    }
}
