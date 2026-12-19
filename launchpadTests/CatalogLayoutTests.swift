import XCTest
@testable import OrbitPad

final class CatalogLayoutTests: XCTestCase {
    private func app(_ id: String, system: Bool = false, installed: TimeInterval = 0) -> AppItem {
        var app = AppItem(bundleIdentifier: id, displayName: id, bundleURL: URL(filePath: "/Apps/\(id).app"),
                          isSystemApp: system)
        app.installedAt = Date(timeIntervalSince1970: installed)
        return app
    }

    func testInitialLayoutKeepsSystemGroupsAndStartsUserAppsOnANewPage() {
        let a = app("A", system: true), b = app("B", system: true)
        let tools = CatalogFolder(id: UUID(), name: "Tools", sourceURL: CatalogFolder.utilitiesURL, children: [a, b])
        let system = app("Calendar", system: true)
        let old = app("Z", installed: 1), new = app("D", installed: 2)
        let snapshot = AppCatalogSnapshot(apps: [:], ordered: [new, a, system, b, old], orderedFolders: [tools])
        let pages = CatalogLayout.initialPages(from: snapshot, hidden: [], capacity: 35)
        XCTAssertEqual(pages.map { $0.items.map(\.displayName) }, [["Calendar", "Tools"], ["Z", "D"]])
        XCTAssertEqual(pages.first?.items.last?.folder?.children, [a, b])

        let filtered = CatalogLayout.initialPages(from: snapshot, hidden: [a.id, new.id], capacity: 35)
        XCTAssertEqual(filtered.map { $0.items.map(\.displayName) }, [["B", "Calendar"], ["Z"]])
    }

    func testOverflowKeepsExistingIDsAndAppendsInOriginalOrder() {
        let items = ["A", "B", "C", "D", "E", "F"].map { GridItem.app(app($0)) }
        var pages = [Page(items: Array(items.prefix(3))), Page(items: Array(items.suffix(3)))]
        let ids = pages.map(\.id)
        CatalogLayout.repairOverflow(in: &pages, capacity: 2)
        XCTAssertEqual(pages.prefix(2).map(\.id), ids)
        XCTAssertEqual(pages.map(\.items), [[items[0], items[1]], [items[3], items[4]], [items[2], items[5]]])
        let repaired = pages
        CatalogLayout.repairOverflow(in: &pages, capacity: 2)
        XCTAssertEqual(pages, repaired)
    }

    func testInvalidSlotRemovalCannotChangeAnotherApp() {
        let item = GridItem.app(app("A"))
        var page = Page(items: [item])
        page[-1] = nil
        page[1] = nil
        XCTAssertEqual(page.items, [item])
        page[0] = nil
        XCTAssertTrue(page.items.isEmpty)
        page[0] = nil
        XCTAssertTrue(page.items.isEmpty)
    }
}
