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
        XCTAssertEqual(AppSettings.localizationFormatMismatches, [])
    }

    @MainActor
    func testLanguagePickerUsesDistinctNativeNames() {
        let titles = AppSettings.Language.allCases.map(\.title)
        XCTAssertEqual(Set(titles).count, titles.count)
        XCTAssertEqual(AppSettings.Language.allCases.count, 9)
        XCTAssertEqual(AppSettings.defaultLanguage, .system)
        XCTAssertFalse(AppSettings.defaultLaunchAtLogin)
        XCTAssertEqual(AppSettings.Language.persistedValue("system"), .system)
        XCTAssertEqual(AppSettings.Language.korean.localeIdentifier, "ko")
        XCTAssertEqual(AppSettings.Language.persistedValue("chinese"), .simplifiedChinese)
    }

    func testRecordedHotkeyDisplayAndConflictDetection() {
        XCTAssertEqual(Hotkey.defaultF4.displayName, "F4")
        XCTAssertFalse(Hotkey.defaultF4.isLikelySystemShortcut)
        XCTAssertEqual(Hotkey.commandF4.displayName, "⌘F4")
        XCTAssertEqual(
            AppSettings.HotkeyPreset.persistedValue("f4"),
            .commandF4
        )

        let commandSpace = Hotkey(keyCode: 0x31, modifiers: 0x0100)
        XCTAssertEqual(commandSpace.displayName, "⌘Space")
        XCTAssertTrue(commandSpace.isLikelySystemShortcut)

        let optionA = Hotkey(keyCode: 0x00, modifiers: 0x0800)
        XCTAssertEqual(optionA.displayName, "⌥A")
        XCTAssertFalse(optionA.isLikelySystemShortcut)

        let commandBacktick = Hotkey(keyCode: 0x32, modifiers: 0x0100)
        XCTAssertEqual(commandBacktick.displayName, "⌘`")
        XCTAssertTrue(commandBacktick.isLikelySystemShortcut)
        XCTAssertEqual(
            AppSettings.HotkeyPreset.commandBacktick.hotkey(customHotkey: nil),
            commandBacktick
        )
        XCTAssertFalse(AppSettings.HotkeyPreset.allCases.map(\.rawValue).contains("f5"))
        XCTAssertFalse(AppSettings.HotkeyPreset.allCases.map(\.rawValue).contains("f6"))
    }

    @MainActor
    func testLaunchAtLoginDefaultPreservesStoredPreference() {
        XCTAssertTrue(
            AppSettings.resolvedLaunchAtLoginPreference(
                storedValue: true
            )
        )
        XCTAssertFalse(
            AppSettings.resolvedLaunchAtLoginPreference(
                storedValue: nil
            )
        )
        XCTAssertFalse(
            AppSettings.resolvedLaunchAtLoginPreference(
                storedValue: false
            )
        )
    }

    func testCommandSpacePassesThroughUnlessExplicitlyConfigured() {
        XCTAssertTrue(
            HotkeyService.shouldPassThroughCommandSpace(
                current: .commandF4,
                keyCode: Hotkey.commandSpace.keyCode,
                modifiers: Hotkey.commandSpace.modifiers
            )
        )
        XCTAssertTrue(
            HotkeyService.shouldPassThroughCommandSpace(
                current: nil,
                keyCode: Hotkey.commandSpace.keyCode,
                modifiers: Hotkey.commandSpace.modifiers
            )
        )
        XCTAssertFalse(
            HotkeyService.shouldPassThroughCommandSpace(
                current: .commandSpace,
                keyCode: Hotkey.commandSpace.keyCode,
                modifiers: Hotkey.commandSpace.modifiers
            )
        )
    }

    func testCatalogDiscoversSystemAliasesAndCoreServicesApplications() async throws {
        let safariURL = URL(fileURLWithPath: "/Applications/Safari.app")
        guard FileManager.default.fileExists(atPath: safariURL.path) else {
            throw XCTSkip("Safari is not installed at /Applications/Safari.app")
        }

        let snapshot = await AppCatalogService().scan()
        let safari = try XCTUnwrap(snapshot.apps["com.apple.Safari"])
        XCTAssertEqual(safari.bundleURL.standardizedFileURL.path, safariURL.standardizedFileURL.path)
        XCTAssertTrue(safari.isSystemApp)

        let keychainURL = URL(
            fileURLWithPath: "/System/Library/CoreServices/Applications/Keychain Access.app"
        )
        if FileManager.default.fileExists(atPath: keychainURL.path) {
            let keychain = try XCTUnwrap(snapshot.apps["com.apple.keychainaccess"])
            XCTAssertEqual(
                keychain.bundleURL.standardizedFileURL.path,
                keychainURL.standardizedFileURL.path
            )
            XCTAssertTrue(keychain.isSystemApp)
        }
    }

    func testCatalogRecursivelyFindsProductsAndFiltersDeepAgents() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: root) }

        let directAgent = root.appendingPathComponent("Menu Utility.app", isDirectory: true)
        let nestedProduct = root
            .appendingPathComponent("Creative Suite", isDirectory: true)
            .appendingPathComponent("Product", isDirectory: true)
            .appendingPathComponent("Editor.app", isDirectory: true)
        let deepHelper = root
            .appendingPathComponent("Creative Suite", isDirectory: true)
            .appendingPathComponent("Support", isDirectory: true)
            .appendingPathComponent("Helpers", isDirectory: true)
            .appendingPathComponent("Sync Agent.app", isDirectory: true)

        try makeTestApplication(
            at: directAgent,
            bundleIdentifier: "com.launchspace.tests.menu-utility",
            isAgent: true
        )
        try makeTestApplication(
            at: nestedProduct,
            bundleIdentifier: "com.launchspace.tests.editor"
        )
        try makeTestApplication(
            at: deepHelper,
            bundleIdentifier: "com.launchspace.tests.sync-agent",
            isAgent: true
        )

        let snapshot = await AppCatalogService(searchRoots: [root]).scan()
        XCTAssertNotNil(snapshot.apps["com.launchspace.tests.menu-utility"])
        XCTAssertNotNil(snapshot.apps["com.launchspace.tests.editor"])
        XCTAssertNil(snapshot.apps["com.launchspace.tests.sync-agent"])
        XCTAssertEqual(snapshot.ordered.count, 2)
    }

    func testLaunchPanelMediaKeyMatching() {
        let legacyLaunchpadKeyDown = (13 << 16) | (0x0A << 8)
        XCTAssertTrue(
            HotkeyService.matchesLaunchPanelKey(
                current: .defaultF4,
                subtype: 8,
                data: legacyLaunchpadKeyDown
            )
        )

        let capsLockKeyDown = (4 << 16) | (0x0A << 8)
        XCTAssertFalse(
            HotkeyService.matchesLaunchPanelKey(
                current: .defaultF4,
                subtype: 8,
                data: capsLockKeyDown
            )
        )
        XCTAssertFalse(
            HotkeyService.matchesLaunchPanelKey(
                current: .defaultF4,
                subtype: 8,
                data: legacyLaunchpadKeyDown | 1
            )
        )
        XCTAssertFalse(
            HotkeyService.matchesLaunchPanelKey(
                current: .defaultF4,
                subtype: 8,
                data: (13 << 16) | (0x0B << 8)
            )
        )
        XCTAssertTrue(
            HotkeyService.matchesLaunchPanelKey(
                current: .commandF4,
                subtype: 8,
                data: legacyLaunchpadKeyDown,
                modifiers: 0x0100
            )
        )
        XCTAssertFalse(
            HotkeyService.matchesLaunchPanelKey(
                current: .commandF4,
                subtype: 8,
                data: legacyLaunchpadKeyDown,
                modifiers: 0
            )
        )
    }

    func testSearchTabSelectionStartsAtFirstResultAndWraps() {
        let first = OrbitPadViewModel.nextSearchSelection(
            current: nil,
            count: 3,
            reverse: false
        )
        XCTAssertEqual(first, IndexPath(item: 0, section: 0))

        let second = OrbitPadViewModel.nextSearchSelection(
            current: first,
            count: 3,
            reverse: false
        )
        XCTAssertEqual(second, IndexPath(item: 1, section: 0))

        let wrapped = OrbitPadViewModel.nextSearchSelection(
            current: IndexPath(item: 2, section: 0),
            count: 3,
            reverse: false
        )
        XCTAssertEqual(wrapped, IndexPath(item: 0, section: 0))
    }

    func testSearchShiftTabStartsAtLastResult() {
        XCTAssertEqual(
            OrbitPadViewModel.nextSearchSelection(
                current: nil,
                count: 3,
                reverse: true
            ),
            IndexPath(item: 2, section: 0)
        )
        XCTAssertNil(
            OrbitPadViewModel.nextSearchSelection(
                current: nil,
                count: 0,
                reverse: false
            )
        )
    }

    func testGridArrowSelectionStartsAtFirstItem() {
        for direction in [
            OrbitPadViewModel.MoveDirection.left,
            .right,
            .up,
            .down
        ] {
            XCTAssertEqual(
                OrbitPadViewModel.nextGridItemIndex(
                    current: nil,
                    count: 12,
                    columns: 7,
                    direction: direction
                ),
                0
            )
        }
    }

    func testGridArrowSelectionMovesByItemAndRow() {
        XCTAssertEqual(
            OrbitPadViewModel.nextGridItemIndex(
                current: 8,
                count: 20,
                columns: 7,
                direction: .left
            ),
            7
        )
        XCTAssertEqual(
            OrbitPadViewModel.nextGridItemIndex(
                current: 8,
                count: 20,
                columns: 7,
                direction: .right
            ),
            9
        )
        XCTAssertEqual(
            OrbitPadViewModel.nextGridItemIndex(
                current: 8,
                count: 20,
                columns: 7,
                direction: .up
            ),
            1
        )
        XCTAssertEqual(
            OrbitPadViewModel.nextGridItemIndex(
                current: 8,
                count: 20,
                columns: 7,
                direction: .down
            ),
            15
        )
    }

    func testRapidKeyboardPagingAccumulatesPendingDestination() {
        let first = OrbitPadViewModel.keyboardPageTarget(
            currentPage: 0,
            pendingTarget: nil,
            pageCount: 6,
            step: 1
        )
        let second = OrbitPadViewModel.keyboardPageTarget(
            currentPage: 0,
            pendingTarget: first,
            pageCount: 6,
            step: 1
        )
        let third = OrbitPadViewModel.keyboardPageTarget(
            currentPage: 0,
            pendingTarget: second,
            pageCount: 6,
            step: 1
        )

        XCTAssertEqual([first, second, third], [1, 2, 3])
        XCTAssertEqual(
            OrbitPadViewModel.keyboardPageTarget(
                currentPage: 0,
                pendingTarget: third,
                pageCount: 6,
                step: -1
            ),
            2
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

    func testPinchTriggersOnlyOnceUntilEveryFingerLifts() {
        var recognizer = TrackpadGestureRecognizer()

        XCTAssertNil(
            recognizer.consume(
                samples: makeTouches(count: 4, scale: 1),
                timestamp: 4,
                preset: .fourFingerPinch
            )
        )
        XCTAssertEqual(
            recognizer.consume(
                samples: makeTouches(count: 4, scale: 0.70),
                timestamp: 4.14,
                preset: .fourFingerPinch
            ),
            .show
        )
        XCTAssertNil(
            recognizer.consume(
                samples: makeTouches(count: 4, scale: 1.35),
                timestamp: 4.30,
                preset: .fourFingerPinch
            )
        )

        XCTAssertNil(
            recognizer.consume(
                samples: [],
                timestamp: 4.36,
                preset: .fourFingerPinch
            )
        )
        XCTAssertNil(
            recognizer.consume(
                samples: makeTouches(count: 4, scale: 1),
                timestamp: 4.70,
                preset: .fourFingerPinch
            )
        )
        XCTAssertEqual(
            recognizer.consume(
                samples: makeTouches(count: 4, scale: 1.30),
                timestamp: 4.82,
                preset: .fourFingerPinch
            ),
            .hide
        )
    }

    func testPinchRequiresFourConcurrentTouches() {
        var recognizer = TrackpadGestureRecognizer()
        XCTAssertNil(
            recognizer.consume(
                samples: makeTouches(count: 3, scale: 1),
                timestamp: 12,
                preset: .fourFingerPinch
            )
        )
        XCTAssertNil(
            recognizer.consume(
                samples: makeTouches(count: 3, scale: 0.6),
                timestamp: 12.14,
                preset: .fourFingerPinch
            )
        )
    }

    func testThumbAndFourFingersRequiresFiveTouches() {
        var recognizer = TrackpadGestureRecognizer()
        XCTAssertNil(
            recognizer.consume(
                samples: makeTouches(count: 5, scale: 1),
                timestamp: 13,
                preset: .fiveFingerPinch
            )
        )
        XCTAssertEqual(
            recognizer.consume(
                samples: makeTouches(count: 5, scale: 0.70),
                timestamp: 13.14,
                preset: .fiveFingerPinch
            ),
            .show
        )

        var wrongCount = TrackpadGestureRecognizer()
        XCTAssertNil(
            wrongCount.consume(
                samples: makeTouches(count: 4, scale: 1),
                timestamp: 14,
                preset: .fiveFingerPinch
            )
        )
        XCTAssertNil(
            wrongCount.consume(
                samples: makeTouches(count: 4, scale: 0.60),
                timestamp: 14.14,
                preset: .fiveFingerPinch
            )
        )
    }

    @MainActor
    func testShortcutAndTrackpadDefaults() {
        XCTAssertEqual(AppSettings.defaultHotkeyPreset, .commandF4)
        XCTAssertEqual(AppSettings.defaultTrackpadGesture, .fourFingerPinch)
        XCTAssertTrue(AppSettings.defaultShowMenuBarIcon)
        XCTAssertEqual(
            AppSettings.resolvedTrackpadGesturePreference(
                storedValue: .disabled,
                migrationApplied: false
            ),
            .fourFingerPinch
        )
        XCTAssertEqual(
            AppSettings.resolvedTrackpadGesturePreference(
                storedValue: .disabled,
                migrationApplied: true
            ),
            .disabled
        )
    }

    func testSystemAppsGestureConflictDetection() {
        XCTAssertFalse(SystemTrackpadGesturePreferences.isAppsPinchGestureEnabled(values: []))
        XCTAssertFalse(SystemTrackpadGesturePreferences.isAppsPinchGestureEnabled(values: [0, 0]))
        XCTAssertTrue(SystemTrackpadGesturePreferences.isAppsPinchGestureEnabled(values: [2]))
        XCTAssertTrue(SystemTrackpadGesturePreferences.isAppsPinchGestureEnabled(values: [0, 2]))
    }

    private func makeApp(id: String) -> AppItem {
        AppItem(
            bundleIdentifier: "com.orbitpad.tests.\(id)",
            displayName: id,
            bundleURL: URL(fileURLWithPath: "/Applications/\(id).app"),
            isSystemApp: false
        )
    }

    private func makeTestApplication(
        at url: URL,
        bundleIdentifier: String,
        isAgent: Bool = false
    ) throws {
        let fm = FileManager.default
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        let executableDirectory = contents.appendingPathComponent("MacOS", isDirectory: true)
        try fm.createDirectory(at: executableDirectory, withIntermediateDirectories: true)

        var info: [String: Any] = [
            "CFBundleIdentifier": bundleIdentifier,
            "CFBundleDisplayName": url.deletingPathExtension().lastPathComponent,
            "CFBundlePackageType": "APPL",
            "CFBundleExecutable": "TestBinary",
        ]
        if isAgent { info["LSUIElement"] = true }
        let plist = try PropertyListSerialization.data(
            fromPropertyList: info,
            format: .xml,
            options: 0
        )
        try plist.write(to: contents.appendingPathComponent("Info.plist"))

        let executable = executableDirectory.appendingPathComponent("TestBinary")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: executable)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
    }

    private func makeTouches(count: Int, scale: Float) -> [TrackpadTouchSample] {
        let points: [(Float, Float)] = [
            (-0.12, -0.08), (0.12, -0.08), (-0.12, 0.08), (0.12, 0.08),
            (0, -0.16)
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
