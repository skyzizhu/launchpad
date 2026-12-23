//
//  launchpadTests.swift
//  launchpadTests
//
//  Created by Skyzizhu on 2026/7/4.
//

import AppKit
import XCTest
@testable import OrbitPad

final class launchpadTests: XCTestCase {
    // Fixture bundles are renamed or deleted as soon as a scan finishes.
    // Keep speculative rendering out of Launch Services and the shared cache.
    @MainActor private lazy var fixtureIcons = IconCache { _, _ in nil }

    func testLandscapeAndPortraitMarginsAreProportional() {
        let wide = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let tall = CGRect(x: -1080, y: 200, width: 1080, height: 1920)
        XCTAssertEqual(LauncherLayout.frame(screen: wide, visible: wide),
                       CGRect(x: 240, y: 108, width: 1440, height: 864))
        XCTAssertEqual(LauncherLayout.frame(screen: tall, visible: tall),
                       CGRect(x: -972, y: 440, width: 864, height: 1440))
        let square = CGRect(x: 400, y: -800, width: 800, height: 800)
        XCTAssertEqual(LauncherLayout.frame(screen: square, visible: square),
                       square.insetBy(dx: 90, dy: 90))
    }

    func testPanelCentersInActualVisibleFrameForEachDockPosition() {
        let screen = CGRect(x: -1920, y: -260, width: 1920, height: 1080)
        for dock in [0, 1, 48, 96, 154] {
            for edge in [CGRectEdge.minXEdge, .maxXEdge, .minYEdge] {
                let withoutMenu = screen.divided(atDistance: 36, from: .maxYEdge).remainder
                let visible = withoutMenu.divided(atDistance: CGFloat(dock), from: edge).remainder
                let frame = LauncherLayout.frame(screen: screen, visible: visible)
                XCTAssertTrue(visible.contains(frame))
                XCTAssertEqual(frame.midX, visible.midX, accuracy: 0.5)
                XCTAssertEqual(frame.midY, visible.midY, accuracy: 0.5)
                XCTAssertEqual(frame.minX - visible.minX, visible.width / 8, accuracy: 1)
                XCTAssertEqual(frame.minY - visible.minY, visible.height / 10, accuracy: 1)
            }
        }
    }

    func testGridAndFoldersFitWithoutRepaginatingOnRotation() {
        for size in [CGSize(width: 1024, height: 600), CGSize(width: 1280, height: 720),
                     CGSize(width: 1512, height: 982), CGSize(width: 3440, height: 1440),
                     CGSize(width: 3840, height: 2160)] {
            for portrait in [false, true] {
                let screen = CGRect(origin: .zero, size: portrait ? CGSize(width: size.height, height: size.width) : size)
                let visible = screen.divided(atDistance: 32, from: .maxYEdge).remainder
                    .divided(atDistance: 98, from: .minYEdge).remainder
                let panel = LauncherLayout.frame(screen: screen, visible: visible).size
                let grid = GridGeometry.resolve(forPanel: panel)
                XCTAssertEqual(grid.capacity, 35)
                XCTAssertEqual(grid.columns, portrait ? 5 : 7)
                XCTAssertGreaterThan(grid.iconSize, 0)
                XCTAssertLessThanOrEqual(grid.iconSize, grid.cellWidth)
                let rowWidth = 2 * grid.horizontalInset + CGFloat(grid.columns) * grid.cellWidth
                    + CGFloat(grid.columns - 1) * grid.interitemSpacing
                XCTAssertEqual(rowWidth, panel.width, accuracy: 0.01)
                XCTAssertEqual(grid.fullPageGridHeight, LauncherLayout.gridSize(in: panel).height, accuracy: 0.01)
                for count in [1, 9, FolderItem.maxChildren] {
                    let folder = FolderPanelMetrics(size: panel, itemCount: count)
                    XCTAssertTrue(CGRect(origin: .zero, size: panel).contains(folder.panelRect))
                    XCTAssertGreaterThan(folder.panelRect.minY, folder.titleArea)
                    let width = 2 * folder.horizontalPadding + CGFloat(folder.columnCount) * folder.itemWidth
                        + CGFloat(folder.columnCount - 1) * folder.columnSpacing
                    XCTAssertLessThanOrEqual(width, folder.panelWidth)
                }
            }
        }
    }

    func testIconPreferenceKeepsPanelAndGridSlotsFixedAndScalesFolderContents() {
        for screen in [CGRect(x: 0, y: 0, width: 1920, height: 1080),
                       CGRect(x: -1080, y: 100, width: 1080, height: 1920),
                       CGRect(x: 0, y: 0, width: 1280, height: 720),
                       CGRect(x: 0, y: 0, width: 3440, height: 1440)] {
            for edge in [CGRectEdge.minXEdge, .maxXEdge, .minYEdge] {
                let visible = screen.divided(atDistance: 30, from: .maxYEdge).remainder
                    .divided(atDistance: 81, from: edge).remainder
                let frame = LauncherLayout.frame(screen: screen, visible: visible)
                let baseline = GridGeometry.resolve(forPanel: frame.size)
                var previousIcon: CGFloat = 0
                var previousChildren = [Int: CGFloat]()
                for preference in LauncherIconSize.allCases {
                    XCTAssertTrue(visible.contains(frame))
                    XCTAssertEqual(frame.midX, visible.midX, accuracy: 0.5)
                    XCTAssertEqual(frame.midY, visible.midY, accuracy: 0.5)
                    let grid = GridGeometry.resolve(forPanel: frame.size, iconSize: preference)
                    XCTAssertEqual(grid.capacity, 35)
                    XCTAssertGreaterThan(grid.iconSize, previousIcon)
                    for count in [2, 9, 31, 36] {
                        let folder = FolderPanelMetrics(size: frame.size, itemCount: count, iconPreference: preference)
                        XCTAssertGreaterThan(folder.iconSize, previousChildren[count] ?? 0,
                                             "panel \(frame.size), \(preference), \(count) apps")
                        XCTAssertLessThanOrEqual(folder.iconSize, folder.itemWidth)
                        XCTAssertTrue(CGRect(origin: .zero, size: frame.size).contains(folder.panelRect))
                        if screen.width == 1920, edge == .minYEdge, count == 31 {
                            XCTAssertEqual(folder.iconSize, grid.iconSize)
                            XCTAssertFalse(folder.requiresScrolling)
                        }
                        previousChildren[count] = folder.iconSize
                    }
                    previousIcon = grid.iconSize
                    XCTAssertEqual(grid.columns, baseline.columns)
                    XCTAssertEqual(grid.rows, baseline.rows)
                    XCTAssertEqual(grid.horizontalInset, baseline.horizontalInset)
                    XCTAssertEqual(grid.cellWidth, baseline.cellWidth)
                    XCTAssertEqual(grid.fullPageGridHeight, baseline.fullPageGridHeight, accuracy: 0.01)
                    XCTAssertEqual(grid.itemHeight + grid.lineSpacing, baseline.itemHeight + baseline.lineSpacing, accuracy: 0.01)
                }
            }
        }
    }

    func testDenseFolderFitsEveryLabelAtDesktopSize() {
        for count in [19, 24, 35, 36] {
            let folder = FolderPanelMetrics(size: CGSize(width: 1440, height: 775), itemCount: count)
            let height = CGFloat(folder.rowCount) * folder.itemHeight
                + CGFloat(folder.rowCount - 1) * folder.rowSpacing
            XCTAssertLessThanOrEqual(height, folder.centeredGridHeight + 0.01)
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

    func testLatestLabelAndShortcutNamesFollowSelectedLanguage() {
        XCTAssertEqual(AppSettings.text(.latestApps, in: .simplifiedChinese), "最新")
        XCTAssertEqual(AppSettings.text(.latestApps, in: .traditionalChinese), "最新")
        XCTAssertEqual(AppSettings.text(.latestApps, in: .spanish), "Recientes")
        XCTAssertEqual(Hotkey(keyCode: 0x31, modifiers: 0x0100).displayName(in: .simplifiedChinese), "⌘空格")
        XCTAssertEqual(Hotkey(keyCode: 0x31, modifiers: 0x0100).displayName(in: .spanish), "⌘Espacio")
        XCTAssertEqual(Hotkey(keyCode: 999, modifiers: 0).displayName(in: .german), "Taste 999")
    }

    func testGridArrowsFollowVisualOrderInRightToLeftLayouts() {
        typealias Direction = OrbitPadViewModel.MoveDirection
        XCTAssertEqual(Direction(keyCode: 123, rightToLeft: false), .left)
        XCTAssertEqual(Direction(keyCode: 123, rightToLeft: true), .right)
        XCTAssertEqual(Direction(keyCode: 124, rightToLeft: true), .left)
        XCTAssertEqual(Direction(keyCode: 125, rightToLeft: true), .down)
        XCTAssertEqual(Direction(keyCode: 126, rightToLeft: true), .up)
        XCTAssertNil(Direction(keyCode: 53, rightToLeft: true))
    }

    @MainActor
    func testLanguagePickerUsesDistinctNativeNames() {
        let titles = AppSettings.Language.allCases.map(\.title)
        XCTAssertEqual(Set(titles).count, titles.count)
        XCTAssertEqual(AppSettings.Language.allCases.count, 10)
        XCTAssertEqual(AppSettings.defaultLanguage, .system)
        XCTAssertFalse(AppSettings.defaultLaunchAtLogin)
        XCTAssertEqual(AppSettings.Language.persistedValue("system"), .system)
        XCTAssertEqual(AppSettings.Language.korean.localeIdentifier, "ko")
        XCTAssertEqual(AppSettings.Language.persistedValue("chinese"), .simplifiedChinese)
    }

    @MainActor
    func testRecorderStopsOnceWhenSettingsLosesFocusAndKeepsPreviousShortcut() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 120),
                              styleMask: [.titled], backing: .buffered, defer: false)
        let recorder = ShortcutRecorderButton(frame: NSRect(x: 0, y: 0, width: 180, height: 26))
        window.contentView?.addSubview(recorder)
        recorder.updateDisplayedHotkey(.commandF4)
        var recordingStates: [Bool] = []
        recorder.onRecordingChanged = { recordingStates.append($0) }
        recorder.onChange = { _ in XCTFail("Leaving the settings window must preserve the shortcut") }

        recorder.performClick(nil)
        XCTAssertEqual(recordingStates, [true])
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        XCTAssertEqual(recordingStates, [true, false])
        XCTAssertEqual(recorder.title, Hotkey.commandF4.displayName)
        recorder.cancelRecording()
        XCTAssertEqual(recordingStates, [true, false])
    }

    @MainActor
    func testRecorderCommitsOnceAndDistinguishesEscapeDeleteAndModifiedDelete() throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 120),
                              styleMask: [.titled], backing: .buffered, defer: false)
        let recorder = ShortcutRecorderButton(frame: window.contentView!.bounds)
        window.contentView?.addSubview(recorder)
        var changes: [Hotkey?] = []
        recorder.onChange = { changes.append($0) }

        func press(_ code: UInt16, _ flags: NSEvent.ModifierFlags = [], repeating: Bool = false) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: "",
                charactersIgnoringModifiers: "", isARepeat: repeating, keyCode: code
            ))
            XCTAssertTrue(recorder.performKeyEquivalent(with: event))
        }

        recorder.performClick(nil)
        try press(0, [.command, .option], repeating: true)
        XCTAssertTrue(changes.isEmpty)
        XCTAssertTrue(recorder.isRecording)
        try press(0, [.command, .option])
        XCTAssertFalse(recorder.isRecording)
        XCTAssertEqual(changes, [Hotkey(keyCode: 0, modifiers: 0x0900)])
        recorder.performClick(nil)
        try press(0x35)
        XCTAssertEqual(recorder.title, "⌥⌘A")
        XCTAssertFalse(recorder.isRecording)
        XCTAssertEqual(changes.count, 1)

        recorder.performClick(nil)
        try press(0x69, .function)
        XCTAssertEqual(recorder.title, "F13")
        recorder.performClick(nil)
        try press(0x33, .control)
        XCTAssertEqual(recorder.title, "⌃⌫")
        recorder.performClick(nil)
        try press(0x33)
        XCTAssertEqual(recorder.title, recorder.idleTitle)
        XCTAssertEqual(changes, [Hotkey(keyCode: 0, modifiers: 0x0900),
                                 Hotkey(keyCode: 0x69, modifiers: 0),
                                 Hotkey(keyCode: 0x33, modifiers: 0x1000), nil])
    }

    func testRecordedHotkeyDisplayAndConflictDetection() {
        XCTAssertEqual(Hotkey(keyCode: 0x76, modifiers: 0).displayName, "F4")
        XCTAssertFalse(Hotkey(keyCode: 0x76, modifiers: 0).isLikelySystemShortcut)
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
    func testLoginOfferOnlyAppearsForNewInstallWithoutPriorChoice() {
        for choice in [nil, true, false] as [Bool?] {
            for migrated in [true, false] {
                for existing in [true, false] {
                    XCTAssertEqual(AppSettings.needsLoginChoice(
                        storedValue: choice, migrationApplied: migrated, hasExistingSettings: existing
                    ), choice == nil && !migrated && !existing)
                }
            }
        }
    }

    func testPreferredLanguageHandlesRegionsAndUnsupportedFirstChoice() {
        typealias Language = AppSettings.Language
        XCTAssertEqual(Language.preferred(in: ["es-419"]), .spanish)
        XCTAssertEqual(Language.preferred(in: ["it-IT", "es_MX", "en"]), .spanish)
        XCTAssertEqual(Language.preferred(in: ["en-GB", "es-ES"]), .english)
        XCTAssertEqual(Language.preferred(in: ["zh-MO"]), .traditionalChinese)
        XCTAssertEqual(Language.preferred(in: ["zh-Hans-HK"]), .simplifiedChinese)
        XCTAssertEqual(Language.preferred(in: ["pt-BR"]), .english)
        XCTAssertEqual(Language.spanish.title, "Español")
        XCTAssertEqual(Language.persistedValue("spanish")?.localeIdentifier, "es")
    }

    func testLinkedAppUsesTargetIconWithoutChangingItsLaunchURL() throws {
        let fm = FileManager.default
        let directory = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let target = directory.appendingPathComponent("Browser.app")
        let link = directory.appendingPathComponent("Shortcut.app")
        try fm.createDirectory(at: target, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: directory) }
        try fm.createSymbolicLink(atPath: link.path, withDestinationPath: "Browser.app")
        XCTAssertEqual(IconCache.iconURL(for: link).path, target.resolvingSymlinksInPath().path)
        XCTAssertEqual(IconCache.iconURL(for: target).path, target.resolvingSymlinksInPath().path)
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: link.path), "Browser.app")
        try fm.removeItem(at: target)
        XCTAssertEqual(IconCache.iconURL(for: link), link)
    }

    func testIconSizePreservesGridCapacityAndScalesDenseFolders() {
        XCTAssertEqual(LauncherIconSize.preference(nil), .medium)
        XCTAssertEqual(LauncherIconSize.preference("unknown"), .medium)
        XCTAssertEqual(GridGeometry.resolve(forPanel: CGSize(width: 1440, height: 775)).iconSize, 86)
        for size in [CGSize(width: 1440, height: 775), CGSize(width: 720, height: 420),
                     CGSize(width: 715, height: 1320), CGSize(width: 2900, height: 1750)] {
            let medium = GridGeometry.resolve(forPanel: size)
            var lastIcon: CGFloat = 0
            var lastFolderIcon: CGFloat = 0
            for preference in LauncherIconSize.allCases {
                XCTAssertEqual(LauncherIconSize.preference(preference.rawValue), preference)
                let grid = GridGeometry.resolve(forPanel: size, iconSize: preference)
                if preference == .medium { XCTAssertEqual(grid, medium) }
                XCTAssertEqual(grid.capacity, 35)
                XCTAssertEqual(grid.columns, medium.columns)
                XCTAssertGreaterThan(grid.iconSize, lastIcon)
                XCTAssertLessThanOrEqual(grid.iconSize, grid.cellWidth)
                XCTAssertEqual(grid.fullPageGridHeight, LauncherLayout.gridSize(in: size).height, accuracy: 0.01)
                lastIcon = grid.iconSize
                let folder = FolderPanelMetrics(size: size, itemCount: 36, iconPreference: preference)
                XCTAssertGreaterThan(folder.iconSize, lastFolderIcon)
                XCTAssertLessThanOrEqual(folder.iconSize, folder.itemWidth)
                XCTAssertTrue(CGRect(origin: .zero, size: size).contains(folder.panelRect))
                if size.width >= 1440 { XCTAssertFalse(folder.requiresScrolling) }
                lastFolderIcon = folder.iconSize
            }
        }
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
            let tools = try XCTUnwrap(snapshot.orderedFolders.first { $0.sourceURL == CatalogFolder.utilitiesURL })
            XCTAssertTrue(tools.children.contains { $0.id == keychain.id })
            XCTAssertTrue(tools.children.contains { $0.id == "com.apple.Terminal" })
            let grouped = snapshot.orderedFolders.flatMap(\.children).map(\.id)
            XCTAssertEqual(grouped.count, Set(grouped).count)
        }
    }

    @MainActor
    func testInPlaceUpdateRefreshesArtworkWithoutMovingOrRediscoveringTheApp() async throws {
        let id = UUID().uuidString
        let base = URL.temporaryDirectory.appending(path: id)
        let root = base.appending(path: "Applications")
        let url = root.appending(path: "Editor.app")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let repository = LayoutRepository(directory: base.appending(path: "Saved"))
        defer {
            repository.flush()
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: base)
        }
        try makeTestApplication(at: url, bundleIdentifier: "test.editor")
        let refreshed = expectation(description: "Artwork reloaded after update")
        var renders = 0
        let cache = IconCache { _, _ in
            renders += 1
            if renders == 2 { refreshed.fulfill() }
            return nil
        }
        let model = OrbitPadViewModel(catalog: AppCatalogService(searchRoots: [root]),
                                      repository: repository, defaults: defaults, icons: cache)
        await model.bootstrap()
        let original = try XCTUnwrap(model.pages.first?.items.first?.app)
        let page = model.pages.first?.id
        _ = cache.appIcon(for: original)
        model.togglePin(original)
        let changed = try XCTUnwrap(original.bundleModifiedAt).addingTimeInterval(-60)
        try FileManager.default.setAttributes([.modificationDate: changed], ofItemAtPath: url.path)
        await model.refreshCatalog()
        let current = try XCTUnwrap(model.pages.first?.items.first?.app)
        XCTAssertEqual(model.pages.first?.id, page)
        XCTAssertEqual(current.id, original.id)
        XCTAssertNotEqual(current.bundleModifiedAt, original.bundleModifiedAt)
        XCTAssertEqual(model.highlights.pinned, [current])
        XCTAssertTrue(model.highlights.newIDs.isEmpty)
        _ = cache.appIcon(for: current)
        await fulfillment(of: [refreshed], timeout: 2)
    }

    @MainActor
    func testManualSlotsSurviveRelaunchNewAppsAndTemporaryRemoval() async throws {
        let fm = FileManager.default
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let base = fm.temporaryDirectory.appending(path: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? fm.removeItem(at: base)
        }
        let root = base.appending(path: "Applications", directoryHint: .isDirectory)
        let repository = LayoutRepository(directory: base.appending(path: "Saved"))
        let catalog = AppCatalogService(searchRoots: [root])
        for name in ["Alpha", "Beta", "Gamma"] {
            try makeTestApplication(at: root.appending(path: name + ".app"), bundleIdentifier: "test." + name)
        }
        let first = OrbitPadViewModel(catalog: catalog, repository: repository, defaults: defaults, icons: fixtureIcons)
        await first.bootstrap()
        let items = try XCTUnwrap(first.pages.first?.items)
        XCTAssertEqual(items.count, 3)
        let moving = try XCTUnwrap(items.last)
        let drag = first.beginDrag(moving, vertical: false)
        XCTAssertTrue(first.endDrag(drag, placement: .slot(items[0].id)))
        repository.flush()
        let arranged = first.pages[0]
        XCTAssertEqual(arranged.items[0].id, moving.id)
        let missing = try XCTUnwrap(arranged.items[1].app)
        let offline = base.appending(path: "Offline", directoryHint: .isDirectory)
        try fm.moveItem(at: root, to: offline)

        let next = OrbitPadViewModel(catalog: catalog, repository: repository, defaults: defaults, icons: fixtureIcons)
        await next.bootstrap()
        await next.refreshCatalog()
        XCTAssertEqual(next.pages[0].id, arranged.id)
        XCTAssertEqual(next.pages[0].items.map(\.id), arranged.items.map(\.id))
        XCTAssertTrue(next.pages[0].items[1].isVacant)
        try fm.moveItem(at: offline, to: root)
        try makeTestApplication(at: root.appending(path: "Aardvark.app"), bundleIdentifier: "test.new")
        next.updateGeometry(forPanel: CGSize(width: 700, height: 1100), iconSize: .large)
        await next.refreshCatalog()
        XCTAssertFalse(next.pages[0].items[1].isVacant)
        XCTAssertEqual(next.pages[0].items.map(\.id), arranged.items.map(\.id) + ["app:test.new"])
        next.hideFromGrid(itemId: moving.id)
        XCTAssertTrue(fm.fileExists(atPath: try XCTUnwrap(moving.app).bundleURL.path))
        XCTAssertEqual(next.pages[0].items.map(\.id), arranged.items.dropFirst().map(\.id) + ["app:test.new"])
        repository.flush()
        let last = OrbitPadViewModel(catalog: catalog, repository: repository, defaults: defaults, icons: fixtureIcons)
        await last.bootstrap()
        XCTAssertEqual(last.pages[0].items.map(\.id), arranged.items.dropFirst().map(\.id) + ["app:test.new"])
        XCTAssertEqual(last.pages[0].items[0].app?.id, missing.id)
        try fm.removeItem(at: missing.bundleURL)
        await last.refreshCatalog()
        XCTAssertEqual(last.pages[0].items.map(\.id), [arranged.items[2].id, "app:test.new"])
        XCTAssertFalse(last.pages[0].items.contains(where: \.isVacant))
        repository.flush()
    }

    func testFinderMustConfirmTheRequestedApplicationBeforeRemovingItsSlot() {
        let app = URL(filePath: "/Applications/Example.app", directoryHint: .isDirectory)
        let other = URL(filePath: "/Applications/Other.app", directoryHint: .isDirectory)
        let destination = URL(filePath: "/Users/test/.Trash/Example.app", directoryHint: .isDirectory)
        XCTAssertEqual(TrashResult.recycleResult(for: app, destinations: [app: destination], error: nil), .moved)
        XCTAssertEqual(TrashResult.recycleResult(for: app, destinations: [:], error: nil), .failed)
        XCTAssertEqual(TrashResult.recycleResult(for: app, destinations: [other: destination], error: nil), .failed)
        XCTAssertEqual(TrashResult.recycleResult(for: app, destinations: [:], error: CocoaError(.userCancelled)), .cancelled)
    }

    func testOnlyFailedWorkspaceMovesMayRequestFinder() {
        XCTAssertTrue(TrashResult.denied.canRequestFinder)
        XCTAssertTrue(TrashResult.failed.canRequestFinder)
        for result in [TrashResult.cancelled, .rejected, .moved, .inUse, .readOnly, .unavailable, .automationDenied] {
            XCTAssertFalse(result.canRequestFinder)
        }
        let cancellation = NSError(domain: NSOSStatusErrorDomain, code: -128)
        XCTAssertFalse(TrashResult.failure(cancellation).canRequestFinder)
    }

    func testTrashErrorsPreserveCancellationPermissionAndVolumeState() {
        let cancelled = NSError(domain: NSOSStatusErrorDomain, code: -128)
        let wrapper = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError,
                              userInfo: [NSUnderlyingErrorKey: cancelled])
        XCTAssertEqual(TrashResult.failure(wrapper), .cancelled)
        XCTAssertFalse(TrashTarget.needsAccess(wrapper))
        XCTAssertEqual(TrashResult.failure(POSIXError(.EACCES)), .denied)
        XCTAssertEqual(TrashResult.failure(NSError(domain: NSOSStatusErrorDomain, code: -54)), .denied)
        XCTAssertEqual(TrashResult.failure(POSIXError(.EBUSY)), .inUse)
        XCTAssertEqual(TrashResult.failure(POSIXError(.EROFS)), .readOnly)
        XCTAssertEqual(TrashResult.failure(CocoaError(.fileWriteVolumeReadOnly)), .readOnly)
        XCTAssertEqual(TrashResult.failure(CocoaError(.fileNoSuchFile)), .failed)
    }

    @MainActor
    func testTrashServiceRefusesBundlesOutsideApplicationFolders() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appending(path: "Fixture.app")
        try makeTestApplication(at: url, bundleIdentifier: "test.fixture")
        let target = try XCTUnwrap(TrashTarget(url: url, identifier: "test.fixture"))
        do {
            try await LauncherService.moveToTrash(target)
            XCTFail("The service must reject a bundle outside its application roots")
        } catch LauncherError.trashFailed {}
        XCTAssertTrue(target.matches(url))
    }

    @MainActor
    func testConfirmedTrashRejectsReplacedOrUnrelatedApplications() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appending(path: "Sample.app")
        let other = root.appending(path: "Other.app")
        try makeTestApplication(at: url, bundleIdentifier: "test.sample")
        try makeTestApplication(at: other, bundleIdentifier: "test.other")
        let app = AppItem(bundleIdentifier: "test.sample", displayName: "Sample", bundleURL: url, isSystemApp: false)
        let request = try XCTUnwrap(TrashRequest(app))
        XCTAssertFalse(request.target.matches(other))
        XCTAssertFalse(TrashTarget.needsAccess(CocoaError(.userCancelled)))
        XCTAssertFalse(TrashTarget.needsAccess(CocoaError(.fileNoSuchFile)))
        XCTAssertTrue(TrashTarget.needsAccess(NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError,
            userInfo: [NSUnderlyingErrorKey: POSIXError(.EPERM)])))
        let encoded = try JSONEncoder().encode(request.target)
        let target = try JSONDecoder().decode(TrashTarget.self, from: encoded)
        XCTAssertEqual(target.validatedURL(in: [root])?.path, url.path)
        XCTAssertNil(target.validatedURL(in: [root.appending(path: "Elsewhere")]))
        let mismatched = try XCTUnwrap(TrashTarget(url: url, identifier: "test.fake"))
        XCTAssertNil(mismatched.validatedURL(in: [root]))
        let alias = root.appending(path: "Alias.app")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: url)
        XCTAssertNil(TrashTarget(url: alias, identifier: "test.sample"))
        XCTAssertNil(TrashTarget(url: url, identifier: "com.apple.Safari"))
        XCTAssertNil(TrashTarget(url: url, identifier: "com.iashes.launchpad"))
        try FileManager.default.moveItem(at: url, to: root.appending(path: "Previous.app"))
        try makeTestApplication(at: url, bundleIdentifier: "test.sample")
        XCTAssertFalse(target.matches(url))
        XCTAssertNil(target.validatedURL(in: [root]))
    }

    @MainActor
    func testFolderDefersNewInstallAndReindexKeepsUnchangedSearchResults() async throws {
        let id = UUID().uuidString
        let base = URL.temporaryDirectory.appending(path: id)
        let root = base.appending(path: "Applications")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let repository = LayoutRepository(directory: base.appending(path: "Saved"))
        defer {
            repository.flush()
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: base)
        }
        try makeTestApplication(at: root.appending(path: "NoteBook.app"), bundleIdentifier: "test.Book")
        let model = OrbitPadViewModel(catalog: AppCatalogService(searchRoots: [root]),
                                      repository: repository, defaults: defaults, icons: fixtureIcons)
        await model.bootstrap()
        let app = try XCTUnwrap(model.pages.first?.items.first?.app)
        let folder = FolderItem(name: "Writing", children: [app])
        model.openFolderItem(folder)
        model.beginFolderRename(folder.id)
        try makeTestApplication(at: root.appending(path: "NotePad.app"), bundleIdentifier: "test.Pad")
        await model.refreshCatalog()
        XCTAssertEqual(model.pages.flatMap(\.items).count, 1)
        model.closeFolder()
        XCTAssertFalse(model.isRenamingFolder)
        XCTAssertEqual(model.pages.flatMap(\.items).count, 2)

        model.searchQuery = "Note"
        model.updateSearch()
        let timeout = ContinuousClock.now + .seconds(3)
        while model.isPreparingSearch && .now < timeout { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(model.searchResults.count, 2)
        model.hideFromGrid(itemId: GridItem.app(app).id)
        // No suspension here. The old match must already be gone and the
        // unaffected icon must remain visible before the async index returns.
        XCTAssertEqual(model.searchResults.compactMap { $0.app?.id }, ["test.Pad"])
        model.hideFromGrid(itemId: try XCTUnwrap(model.searchResults.first?.id))
        XCTAssertTrue(model.searchResults.isEmpty)
        model.searchQuery = "Book"
        model.updateSearch()
        XCTAssertTrue(model.searchResults.isEmpty)
        await model.launch(app, source: .search) { _ in XCTFail("A removed result must not launch") }
        while model.isPreparingSearch && .now < timeout { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertFalse(model.isPreparingSearch)
        XCTAssertTrue(model.searchResults.isEmpty)
    }

    @MainActor
    func testActivationClearsOnlyTheOpenedAppAcrossRescanAndRestart() async throws {
        let id = UUID().uuidString
        let base = URL.temporaryDirectory.appending(path: id)
        let root = base.appending(path: "Applications")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let repository = LayoutRepository(directory: base.appending(path: "Saved"))
        defer {
            repository.flush()
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: base)
        }
        let catalog = AppCatalogService(searchRoots: [root])
        try makeTestApplication(at: root.appending(path: "Existing.app"), bundleIdentifier: "test.existing")
        let model = OrbitPadViewModel(catalog: catalog, repository: repository, defaults: defaults, icons: fixtureIcons)
        await model.bootstrap()
        XCTAssertTrue(model.highlights.newIDs.isEmpty)
        for name in ["Opened", "Unopened", "QuickExit", "EarlyActivation"] {
            try makeTestApplication(at: root.appending(path: name + ".app"), bundleIdentifier: "test." + name)
        }
        model.recordLaunch(id: "test.QuickExit", source: .workspace)
        model.recordActivation(id: "test.EarlyActivation")
        await model.refreshCatalog()
        XCTAssertEqual(model.highlights.newIDs, ["test.Opened", "test.Unopened"])
        XCTAssertEqual(model.pages.flatMap(\.items).count, 5)
        let pages = model.pages
        model.recordActivation(id: "test.Opened")
        model.recordActivation(id: "test.Opened")
        XCTAssertEqual(model.highlights.recent.map(\.id), ["test.Unopened"])
        XCTAssertEqual(model.highlights.newIDs, ["test.Unopened"])
        let opened = try XCTUnwrap(pages.flatMap(\.items).compactMap(\.app).first { $0.id == "test.Opened" })
        var usage = AppDiscovery.load(from: defaults)
        let later = Date.now.addingTimeInterval(10)
        usage.launched(opened.id, now: later)
        XCTAssertTrue(usage.highlights(in: [opened.id: opened], now: later).frequent.isEmpty)
        await model.refreshCatalog()
        repository.flush()
        let restored = OrbitPadViewModel(catalog: catalog, repository: repository, defaults: defaults, icons: fixtureIcons)
        restored.updateHighlights() // Opening the panel before bootstrap finishes.
        await restored.bootstrap()
        XCTAssertEqual(restored.pages, pages)
        XCTAssertEqual(restored.highlights.newIDs, ["test.Unopened"])
        restored.recordLaunch(id: "test.Unopened", source: .workspace)
        XCTAssertTrue(restored.highlights.recent.isEmpty)
        XCTAssertTrue(restored.highlights.newIDs.isEmpty)
    }

    @MainActor
    func testLauncherNeverReopensItselfAndFrequentExclusionsSurviveRestart() async throws {
        let id = UUID().uuidString
        let base = URL.temporaryDirectory.appending(path: id)
        let root = base.appending(path: "Applications")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let repository = LayoutRepository(directory: base.appending(path: "Saved"))
        defer {
            repository.flush()
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: base)
        }
        try makeTestApplication(at: root.appending(path: "Launcher.app"), bundleIdentifier: AppItem.launcherID)
        try makeTestApplication(at: root.appending(path: "Other.app"), bundleIdentifier: "test.other")
        let catalog = AppCatalogService(searchRoots: [root])
        let model = OrbitPadViewModel(catalog: catalog, repository: repository, defaults: defaults, icons: fixtureIcons)
        await model.bootstrap()
        let apps = model.pages.flatMap(\.items).compactMap(\.app)
        let launcher = try XCTUnwrap(apps.first(where: \.isLauncher))
        let other = try XCTUnwrap(apps.first { !$0.isLauncher })
        XCTAssertFalse(launcher.canMoveToTrash)
        XCTAssertNil(TrashRequest(launcher))
        XCTAssertTrue(other.canMoveToTrash)
        model.togglePin(launcher)
        let dismissal = expectation(forNotification: .orbitPadDismissPanel, object: nil)
        let rootView = OrbitPadRootView(viewModel: model, onOpenSettings: {})
        rootView.launchAndDismiss(launcher, source: .launcher)
        await fulfillment(of: [dismissal], timeout: 1)
        await model.launch(launcher, source: .launcher) { _ in XCTFail("Must not reopen the launcher") }
        await model.launch(launcher, source: .search) { _ in XCTFail("Must not reopen a search result for self") }
        model.setFrequentExclusion(true, for: launcher, showFrequentApps: true)
        XCTAssertTrue(model.excludedFromFrequent.isEmpty)
        await model.launch(other, source: .search) { url in
            XCTAssertEqual(url, other.bundleURL)
            model.recordLaunch(id: other.id, source: .workspace)
        }
        let movedURL = root.appending(path: "Renamed.app")
        try FileManager.default.moveItem(at: other.bundleURL, to: movedURL)
        await model.refreshCatalog()
        var openedURL: URL?
        await model.launch(other, source: .launcher) { openedURL = $0 }
        XCTAssertEqual(openedURL?.path, movedURL.path)
        model.setFrequentExclusion(true, for: other, showFrequentApps: true)
        repository.flush()
        let restored = OrbitPadViewModel(catalog: catalog, repository: repository, defaults: defaults, icons: fixtureIcons)
        await restored.bootstrap()
        XCTAssertEqual(restored.excludedFromFrequent, [other.id])
        XCTAssertEqual(restored.highlights.pinned.map(\.id), [launcher.id])
        XCTAssertEqual(restored.pages, model.pages)
        restored.setFrequentExclusion(false, for: other, showFrequentApps: true)
        XCTAssertTrue(restored.excludedFromFrequent.isEmpty)
    }

    @MainActor
    func testFrequentMasterSwitchPreservesExclusionsAndRejectsStaleMenuActions() async throws {
        let id = UUID().uuidString
        let base = URL.temporaryDirectory.appending(path: id)
        let root = base.appending(path: "Applications")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let repository = LayoutRepository(directory: base.appending(path: "Saved"))
        defer {
            repository.flush()
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: base)
        }
        let catalog = AppCatalogService(searchRoots: [root])
        let settings = AppSettings(defaults: defaults)
        var usage = AppDiscovery()
        let now = Date()
        for name in ["Alpha", "Beta"] {
            let identifier = "test." + name
            try makeTestApplication(at: root.appending(path: name + ".app"), bundleIdentifier: identifier)
            for seconds in [-20, -10, 0] {
                usage.launched(identifier, now: now.addingTimeInterval(Double(seconds)))
            }
        }
        let initial = OrbitPadViewModel(catalog: catalog, repository: repository, defaults: defaults, icons: fixtureIcons)
        await initial.bootstrap()
        repository.flush()
        usage.save(to: defaults)
        let model = OrbitPadViewModel(catalog: catalog, repository: repository, defaults: defaults, icons: fixtureIcons)
        await model.bootstrap()
        func visible() -> Set<String> {
            Set(model.highlights.forHeader(showFrequentApps: settings.showFrequentApps).frequent.map(\.id))
        }
        let alpha = try XCTUnwrap(model.highlights.frequent.first { $0.id == "test.Alpha" })
        let beta = try XCTUnwrap(model.highlights.frequent.first { $0.id == "test.Beta" })
        model.setFrequentExclusion(true, for: alpha, showFrequentApps: settings.showFrequentApps)
        XCTAssertTrue(settings.showFrequentApps)
        XCTAssertEqual(visible(), [beta.id])
        settings.showFrequentApps = false
        model.setFrequentExclusion(false, for: alpha, showFrequentApps: settings.showFrequentApps)
        model.setFrequentExclusion(true, for: beta, showFrequentApps: settings.showFrequentApps)
        XCTAssertTrue(visible().isEmpty)
        XCTAssertEqual(model.excludedFromFrequent, [alpha.id])
        settings.showFrequentApps = true
        XCTAssertEqual(visible(), [beta.id])
        model.setFrequentExclusion(false, for: alpha, showFrequentApps: settings.showFrequentApps)
        XCTAssertEqual(visible(), [alpha.id, beta.id])
    }

    @MainActor
    func testResetPublishesOnlyAfterSuccessfulLayoutWrite() async throws {
        let id = UUID().uuidString
        let base = URL.temporaryDirectory.appending(path: id)
        let root = base.appending(path: "Applications")
        let saved = base.appending(path: "Saved")
        let file = saved.appending(path: "layout.json")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let repository = LayoutRepository(directory: saved)
        defer {
            repository.flush()
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: base)
        }
        try makeTestApplication(at: root.appending(path: "Notes.app"), bundleIdentifier: "test.Notes")
        let model = OrbitPadViewModel(catalog: AppCatalogService(searchRoots: [root]),
                                      repository: repository, defaults: defaults, icons: fixtureIcons)
        await model.bootstrap()
        let app = try XCTUnwrap(model.pages.first?.items.first?.app)
        model.togglePin(app)
        model.searchQuery = "Notes"
        let original = model.pages
        repository.flush()
        // A directory at the destination makes an atomic file replacement fail.
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        do {
            try await model.resetToDefaultLayout()
            XCTFail("Reset should propagate the write failure")
        } catch {
            XCTAssertEqual(model.pages, original)
            XCTAssertEqual(model.highlights.pinned.map(\.id), [app.id])
            XCTAssertEqual(model.searchQuery, "Notes")
        }
        try FileManager.default.removeItem(at: file)
        try await model.resetToDefaultLayout()
        let restored = try await repository.load()
        XCTAssertEqual(restored.pages, model.pages)
        XCTAssertNil(restored.pinnedAppIDs)
        XCTAssertTrue(model.highlights.pinned.isEmpty)
        XCTAssertTrue(model.searchQuery.isEmpty)
    }

    @MainActor
    func testPinsSurviveRestartAndOnlySuccessfulTrashRemovesTheShortcut() async throws {
        let id = UUID().uuidString
        let base = FileManager.default.temporaryDirectory.appending(path: id)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let root = base.appending(path: "Applications", directoryHint: .isDirectory)
        let repository = LayoutRepository(directory: base.appending(path: "Saved"))
        defer {
            repository.flush()
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: base)
        }
        for name in ["Alpha", "Beta", "Gamma"] {
            try makeTestApplication(at: root.appending(path: name + ".app"), bundleIdentifier: "test." + name)
        }
        let catalog = AppCatalogService(searchRoots: [root])
        let initial = OrbitPadViewModel(catalog: catalog, repository: repository, defaults: defaults, icons: fixtureIcons)
        await initial.bootstrap()
        let apps = initial.pages.flatMap(\.items).compactMap(\.app)
        guard apps.count == 3 else { return XCTFail("Expected three sample apps") }
        let a = apps[0], b = apps[1], c = apps[2]
        var layout = LayoutState.empty
        layout.pages = [Page(items: [.app(a), .folder(FolderItem(name: "Group", children: [b, c]))])]
        try await repository.saveImmediately(layout)
        await initial.bootstrap()
        let original = initial.pages
        initial.togglePin(c)
        initial.togglePin(a)
        XCTAssertEqual(original, initial.pages)
        let next = OrbitPadViewModel(catalog: catalog, repository: repository, defaults: defaults, icons: fixtureIcons)
        await next.bootstrap()
        XCTAssertEqual(next.highlights.pinned.map(\.id), [c.id, a.id])
        let before = next.pages
        next.togglePin(c)
        XCTAssertEqual(next.highlights.pinned.map(\.id), [a.id])
        XCTAssertEqual(next.pages, before)
        next.togglePin(c)
        let request = try XCTUnwrap(TrashRequest(a))
        do {
            try await next.trash(request) { _ in throw CocoaError(.userCancelled) }
            XCTFail("Cancellation must not commit a removal")
        } catch CocoaError.userCancelled {}
        XCTAssertEqual(next.pages, before)
        XCTAssertEqual(next.highlights.pinned.map(\.id), [a.id, c.id])
        do {
            try await next.trash(request) { _ in throw CocoaError(.fileWriteNoPermission) }
            XCTFail("Permission failure should reach the UI")
        } catch CocoaError.fileWriteNoPermission {}
        XCTAssertEqual(next.pages, before)
        XCTAssertEqual(next.highlights.pinned.map(\.id), [a.id, c.id])
        try await next.trash(request) { target in XCTAssertEqual(target.path, a.bundleURL.path) }
        XCTAssertEqual(next.highlights.pinned.map(\.id), [c.id])
        XCTAssertEqual(next.pages[0].items.first?.folder?.name, "Group")
        next.hideFromGrid(itemId: GridItem.app(c).id)
        XCTAssertTrue(next.highlights.pinned.isEmpty)
        let saved = try await repository.load()
        XCTAssertEqual(saved.pinnedAppIDs, [])
    }

    func testCatalogKeepsSuiteMembershipWhenLooseCopyWinsLaunchURL() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? fm.removeItem(at: root) }
        let editor = root.appending(path: "Editor.app", directoryHint: .isDirectory)
        let suite = root.appending(path: "Creative Suite", directoryHint: .isDirectory)
        try makeTestApplication(at: editor, bundleIdentifier: "test.editor")
        try makeTestApplication(at: suite.appending(path: "Editor.app"), bundleIdentifier: "test.editor")
        try makeTestApplication(at: suite.appending(path: "Player.app"), bundleIdentifier: "test.player")
        let catalog = AppCatalogService(searchRoots: [root])
        let first = await catalog.scan()
        let second = await catalog.scan()
        XCTAssertEqual(first.ordered.count, 2)
        XCTAssertEqual(first.orderedFolders.count, 1)
        let group = try XCTUnwrap(first.orderedFolders.first)
        XCTAssertEqual(group.id, second.orderedFolders.first?.id)
        XCTAssertEqual(Set(group.children.map(\.id)), ["test.editor", "test.player"])
        XCTAssertEqual(group.children.first { $0.id == "test.editor" }?.bundleURL.path, editor.path)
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

    func testTrackpadFrameIgnoresInactiveContactsAndReleasesThePreviousGesture() {
        var router = TrackpadFrameRouter()
        router.configure(.fourFingerPinch, devices: [1])
        func frame(_ scale: Float, _ time: Double) -> TrackpadGestureAction? {
            let touches = makeTouches(count: 4, scale: scale)
            return router.consume(device: 1, timestamp: time, count: 5) { index in
                index == 0 ? nil : touches[index - 1]
            }?.action
        }
        XCTAssertNil(frame(1, 1))
        XCTAssertEqual(frame(0.6, 1.1), .show)
        XCTAssertNil(router.consume(device: 1, timestamp: 1.2, count: 4) { _ in nil })
        XCTAssertNil(frame(0.6, 2))
        XCTAssertEqual(frame(1, 2.1), .hide)
        XCTAssertNil(router.consume(device: 2, timestamp: 3, count: 1) { _ in
            XCTFail("Must not read a disconnected device's frame")
            return nil
        })
    }

    func testTrackpadReconnectRequiresFreshContactAndGestureBaseline() {
        var router = TrackpadFrameRouter()
        router.configure(.fourFingerPinch, devices: [1])
        let normal = makeTouches(count: 4, scale: 1)
        let small = makeTouches(count: 4, scale: 0.6)
        XCTAssertNil(router.consume(device: 1, samples: [], timestamp: 1))
        XCTAssertFalse(router.receivedTouch)
        XCTAssertNil(router.consume(device: 1, samples: normal, timestamp: 1.1))
        XCTAssertTrue(router.receivedTouch)
        router.configure(.fourFingerPinch, devices: [2])
        XCTAssertFalse(router.receivedTouch)
        XCTAssertNil(router.consume(device: 1, samples: small, timestamp: 1.2))
        XCTAssertFalse(router.receivedTouch)
        XCTAssertNil(router.consume(device: 2, samples: small, timestamp: 1.3))
        XCTAssertTrue(router.receivedTouch)
        XCTAssertEqual(router.consume(device: 2, samples: normal, timestamp: 1.4)?.action, .hide)
        router.configure(.disabled, devices: [])
        XCTAssertFalse(router.receivedTouch)
    }

    func testSimultaneousTrackpadsHaveIndependentGestureSequences() {
        var router = TrackpadFrameRouter()
        router.configure(.fourFingerPinch, devices: [1, 2])
        let normal = makeTouches(count: 4, scale: 1)
        let small = makeTouches(count: 4, scale: 0.6)
        XCTAssertNil(router.consume(device: 1, samples: normal, timestamp: 1))
        XCTAssertNil(router.consume(device: 2, samples: small, timestamp: 1.01))
        XCTAssertNil(router.consume(device: 1, samples: [], timestamp: 1.02))
        let result = router.consume(device: 2, samples: normal, timestamp: 1.1)
        XCTAssertEqual(result?.action, .hide)
        router.configure(.disabled, devices: [])
        XCTAssertNotEqual(result?.generation, router.generation)
        XCTAssertNil(router.consume(device: 1, samples: small, timestamp: 2))
    }

    func testChangedFingerCountCannotTriggerFromAnOldPinchRadius() {
        var recognizer = TrackpadGestureRecognizer()
        for (index, count) in [4, 3, 4].enumerated() {
            let touches = makeTouches(count: count, scale: index == 0 ? 1 : 0.6)
            XCTAssertNil(recognizer.consume(samples: touches, timestamp: Double(index), preset: .fourFingerPinch))
        }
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
        XCTAssertEqual(AppSettings.resolvedTrackpadGesturePreference(nil), .fourFingerPinch)
        XCTAssertEqual(AppSettings.resolvedTrackpadGesturePreference("invalid"), .fourFingerPinch)
        for preset in TrackpadGesturePreset.allCases {
            XCTAssertEqual(AppSettings.resolvedTrackpadGesturePreference(preset.rawValue), preset)
        }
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

private extension AppSettings {
    static var missingLocalizationEntries: [String] {
        TextKey.allCases.flatMap { key in
            Language.allCases.filter { $0 != .system }.compactMap { language in
                let value = localized[key]?[language]?.trimmingCharacters(in: .whitespacesAndNewlines)
                return value?.isEmpty == false ? nil : "\(key.rawValue).\(language.rawValue)"
            }
        }
    }

    static var localizationFormatMismatches: [String] {
        TextKey.allCases.flatMap { key -> [String] in
            guard let translations = localized[key],
                  let english = translations[.english] else { return [] }
            let expected = formatSignature(english)
            return Language.allCases.filter { $0 != .system }.compactMap { language in
                guard let value = translations[language] else { return nil }
                return formatSignature(value) == expected
                    ? nil
                    : "\(key.rawValue).\(language.rawValue)"
            }
        }
    }

    private static func formatSignature(_ value: String) -> [String] {
        let pattern = #"%(?:(\d+)\$)?([@diu])"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        var implicitPosition = 1
        return expression.matches(in: value, range: range).map { match in
            let explicitRange = match.range(at: 1)
            let typeRange = match.range(at: 2)
            let position: Int
            if explicitRange.location != NSNotFound,
               let swiftRange = Range(explicitRange, in: value),
               let explicit = Int(value[swiftRange]) {
                position = explicit
            } else {
                position = implicitPosition
                implicitPosition += 1
            }
            let type = Range(typeRange, in: value).map { String(value[$0]) } ?? "?"
            return "\(position):\(type)"
        }.sorted()
    }
}
