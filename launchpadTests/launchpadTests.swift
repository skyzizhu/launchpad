//
//  launchpadTests.swift
//  launchpadTests
//
//  Created by Skyzizhu on 2026/7/4.
//

import XCTest
@testable import OrbitPad

final class launchpadTests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testExample() throws {
        // This is an example of a functional test case.
        // Use XCTAssert and related functions to verify your tests produce the correct results.
        // Any test you write for XCTest can be annotated as throws and async.
        // Mark your test throws to produce an unexpected failure when your test encounters an uncaught error.
        // Mark your test async to allow awaiting for asynchronous code to complete. Check the results with assertions afterwards.
    }

    func testPerformanceExample() throws {
        // This is an example of a performance test case.
        self.measure {
            // Put the code you want to measure the time of here.
        }
    }

    func testAppDropOnIconCenterBeforeActivationReorders() {
        let target = GridItem.app(makeApp(id: "target"))
        let zone = CGRect(x: 20, y: 10, width: 80, height: 80)

        let action = GridDropPolicy.action(
            draggedItemIsApp: true,
            target: target,
            location: CGPoint(x: 60, y: 50),
            mergeZone: zone,
            mergePreviewActive: false
        )

        XCTAssertEqual(action, .reorder)
    }

    func testAppDropOnActivatedIconCenterCreatesFolder() {
        let target = GridItem.app(makeApp(id: "target"))
        let zone = CGRect(x: 20, y: 10, width: 80, height: 80)

        let action = GridDropPolicy.action(
            draggedItemIsApp: true,
            target: target,
            location: CGPoint(x: 60, y: 50),
            mergeZone: zone,
            mergePreviewActive: true
        )

        XCTAssertEqual(action, .mergeIntoFolder)
    }

    func testAppDropOutsideIconCenterReorders() {
        let target = GridItem.app(makeApp(id: "target"))
        let zone = CGRect(x: 20, y: 10, width: 80, height: 80)

        let action = GridDropPolicy.action(
            draggedItemIsApp: true,
            target: target,
            location: CGPoint(x: 60, y: 105),
            mergeZone: zone,
            mergePreviewActive: false
        )

        XCTAssertEqual(action, .reorder)
    }

    func testFolderDropNeverCreatesNestedFolder() {
        let target = GridItem.app(makeApp(id: "target"))
        let zone = CGRect(x: 20, y: 10, width: 80, height: 80)

        let action = GridDropPolicy.action(
            draggedItemIsApp: false,
            target: target,
            location: CGPoint(x: 60, y: 50),
            mergeZone: zone,
            mergePreviewActive: true
        )

        XCTAssertEqual(action, .reorder)
    }

    func testReorderIsDeterministicFromOriginalLayout() throws {
        let first = GridItem.app(makeApp(id: "first"))
        let second = GridItem.app(makeApp(id: "second"))
        let third = GridItem.app(makeApp(id: "third"))
        let baseline = [Page(items: [first, second, third])]

        let firstPreview = try XCTUnwrap(
            GridLayoutEditor.reordered(
                pages: baseline,
                droppedId: first.id,
                targetId: second.id
            )
        )
        let finalPreview = try XCTUnwrap(
            GridLayoutEditor.reordered(
                pages: baseline,
                droppedId: first.id,
                targetId: third.id
            )
        )

        XCTAssertEqual(firstPreview[0].items.map(\.id), [second.id, first.id, third.id])
        XCTAssertEqual(finalPreview[0].items.map(\.id), [second.id, third.id, first.id])
    }

    func testDroppingOneAppOnAnotherCreatesFolderAtomically() throws {
        let moved = GridItem.app(makeApp(id: "moved"))
        let host = GridItem.app(makeApp(id: "host"))
        let neighbor = GridItem.app(makeApp(id: "neighbor"))
        let pages = [Page(items: [moved, host, neighbor])]

        let result = try XCTUnwrap(
            GridLayoutEditor.mergedApp(
                pages: pages,
                droppedId: moved.id,
                targetId: host.id,
                folderName: "Folder"
            )
        )

        XCTAssertEqual(result.pages[0].items.count, 2)
        guard case .folder(let folder) = result.pages[0].items[0] else {
            return XCTFail("The target slot should become a folder")
        }
        XCTAssertEqual(folder.children.map(\.displayName), ["host", "moved"])
        XCTAssertEqual(result.pages[0].items[1].id, neighbor.id)
    }

    func testDroppingAppIntoExistingFolderPreservesChildOrder() throws {
        let firstChild = makeApp(id: "first-child")
        let secondChild = makeApp(id: "second-child")
        let moved = GridItem.app(makeApp(id: "moved"))
        let folder = FolderItem(name: "Tools", children: [firstChild, secondChild])
        let folderItem = GridItem.folder(folder)

        let result = try XCTUnwrap(
            GridLayoutEditor.mergedApp(
                pages: [Page(items: [moved, folderItem])],
                droppedId: moved.id,
                targetId: folderItem.id,
                folderName: "Unused"
            )
        )

        guard case .folder(let updatedFolder) = result.pages[0].items[0] else {
            return XCTFail("The existing folder should remain in place")
        }
        XCTAssertEqual(
            updatedFolder.children.map(\.displayName),
            ["first-child", "second-child", "moved"]
        )
        XCTAssertEqual(updatedFolder.id, folder.id)
    }

    func testFullFolderRejectsDropWithoutChangingLayout() {
        let moved = GridItem.app(makeApp(id: "moved"))
        let children = (0..<FolderItem.maxChildren).map { makeApp(id: "child-\($0)") }
        let folder = GridItem.folder(FolderItem(name: "Full", children: children))
        let pages = [Page(items: [moved, folder])]

        let result = GridLayoutEditor.mergedApp(
            pages: pages,
            droppedId: moved.id,
            targetId: folder.id,
            folderName: "Unused"
        )

        XCTAssertNil(result)
        XCTAssertEqual(pages[0].items, [moved, folder])
    }

    func testEjectingFolderChildAddsItToHomeAndUpdatesFolder() throws {
        let first = makeApp(id: "first")
        let second = makeApp(id: "second")
        let ejected = makeApp(id: "ejected")
        let folder = FolderItem(name: "Tools", children: [first, second, ejected])
        let folderItem = GridItem.folder(folder)

        let result = try XCTUnwrap(
            GridLayoutEditor.ejectedApp(
                pages: [Page(items: [folderItem])],
                folderId: folder.id,
                childId: ejected.id,
                destinationPage: 0,
                capacity: 35
            )
        )

        guard case .folder(let updatedFolder) = result.pages[0].items[0] else {
            return XCTFail("A folder with two children should remain a folder")
        }
        XCTAssertEqual(updatedFolder.children.map(\.id), [first.id, second.id])
        XCTAssertEqual(result.pages[0].items[1], .app(ejected))
    }

    func testEjectingFromTwoItemFolderDissolvesFolder() throws {
        let remaining = makeApp(id: "remaining")
        let ejected = makeApp(id: "ejected")
        let folder = FolderItem(name: "Tools", children: [remaining, ejected])

        let result = try XCTUnwrap(
            GridLayoutEditor.ejectedApp(
                pages: [Page(items: [.folder(folder)])],
                folderId: folder.id,
                childId: ejected.id,
                destinationPage: 0,
                capacity: 35
            )
        )

        XCTAssertEqual(result.pages[0].items, [.app(remaining), .app(ejected)])
    }

    func testMoveToFullPageIsRejectedWithoutMutation() {
        let moved = GridItem.app(makeApp(id: "moved"))
        let destination = GridItem.app(makeApp(id: "destination"))
        let pages = [Page(items: [moved]), Page(items: [destination])]

        let result = GridLayoutEditor.movedToPage(
            pages: pages,
            droppedId: moved.id,
            destinationPage: 1,
            capacity: 1
        )

        XCTAssertNil(result)
        XCTAssertEqual(pages[0].items, [moved])
        XCTAssertEqual(pages[1].items, [destination])
    }

    @MainActor
    func testEverySupportedLanguageHasEveryTranslation() {
        XCTAssertEqual(AppSettings.missingLocalizationEntries, [])
    }

    func testLanguagePickerUsesDistinctNativeNames() {
        let titles = AppSettings.Language.allCases.map(\.title)
        XCTAssertEqual(Set(titles).count, titles.count)
        XCTAssertEqual(AppSettings.Language.allCases.count, 9)
        XCTAssertEqual(AppSettings.defaultLanguage, .system)
        XCTAssertEqual(AppSettings.Language.persistedValue("system"), .system)
        XCTAssertEqual(AppSettings.Language.korean.localeIdentifier, "ko")
        XCTAssertEqual(AppSettings.Language.persistedValue("chinese"), .simplifiedChinese)
    }

    func testThreeFingerTapTogglesOnceWhenTouchesEnd() {
        var recognizer = TrackpadGestureRecognizer()
        let touches = makeTouches(count: 3, scale: 1)

        XCTAssertNil(
            recognizer.consume(
                samples: touches,
                timestamp: 1,
                preset: .threeFingerTap
            )
        )
        XCTAssertEqual(
            recognizer.consume(
                samples: [],
                timestamp: 1.12,
                preset: .threeFingerTap
            ),
            .toggle
        )
    }

    func testShortFourFingerPinchShowsOrbitPad() {
        var recognizer = TrackpadGestureRecognizer()

        XCTAssertNil(
            recognizer.consume(
                samples: makeTouches(count: 4, scale: 1),
                timestamp: 2,
                preset: .fourFingerPinch
            )
        )
        XCTAssertEqual(
            recognizer.consume(
                samples: makeTouches(count: 4, scale: 0.70),
                timestamp: 2.14,
                preset: .fourFingerPinch
            ),
            .show
        )
    }

    func testFourFingerSpreadHidesOrbitPad() {
        var recognizer = TrackpadGestureRecognizer()

        XCTAssertNil(
            recognizer.consume(
                samples: makeTouches(count: 4, scale: 1),
                timestamp: 3,
                preset: .fourFingerPinch
            )
        )
        XCTAssertEqual(
            recognizer.consume(
                samples: makeTouches(count: 4, scale: 1.30),
                timestamp: 3.14,
                preset: .fourFingerPinch
            ),
            .hide
        )
    }

    private func makeApp(id: String) -> AppItem {
        AppItem(
            bundleIdentifier: "com.orbitpad.tests.\(id)",
            displayName: id,
            bundleURL: URL(fileURLWithPath: "/Applications/\(id).app"),
            isSystemApp: false
        )
    }

    private func makeTouches(count: Int, scale: Float) -> [TrackpadTouchSample] {
        let points: [(Float, Float)] = [
            (-0.12, -0.08), (0.12, -0.08), (-0.12, 0.08), (0.12, 0.08)
        ]
        return points.prefix(count).enumerated().map { index, point in
            TrackpadTouchSample(
                id: Int32(index),
                x: 0.5 + point.0 * scale,
                y: 0.5 + point.1 * scale
            )
        }
    }

}
