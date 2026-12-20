import XCTest
@testable import OrbitPad

@MainActor
final class LauncherStateTests: XCTestCase {
    func testPrivacyPolicyFollowsInterfaceLanguage() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = AppSettings(defaults: defaults)
        let chinese = "https://github.com/skyzizhu/launchpad/blob/main/PRIVACY.zh-CN.md"
        let english = "https://github.com/skyzizhu/launchpad/blob/main/PRIVACY.md"

        for language in AppSettings.Language.allCases {
            settings.language = language
            let selected = language == .system ? settings.systemLanguage : language
            let isChinese = selected == .simplifiedChinese || selected == .traditionalChinese
            XCTAssertEqual(settings.privacyPolicyURL?.absoluteString, isChinese ? chinese : english, language.rawValue)
        }
    }

    func testInterruptedFolderAnimationCannotCompleteAfterReopeningSameFolder() throws {
        let state = FolderPresentation()
        let id = UUID()
        let origin = CGRect(x: 30, y: 45, width: 70, height: 70)
        state.frames.values[id] = origin

        XCTAssertTrue(state.beginOpening(id))
        XCTAssertFalse(state.beginOpening(UUID()))
        let first = try XCTUnwrap(state.expansionToken(for: id))
        state.expand()
        XCTAssertNil(state.expansionToken(for: id))
        state.frames.values[id] = .zero
        XCTAssertEqual(state.frame(for: id), origin)

        let close = state.beginClosing(id)
        state.collapse()
        state.finishOpening(id, token: first)
        XCTAssertEqual(state.mode, .closingFolder(id))
        XCTAssertTrue(state.canFinishClosing(close))

        state.reset()
        XCTAssertTrue(state.beginOpening(id))
        let second = try XCTUnwrap(state.expansionToken(for: id))
        state.expand()
        state.finishOpening(id, token: first)
        XCTAssertEqual(state.mode, .openingFolder(id))
        XCTAssertFalse(state.canFinishClosing(close))
        state.finishOpening(id, token: second)
        XCTAssertEqual(state.mode, .folder(id))
        XCTAssertFalse(state.transitioning)
    }

    func testPagerPreloadsOncePerBoundaryAndCanReverseDuringSettling() {
        let pager = PagerInteractionState()
        func move(_ distance: CGFloat) -> Int? {
            pager.track(distance: distance, width: 1000, source: 1, count: 5)
        }
        pager.pointerRoute = .paging
        XCTAssertNil(move(-380))
        XCTAssertEqual(move(-560), 2)
        XCTAssertNil(move(-580))
        XCTAssertTrue(pager.settle(to: 2, source: 1, width: 1000, velocity: 0, duration: 0.28, reduceMotion: false))
        _ = pager.advance(by: 1.0 / 60, width: 1000, source: 1, count: 5)
        let interrupted = pager.displacement
        _ = move(20)
        XCTAssertEqual(pager.displacement, interrupted - 0.02, accuracy: 0.0001)
        XCTAssertNil(pager.target)
        XCTAssertEqual(pager.advance(by: 0.1, width: 1000, source: 1, count: 5), .unchanged)
        XCTAssertEqual(move(480), 1)
        pager.reset(to: 1)
        XCTAssertFalse(pager.isPaging)
        XCTAssertEqual(pager.pointerRoute, .undecided)
        XCTAssertNil(pager.center)
        XCTAssertEqual(pager.displacement, 0)
    }

    func testPagerImmediateCommitAndAnimatedArrival() {
        let pager = PagerInteractionState()
        XCTAssertFalse(pager.settle(to: 3, source: 1, width: 800, velocity: nil, duration: 0.28, reduceMotion: true))
        XCTAssertFalse(pager.isPaging)
        XCTAssertNil(pager.target)
        XCTAssertTrue(pager.settle(to: 4, source: 3, width: 800, velocity: nil, duration: 0.28, reduceMotion: false))
        for _ in 0..<120 {
            if case .arrived(let page) = pager.advance(by: 1.0 / 120, width: 800, source: 3, count: 6) {
                XCTAssertEqual(page, 4)
                pager.reset(to: page)
                XCTAssertNil(pager.target)
                return
            }
        }
        XCTFail("The pager did not reach its target")
    }

    func testUpgradeWithHiddenMenuBarKeepsDockUntilUserOptsIn() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(false, forKey: "OrbitPad.settings.showMenuBarIcon")
        let settings = AppSettings(defaults: defaults)
        XCTAssertFalse(settings.runInBackground)
        settings.showMenuBarIcon = true
        XCTAssertFalse(AppSettings(defaults: defaults).runInBackground)
        settings.runInBackground = true
        settings.showMenuBarIcon = false
        XCTAssertTrue(AppSettings(defaults: defaults).runInBackground)
    }

    func testSettingsRoundTripInAnIsolatedStore() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.trackpadGesture, .fourFingerPinch)
        XCTAssertEqual(settings.scrollDirection, .horizontal)
        XCTAssertEqual(settings.iconSize, .medium)
        XCTAssertTrue(settings.showFrequentApps)
        XCTAssertTrue(settings.runInBackground)
        settings.runInBackground = false
        settings.showFrequentApps = false
        settings.language = .spanish
        settings.scrollDirection = .vertical
        settings.iconSize = .large
        settings.launcherAppearance.material = .liquid
        let restored = AppSettings(defaults: defaults)
        XCTAssertEqual(restored.language, .spanish)
        XCTAssertEqual(restored.scrollDirection, .vertical)
        XCTAssertEqual(restored.iconSize, .large)
        XCTAssertFalse(restored.showFrequentApps)
        XCTAssertFalse(restored.runInBackground)
        restored.showFrequentApps = true
        XCTAssertTrue(AppSettings(defaults: defaults).showFrequentApps)
        XCTAssertEqual(restored.launcherAppearance.material, .liquid)
    }
}
