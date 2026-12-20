import struct SwiftUI.Path
import XCTest
@testable import OrbitPad

final class GridInteractionTests: XCTestCase {
    @MainActor
    func testFirstDismissalCancelsRenameWithoutClosingOrSaving() {
        let model = OrbitPadViewModel()
        let folder = FolderItem(name: "Utilities", children: [])
        model.openFolderItem(folder)
        model.beginFolderRename(folder.id)
        XCTAssertTrue(model.endFolderRename())
        XCTAssertEqual(model.openFolder?.name, "Utilities")
        XCTAssertFalse(model.isRenamingFolder)
        XCTAssertFalse(model.endFolderRename())
    }

    @MainActor
    func testFolderRenameCannotLeakAcrossPresentations() {
        let model = OrbitPadViewModel()
        let first = FolderItem(name: "A", children: [])
        let second = FolderItem(name: "B", children: [])
        model.openFolderItem(first)
        model.beginFolderRename(first.id)
        model.openFolderItem(second)
        XCTAssertFalse(model.isRenamingFolder)
        model.beginFolderRename(first.id)
        XCTAssertFalse(model.isRenamingFolder)
        model.beginFolderRename(second.id)
        XCTAssertTrue(model.isRenamingFolder)
        model.closeFolder()
        model.openFolderItem(second)
        XCTAssertFalse(model.isRenamingFolder)
    }

    private func item(_ name: String) -> GridItem {
        .app(AppItem(bundleIdentifier: name, displayName: name, bundleURL: URL(filePath: "/Apps/\(name).app"),
                     isSystemApp: false))
    }

    func testCenterHoldUsesVisibleTargetButQuickReleaseUsesOriginalSlot() {
        let a = item("A"), b = item("B"), c = item("C")
        let zone = CGRect(x: 20, y: 20, width: 60, height: 60)
        func destination(_ visible: GridItem, x: CGFloat = 50, scrolling: Bool = false,
                         previous: GridDragDestination = .inactive) -> GridDragDestination {
            GridDropPolicy.destination(moving: a, original: b, visible: visible,
                                       point: CGPoint(x: x, y: 50), zone: zone,
                                       previous: previous, scrolling: scrolling)
        }
        let hover = GridDragDestination.hover(c.id, insertion: b.id)
        XCTAssertEqual(destination(c), hover)
        XCTAssertEqual(destination(c, x: 84, previous: hover), hover)
        XCTAssertEqual(destination(c, x: 95, previous: hover), .reorder(b.id))
        XCTAssertEqual(destination(c, scrolling: true), .reorder(b.id))
        XCTAssertEqual(destination(a), .hover(b.id, insertion: b.id))
        let folder = GridItem.folder(FolderItem(name: "Tools", children: [b, c].compactMap(\.app)))
        XCTAssertEqual(destination(folder), .hover(folder.id, insertion: b.id, folder: true))
    }

    func testFullFoldersAndFolderSourcesOnlyReorder() {
        let moving = item("A")
        let full = GridItem.folder(FolderItem(name: "Full", children: (0..<36).compactMap { item(String($0)).app }))
        for (source, target) in [(moving, full), (full, moving)] {
            let result = GridDropPolicy.destination(moving: source, original: target, visible: target,
                                                    point: .zero, zone: CGRect(x: -10, y: -10, width: 20, height: 20),
                                                    previous: .inactive, scrolling: false)
            XCTAssertEqual(result, .reorder(target.id))
        }
    }

    func testFolderReorderAcrossRowsAndReversalUsesOriginalOrder() throws {
        let children = (0..<36).compactMap { item(String($0)).app }
        let moving = children[3]
        for index in [0, 9, 35, 4, 3] {
            let preview = try XCTUnwrap(GridLayoutEditor.reorderedChildren(children, moving: moving.id, to: index))
            XCTAssertEqual(preview[index], moving)
            XCTAssertEqual(preview.filter { $0 != moving }, children.filter { $0 != moving })
        }
        XCTAssertNil(GridLayoutEditor.reorderedChildren(children, moving: moving.id, to: children.count))
        XCTAssertNil(GridLayoutEditor.reorderedChildren(children, moving: "missing", to: 0))
    }

    func testSpringLoadedFolderInsertsAtVisibleSlotWithoutDuplicatingSource() throws {
        let app = item("New")
        let folder = FolderItem(name: "Tools", children: ["A", "B", "C"].compactMap { item($0).app })
        let pages = [Page(items: [app, item("D")]), Page(items: [.folder(folder)])]
        let target = GridItem.folder(folder).id
        let result = try XCTUnwrap(GridLayoutEditor.mergedApp(pages: pages, droppedId: app.id, targetId: target,
                                                             folderName: "Unused", insertionIndex: 1))
        XCTAssertEqual(result.pages[0].items.map(\.displayName), ["D"])
        let updated = try XCTUnwrap(result.pages[1].items.first?.folder)
        XCTAssertEqual(updated.id, folder.id)
        XCTAssertEqual(updated.children.map(\.displayName), ["A", "New", "B", "C"])
        XCTAssertNil(GridLayoutEditor.mergedApp(pages: pages, droppedId: app.id, targetId: target,
                                                folderName: "Unused", insertionIndex: 4))
        XCTAssertEqual(pages[0].items.first, app)
        XCTAssertEqual(pages[1].items.first?.folder, folder)
    }

    func testNewPageIsOnlyAvailableWhenItWouldChangeTheLayout() throws {
        let a = item("A"), b = item("B")
        let initial = [Page(items: [a, b])]
        XCTAssertTrue(GridLayoutEditor.canAppendDragPage(to: initial, moving: a.id))
        let temporary = initial + [Page()]
        XCTAssertFalse(GridLayoutEditor.canAppendDragPage(to: temporary, moving: a.id))
        let result = try XCTUnwrap(GridLayoutEditor.movedToPage(pages: temporary, droppedId: a.id,
                                                               destinationPage: 1, capacity: 35))
        XCTAssertEqual(result.map(\.items), [[b], [a]])
        XCTAssertFalse(GridLayoutEditor.canAppendDragPage(to: result, moving: a.id))
        XCTAssertTrue(GridLayoutEditor.canAppendDragPage(to: result, moving: b.id))
        XCTAssertEqual(initial[0].items, [a, b])
    }

    func testFolderSlotRoundTripAcrossPagesScrollingAndRTL() {
        for count in [2, 9, 36] {
            let children = (0..<count).compactMap { item(String($0)).app }
            for preference in LauncherIconSize.allCases {
                let metrics = FolderPanelMetrics(size: CGSize(width: 800, height: 500), itemCount: count,
                                                 iconPreference: preference)
                for rtl in [false, true] {
                    for vertical in [false, true] {
                        for index in 0..<count {
                            let page = metrics.requiresScrolling && !vertical ? index / metrics.pageCapacity : 0
                            let base = metrics.iconCenter(at: index, vertical: vertical, offset: 0, rtl: rtl)
                            let offset = vertical ? max(0, base.y - metrics.panelRect.midY) : 0
                            let point = metrics.iconCenter(at: index, vertical: vertical, offset: offset, rtl: rtl)
                            XCTAssertEqual(metrics.dropIndex(at: point, page: page, vertical: vertical, offset: offset,
                                                             rtl: rtl, keeping: nil), index)
                            let source = metrics.dragSource(at: point, children: children, page: page, vertical: vertical,
                                                            offset: offset, rtl: rtl)
                            XCTAssertEqual(source?.app.id, children[index].id)
                            XCTAssertEqual(source?.center, point)
                            let label = CGPoint(x: point.x, y: point.y + metrics.iconSize / 2 + 19)
                            if metrics.panelRect.contains(label) {
                                let fromLabel = metrics.dragSource(at: label, children: children, page: page,
                                                                  vertical: vertical, offset: offset, rtl: rtl)
                                XCTAssertEqual(fromLabel?.app.id, children[index].id)
                            }
                        }
                    }
                }
            }
        }
    }

    func testFolderDragCanStartOnLabelButNotInGapOrVacantSlot() throws {
        let metrics = FolderPanelMetrics(size: CGSize(width: 1200, height: 710), itemCount: 3)
        var apps = ["A", "B", "C"].compactMap { item($0).app }
        apps[1].isHidden = true
        let a = metrics.iconCenter(at: 0, vertical: false, offset: 0, rtl: false)
        let b = metrics.iconCenter(at: 1, vertical: false, offset: 0, rtl: false)
        func source(_ point: CGPoint) -> AppItem? {
            metrics.dragSource(at: point, children: apps, page: 0, vertical: false, offset: 0, rtl: false)?.app
        }
        XCTAssertNil(source(b))
        XCTAssertNil(source(CGPoint(x: (a.x + b.x) / 2, y: a.y)))
        XCTAssertNil(source(CGPoint(x: a.x, y: a.y + metrics.iconSize / 2 + 2)))
        XCTAssertNil(source(CGPoint(x: a.x + 24, y: a.y + metrics.iconSize / 2 + 10)))
        XCTAssertEqual(source(CGPoint(x: a.x, y: a.y + metrics.iconSize / 2 + 10)), apps[0])
    }

    @MainActor
    func testFolderDropFollowsLiftedIconWhenPickedUpByLabel() {
        let children = (0..<18).compactMap { item(String($0)).app }
        let folder = FolderItem(name: "Test", children: children)
        let metrics = FolderPanelMetrics(size: CGSize(width: 800, height: 500),
                                         itemCount: children.count, iconPreference: .large)
        let operation = GridDragOperation(item: .app(children[0]), pages: [Page(items: [.folder(folder)])],
                                          page: 0, folder: folder)
        let icon = metrics.iconCenter(at: 1, vertical: false, offset: 0, rtl: false)
        let label = CGPoint(x: icon.x, y: icon.y + metrics.iconSize / 2 + 19)
        XCTAssertEqual(operation.folderTarget(point: label, iconCenter: icon, metrics: metrics,
                                              folderPage: 0, offset: 0, rtl: false, releasing: true),
                       .folderSlot(1))
    }

    @MainActor
    func testEdgeScrollStopsInTheMiddleAndAcceleratesNearBothEdges() {
        for height: CGFloat in [180, 480, 900] {
            let top = DragScrollDriver.velocity(y: 0, height: height)
            XCTAssertLessThan(top, 0)
            XCTAssertEqual(DragScrollDriver.velocity(y: height, height: height), -top, accuracy: 0.01)
            XCTAssertEqual(DragScrollDriver.velocity(y: height / 2, height: height), 0)
            XCTAssertGreaterThan(DragScrollDriver.velocity(y: 12, height: height), top)
        }
    }

    @MainActor
    func testCancelledFolderDragClearsProvisionalOrderAndTimers() async throws {
        let session = GridDragSession()
        let a = item("A")
        let b = item("B")
        let folder = FolderItem(name: "Tools", children: [try XCTUnwrap(b.app)])
        let op = GridDragOperation(item: a, pages: [Page(items: [a, .folder(folder)])], page: 0)
        session.begin(op, offset: .zero, homeOffset: 0, folderOffset: 0)
        XCTAssertNotNil(op.enterFolder(GridItem.folder(folder).id, at: .zero))
        op.preview(.folderSlot(0))
        XCTAssertNotNil(session.folderPreview)
        var fired = false
        session.track(.eject) { _ in fired = true }
        session.finish()
        session.begin(GridDragOperation(item: b, pages: [Page(items: [b])], page: 0),
                      offset: .zero, homeOffset: 0, folderOffset: 0)
        try await Task.sleep(for: .milliseconds(310))
        XCTAssertFalse(fired)
        XCTAssertNil(session.folderPreview)
        XCTAssertNil(session.operation?.springTarget)
        XCTAssertEqual(session.destination, .inactive)
        session.finish()
    }

    func testFullDestinationExchangesTrailingIconWithoutOverflow() throws {
        let source = Page(items: [item("One"), item("Two")])
        let full = Page(items: [item("A"), item("B"), item("C")])
        let pages = try XCTUnwrap(GridLayoutEditor.reordered(
            pages: [source, full], droppedId: source.items[0].id, targetId: full.items[1].id, capacity: 3))
        XCTAssertEqual(pages.map(\.id), [source.id, full.id])
        XCTAssertEqual(pages.map { $0.items.map(\.displayName) }, [["C", "Two"], ["A", "One", "B"]])
        XCTAssertEqual(Set(pages.flatMap(\.items)), Set(source.items + full.items))
    }

    func testLaunchTargetsExcludeTransparentEdgesAndCornersAtEverySize() {
        for preference in LauncherIconSize.allCases {
            let grid = GridGeometry.resolve(forPanel: CGSize(width: 1440, height: 775), iconSize: preference)
            let edge = grid.iconSize
            let rect = CGRect(x: 10, y: 15, width: edge, height: edge)
            let app = LaunchIconShape().path(in: rect)
            let artwork = edge * LaunchIconShape.artworkRatio
            let source = CGRect(x: rect.midX - artwork / 2, y: rect.midY - artwork / 2, width: artwork, height: artwork)
            let folder = FolderShell(source: source, destination: rect, radius: 28, progress: 0).path(in: rect)
            for path in [app, folder] {
                XCTAssertTrue(path.contains(CGPoint(x: rect.midX, y: rect.midY)))
                XCTAssertTrue(path.contains(CGPoint(x: rect.midX, y: rect.minY + edge * 0.15)))
                XCTAssertFalse(path.contains(CGPoint(x: rect.minX + 1, y: rect.midY)))
                XCTAssertFalse(path.contains(CGPoint(x: rect.maxX - 1, y: rect.maxY - 1)))
                XCTAssertFalse(path.contains(CGPoint(x: rect.midX, y: rect.maxY + 1)))
            }
            XCTAssertEqual(folder.boundingRect.width, edge * 104 / 128, accuracy: 0.01)
            XCTAssertEqual(app.boundingRect, folder.boundingRect)
        }
    }

    func testHomeGridSpacingKeepsRowPitchAndLabelHitTargets() {
        for size in [CGSize(width: 1440, height: 775), CGSize(width: 580, height: 920),
                     CGSize(width: 720, height: 420)] {
            let searchBottom = LauncherLayout.verticalPadding(for: size.height) + LauncherLayout.searchHeight
            XCTAssertEqual(LauncherLayout.gridTop(for: size.height) - searchBottom, 8, accuracy: 0.01)
            for preference in LauncherIconSize.allCases {
                let grid = GridGeometry.resolve(forPanel: size, iconSize: preference)
                let pitch = LauncherLayout.gridSize(in: size).height / CGFloat(grid.rows)
                let previousGap = min(6, pitch * 0.04) * (preference == .large ? 0.75 : 1)
                XCTAssertEqual(grid.labelSpacing, previousGap - 2, accuracy: 0.01)
                XCTAssertEqual(grid.itemHeight + grid.lineSpacing, pitch, accuracy: 0.01)
                for layout in [grid, grid.continuous(itemCount: 70)] {
                    for slot in [0, layout.capacity - 1] {
                        var label = layout.iconCenter(slot)
                        label.y += layout.iconSize / 2 + layout.labelSpacing + layout.labelHeight / 2
                        XCTAssertEqual(layout.dragSource(at: label, count: layout.capacity), slot)
                    }
                }
            }
        }
    }

    func testBlankSpaceBesideShortLabelAndTransparentIconCornersCanPage() {
        for preference in LauncherIconSize.allCases {
            let grid = GridGeometry.resolve(forPanel: CGSize(width: 1440, height: 775), iconSize: preference)
            let center = grid.iconCenter(0)
            let y = center.y + grid.iconSize / 2 + grid.labelSpacing + grid.labelHeight / 2
            XCTAssertEqual(grid.dragSource(at: CGPoint(x: center.x, y: y), count: 1, label: { _ in "X" }), 0)
            XCTAssertNil(grid.dragSource(at: CGPoint(x: center.x + 28, y: y), count: 1, label: { _ in "X" }))
            let corner = CGPoint(x: center.x - grid.iconSize * 0.47, y: center.y - grid.iconSize * 0.47)
            XCTAssertNil(grid.dragSource(at: corner, count: 1))
        }
    }

    func testPointerLocksToOriginalSlotAndIgnoresEmptyGutters() {
        for size in [CGSize(width: 1440, height: 775), CGSize(width: 580, height: 920)] {
            let grid = GridGeometry.resolve(forPanel: size)
            for index in 0..<grid.capacity {
                let p = grid.iconCenter(index)
                XCTAssertEqual(grid.dragSource(at: p, count: grid.capacity), index)
                XCTAssertNil(grid.dragSource(at: p, count: index))
                XCTAssertTrue(grid.mergeZone(at: index).contains(p))
            }
            let center = grid.iconCenter(0)
            let pitch = grid.cellWidth + grid.interitemSpacing
            let boundary = CGPoint(x: center.x + pitch * 0.52, y: center.y)
            XCTAssertNil(grid.dragSource(at: boundary, count: grid.capacity))
            XCTAssertEqual(grid.slot(at: boundary, keeping: 0), 0)
            XCTAssertEqual(grid.slot(at: boundary, keeping: 1), 1)
            XCTAssertEqual(grid.slot(at: CGPoint(x: center.x + pitch * 0.65, y: center.y), keeping: 0), 1)
            XCTAssertNil(grid.slot(at: CGPoint(x: -8, y: center.y)))
        }
    }

    func testThumbnailLayoutMatchesShellAndKeepsSmallFoldersCentered() {
        let source = CGRect(x: 300, y: 180, width: 116, height: 116)
        for count in 1...36 {
            let grid = FolderThumbnailLayout(bounds: source, count: count)
            let cells = (0..<min(9, count)).map { index in
                let point = grid.center(index)
                return CGRect(x: point.x - grid.edge / 2, y: point.y - grid.edge / 2,
                              width: grid.edge, height: grid.edge)
            }
            XCTAssertTrue(cells.allSatisfy { source.contains($0) })
            for (index, cell) in cells.enumerated() {
                XCTAssertFalse(cells.dropFirst(index + 1).contains { $0.intersects(cell) })
            }
            let bounds = cells.reduce(CGRect.null) { $0.union($1) }
            XCTAssertEqual(bounds.midX, source.midX, accuracy: 0.001)
            XCTAssertEqual(bounds.midY, source.midY, accuracy: 0.001)
        }
    }

    func testFolderHeaderReservesSpaceForCloseButtonAndCenteredName() {
        for size in [CGSize(width: 390, height: 720), CGSize(width: 720, height: 380),
                     CGSize(width: 1440, height: 775)] {
            for count in [2, 9, 36] {
                let metrics = FolderPanelMetrics(size: size, itemCount: count)
                let shell = metrics.shell(from: nil, progress: 1)
                XCTAssertEqual(metrics.titleCenter, shell.titleCenter)
                XCTAssertEqual(metrics.closeCenter.x - FolderPanelMetrics.closeSize / 2,
                               metrics.panelRect.minX, accuracy: 0.001)
                XCTAssertEqual(metrics.closeCenter.y, metrics.titleCenter.y)
                XCTAssertEqual(metrics.titleRect.midX, metrics.panelRect.midX, accuracy: 0.001)
                XCTAssertGreaterThanOrEqual(metrics.titleRect.minY, 0)
                XCTAssertLessThan(metrics.titleRect.maxY, metrics.panelRect.minY)
                XCTAssertGreaterThan(metrics.titleRect.minX - metrics.panelRect.minX, FolderPanelMetrics.closeSize)
                XCTAssertGreaterThan(metrics.panelRect.maxX - metrics.titleRect.maxX, FolderPanelMetrics.closeSize)
            }
        }
    }

    func testFolderNameProtectsOnlyRenderedTextFromBackgroundDismissal() {
        for size in [CGSize(width: 390, height: 720), CGSize(width: 1440, height: 775)] {
            let metrics = FolderPanelMetrics(size: size, itemCount: 31)
            let center = metrics.titleCenter
            let name = metrics.nameBounds(for: CGSize(width: 120, height: 36))
            XCTAssertTrue(name.contains(center))
            XCTAssertTrue(metrics.nameBounds(for: .zero).isEmpty)
            for direction: CGFloat in [-1, 1] {
                let blank = CGPoint(x: center.x + direction * 105, y: center.y)
                XCTAssertTrue(metrics.titleRect.contains(blank))
                XCTAssertFalse(name.contains(blank))
                XCTAssertTrue(name.contains(CGPoint(x: center.x + direction * 58, y: center.y)))
            }
        }
    }

    @MainActor
    func testThumbnailRowsSeparateWithoutDisplacingEitherEndpoint() {
        let source = CGRect(x: 100, y: 50, width: 76, height: 76)
        for count in 2...9 {
            let thumbnail = FolderThumbnailLayout(bounds: source, count: count)
            for index in 0..<count {
                let offset = thumbnail.center(index).y - source.midY
                var motion = FolderRowSeparation(progress: 0, rowOffset: offset)
                XCTAssertEqual(motion.displacement, 0)
                motion.animatableData = 0.25
                XCTAssertGreaterThanOrEqual(offset * motion.displacement, 0)
                XCTAssertLessThanOrEqual(abs(motion.displacement), abs(offset))
                motion.animatableData = 1
                XCTAssertEqual(motion.displacement, 0)
            }
        }
    }

    @MainActor
    func testFolderHandoffFollowsTheShellInBothDirections() {
        func opacity(_ layer: FolderFade.Layer, _ progress: CGFloat, reduced: Bool = false) -> Double {
            FolderFade(progress: progress, layer: layer, reduceMotion: reduced).opacity
        }
        XCTAssertEqual(opacity(.preview, 0), 1)
        XCTAssertEqual(opacity(.grid, 0), 0)
        XCTAssertEqual(opacity(.title, 0), 0)
        XCTAssertEqual(opacity(.close, 0), 0)
        XCTAssertEqual(opacity(.close, 1), 1)
        XCTAssertEqual(opacity(.grid, 1), 1)
        XCTAssertEqual(opacity(.title, 1), 1)
        XCTAssertEqual(opacity(.preview, 1), 0)
        for tick in 0...100 {
            let t = CGFloat(tick) / 100
            // A half-open shell already contains a coherent grid. A second
            // readable set of icons must never be visible behind it.
            XCTAssertLessThan(min(opacity(.preview, t), opacity(.grid, t)), 0.01)
            XCTAssertLessThanOrEqual(opacity(.title, t), opacity(.grid, t))
            XCTAssertLessThanOrEqual(opacity(.title, t), opacity(.titleBackdrop, t))
            XCTAssertLessThanOrEqual(opacity(.close, t), opacity(.title, t))
            XCTAssertEqual(opacity(.preview, t, reduced: true), 0)
            XCTAssertEqual(opacity(.grid, t, reduced: true), t)
            let next = min(1, t + 0.01)
            for layer in [FolderFade.Layer.grid, .title] {
                XCTAssertLessThanOrEqual(opacity(layer, t), opacity(layer, next))
            }
            XCTAssertGreaterThanOrEqual(opacity(.preview, t), opacity(.preview, next))
        }
        XCTAssertGreaterThan(opacity(.grid, 0.5), 0.35)
    }

    func testHomeFadeOutlastsInitialFolderExpansion() {
        let curve = FolderModeAnimation.homeCurve
        let duration = FolderModeAnimation.homeFadeOut
        func remaining(_ elapsed: TimeInterval) -> Double {
            1 - curve.value(at: min(1, elapsed / duration))
        }
        XCTAssertEqual(remaining(0), 1)
        XCTAssertGreaterThan(remaining(0.08), 0.65)
        XCTAssertGreaterThan(remaining(0.15), 0.20)
        XCTAssertLessThan(remaining(0.25), 0.10)
        XCTAssertEqual(remaining(0.40), 0, accuracy: 0.001)
        XCTAssertLessThanOrEqual(FolderModeAnimation.homeFadeIn, 0.34)
    }

    func testGlassNeverShowsHomeIconsThroughTheMovingFolder() {
        let bounds = CGRect(x: 0, y: 0, width: 1440, height: 775)
        let metrics = FolderPanelMetrics(size: bounds.size, itemCount: 31)
        let source = CGRect(x: 180, y: 520, width: 82, height: 82)
        XCTAssertTrue(FolderHomeMask(shell: nil).path(in: bounds).contains(CGPoint(x: 221, y: 561)))
        for start in [source, nil] {
            var mask = FolderHomeMask(shell: metrics.shell(from: start, progress: 0))
            for tick in 0...100 {
                mask.animatableData = CGFloat(tick) / 100
                let hole = metrics.shell(from: start, progress: mask.animatableData).path(in: bounds).boundingRect
                let path = mask.path(in: bounds)
                XCTAssertFalse(path.contains(CGPoint(x: hole.midX, y: hole.midY)))
                XCTAssertTrue(path.contains(CGPoint(x: hole.minX - 1, y: hole.midY)))
            }
        }
    }

    func testWholeFolderGridFitsMovingShellAtEveryScale() {
        for size in [CGSize(width: 1440, height: 775), CGSize(width: 550, height: 820),
                     CGSize(width: 730, height: 380)] {
            for count in [2, 4, 9, 10, 31, 74] {
                let metrics = FolderPanelMetrics(size: size, itemCount: count)
                let panel = metrics.panelRect
                let icon = CGRect(x: size.width - 110, y: 92, width: 72, height: 72)
                let initialScale = metrics.collapsedScale(from: icon)
                for tick in 0...100 {
                    let t = CGFloat(tick) / 100
                    let shell = FolderShell(source: icon, destination: panel, radius: 28, progress: t)
                        .path(in: .zero).boundingRect
                    let scale = initialScale + t * (1 - initialScale)
                    XCTAssertLessThanOrEqual(panel.width * scale, shell.width + 0.01)
                    XCTAssertLessThanOrEqual(panel.height * scale, shell.height + 0.01)
                }
            }
        }
    }

    @MainActor
    func testLeavingTargetCancelsPendingMergeAndForgetsArmedState() async throws {
        let session = GridDragSession()
        let a = item("A")
        let operation = GridDragOperation(item: a, pages: [Page(items: [a, item("B")])], page: 0)
        session.begin(operation, offset: .zero, homeOffset: 0, folderOffset: 0)
        var opened = false
        session.track(.hover("B", folder: true)) { if $0 == .open { opened = true } }
        try await Task.sleep(for: .milliseconds(210))
        XCTAssertTrue(session.appearance.armed)
        session.track(.origin) { _ in XCTFail("Unexpected effect") }
        try await Task.sleep(for: .milliseconds(450))
        XCTAssertFalse(opened)
        XCTAssertNil(session.appearance.candidateID)
        XCTAssertFalse(session.appearance.armed)
        session.finish()
        XCTAssertNil(session.item)
        XCTAssertFalse(session.isDragging)
    }
}
