import XCTest
@testable import OrbitPad

@MainActor
final class DockShortcutTests: XCTestCase {
    private let app = URL(filePath: "/Applications/Launch Space.app", directoryHint: .isDirectory)
    private let spacer: DockShortcut.Tile = ["tile-type": "spacer-tile", "GUID": 100]

    func testOnlyInstalledBackgroundLaunchClaimsAutomaticPinOnce() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        func claim(_ url: URL, background: Bool = true) -> Bool {
            DockShortcutStore.claimAutomaticPin(background: background, app: url, defaults: defaults)
        }
        XCTAssertFalse(claim(URL(filePath: "/Volumes/LaunchSpace/LaunchSpace.app")))
        XCTAssertFalse(claim(URL(filePath: "/tmp/Build/Products/Debug/LaunchSpace.app")))
        XCTAssertFalse(claim(URL(filePath: "/ApplicationsBackup/LaunchSpace.app")))
        XCTAssertFalse(claim(app, background: false))
        XCTAssertTrue(claim(app))
        XCTAssertFalse(claim(app))
        XCTAssertTrue(DockShortcut.isInstalled(URL(filePath: "/Users/Example/Applications/LaunchSpace.app"),
                                               home: URL(filePath: "/Users/Example")))
    }

    func testAppendPreservesOrderAndRecognizesURLWithoutIdentifier() throws {
        let shortcut = DockShortcut(app: app)
        let original: [DockShortcut.Tile] = [spacer, ["tile-type": "file-tile", "tile-data": ["book": Data([5])]]]
        let result = try XCTUnwrap(shortcut.updating(original, action: .add))
        XCTAssertEqual(result.count, original.count + 1)
        XCTAssertEqual(Array(result.dropLast()) as NSArray, original as NSArray)
        XCTAssertEqual(shortcut.status(in: result), .saved)
        XCTAssertNil(shortcut.updating(result, action: .add))
        XCTAssertNil(shortcut.updating([], action: .check))
        let urlOnly = ["tile-data": ["file-data": ["_CFURLString": "file:///Applications/Launch%20Space.app/"]]]
        XCTAssertEqual(shortcut.status(in: [urlOnly]), .saved)
        XCTAssertEqual(shortcut.status(in: [], fixed: [urlOnly]), .pinned)
        let hydrated: DockShortcut.Tile = ["tile-data": [
            "file-data": ["_CFURLString": app.absoluteString], "book": Data([1])] as DockShortcut.Tile]
        XCTAssertEqual(shortcut.status(in: [hydrated]), .pinned)
        XCTAssertTrue(PropertyListSerialization.propertyList(result, isValidFor: .binary))
    }

    func testOtherCopyRequiresExplicitReplacementAndKeepsPosition() throws {
        let shortcut = DockShortcut(app: app)
        let other: DockShortcut.Tile = ["tile-type": "file-tile", "GUID": 27, "tile-data": [
            "bundle-identifier": DockShortcut.identifier, "book": Data([1, 2, 3])] as DockShortcut.Tile]
        let tiles = [other, spacer]
        XCTAssertEqual(shortcut.status(in: tiles), .otherCopy)
        XCTAssertNil(shortcut.updating(tiles, action: .add))
        XCTAssertNil(shortcut.updating([spacer], action: .replaceOtherCopy))
        XCTAssertNil(shortcut.updating([other, other], action: .replaceOtherCopy))
        let updated = try XCTUnwrap(shortcut.updating(tiles, action: .replaceOtherCopy))
        XCTAssertEqual(updated.count, 2)
        XCTAssertEqual(updated.last?["GUID"] as? Int, 100)
        XCTAssertEqual(updated.first?["GUID"] as? Int, 27)
        XCTAssertEqual(shortcut.status(in: updated), .saved)
        XCTAssertNil((updated.first?["tile-data"] as? DockShortcut.Tile)?["book"])
    }

    func testEmbeddedServiceChecksDockWithoutWritingOrPrompting() async throws {
        let store = DockShortcutStore()
        store.perform(.check)
        let deadline = ContinuousClock.now + .seconds(5)
        while store.status == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(30))
        }
        let result = try XCTUnwrap(store.status)
        XCTAssertTrue([DockShortcutStatus.needsInstall, .pinned, .saved].contains(result))
    }
}
