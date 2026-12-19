import XCTest
@testable import OrbitPad

final class ContinuousGridTests: XCTestCase {
    private func page(_ range: Range<Int>) -> Page {
        Page(items: range.map { index in
            let name = "Test\(index)"
            return .app(AppItem(bundleIdentifier: name, displayName: name,
                                bundleURL: URL(filePath: "/Apps/\(name).app"), isSystemApp: false))
        })
    }

    func testPreferenceDefaultsToHorizontal() {
        XCTAssertEqual(LauncherScrollDirection.preference(nil), .horizontal)
        XCTAssertEqual(LauncherScrollDirection.preference("unknown"), .horizontal)
        XCTAssertEqual(LauncherScrollDirection.preference("vertical"), .vertical)
    }

    func testPartialPagesAreContiguousWithoutChangingSavedLocations() throws {
        let pages = [page(0..<22), Page(), page(22..<57), page(57..<61)]
        let layout = ContinuousGrid(pages: pages)
        XCTAssertNil(layout.location(of: -1))
        XCTAssertNil(layout.location(of: 61))
        XCTAssertNil(layout.index(of: IndexPath(item: 22, section: 0)))
        XCTAssertEqual(layout.location(of: 22), IndexPath(item: 0, section: 2))
        for index in 0..<61 {
            let path = try XCTUnwrap(layout.location(of: index))
            XCTAssertEqual(layout.index(of: path), index)
            XCTAssertEqual(layout.index(ofID: pages[path.section].items[path.item].id), index)
        }
    }

    func testVerticalReorderAcrossFullAndPartialPagesKeepsOtherAppsInOrder() throws {
        let pages = [page(0..<21), page(21..<56), page(56..<61)]
        for (source, target) in [(3, 39), (60, 0), (0, 60), (34, 35)] {
            var flat = pages.flatMap(\.items)
            let result = try XCTUnwrap(ContinuousGrid.reordered(pages: pages, source: flat[source].id,
                                                                target: flat[target].id))
            let moving = flat.remove(at: source)
            flat.insert(moving, at: target)
            XCTAssertEqual(result.flatMap(\.items), flat)
            XCTAssertEqual(result.map(\.count), pages.map(\.count))
            XCTAssertEqual(result.map(\.id), pages.map(\.id))
        }
    }

    func testDragHitsAfterScrollingAtEveryScale() {
        for size in [CGSize(width: 1440, height: 775), CGSize(width: 580, height: 960)] {
            for preference in LauncherIconSize.allCases {
                let geometry = GridGeometry.resolve(forPanel: size, iconSize: preference).continuous(itemCount: 148)
                for index in [0, 34, 35, 70, 147] {
                    let center = geometry.iconCenter(index)
                    let offset = CGFloat(index / geometry.columns) * (geometry.itemHeight + geometry.lineSpacing)
                    XCTAssertEqual(geometry.firstVisibleItem(offset: offset), index / geometry.columns * geometry.columns)
                    XCTAssertEqual(geometry.dragSource(at: center, count: 148), index)
                    XCTAssertTrue(geometry.mergeZone(at: index).contains(center))
                }
            }
        }
    }

    func testOverflowFolderPagesCoverEachAppExactlyOnce() {
        for size in [CGSize(width: 840, height: 550), CGSize(width: 570, height: 850)] {
            for preference in LauncherIconSize.allCases {
                let metrics = FolderPanelMetrics(size: size, itemCount: 36, iconPreference: preference)
                XCTAssertTrue(metrics.requiresScrolling)
                XCTAssertGreaterThan(metrics.pageCount, 1)
                XCTAssertEqual((0..<metrics.pageCount).flatMap(metrics.pageRange), Array(0..<36))
                let rows = metrics.pageCapacity / metrics.columnCount
                XCTAssertLessThanOrEqual(CGFloat(rows) * metrics.itemHeight + CGFloat(rows - 1) * metrics.rowSpacing,
                                         metrics.pageGridHeight + 0.01)
            }
        }
    }
}
