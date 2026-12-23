import AppKit
import Security
import XCTest
@testable import OrbitPad

@MainActor
final class DMGIntegrationTests: XCTestCase {
    func testHostCanRequestFinderAutomationForItsEmbeddedHelper() throws {
        // TCC uses the responsible app's signature, even for events sent by XPC.
        let task = try XCTUnwrap(SecTaskCreateFromSelf(nil))
        let key = "com.apple.security.automation.apple-events" as CFString
        XCTAssertEqual(SecTaskCopyValueForEntitlement(task, key, nil) as? Bool, true)
        let helperURL = Bundle.main.bundleURL.appending(path: "Contents/XPCServices/DockBadgeReader.xpc")
        let helper = try XCTUnwrap(Bundle(url: helperURL))
        for bundle in [Bundle.main, helper] {
            let reason = try XCTUnwrap(bundle.object(forInfoDictionaryKey: "NSAppleEventsUsageDescription") as? String)
            XCTAssertFalse(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func contacts(_ count: Int, radius: Float) -> [TrackpadTouchSample] {
        (0..<count).map { index in
            let angle = Float(index) * 2 * .pi / Float(count)
            return TrackpadTouchSample(id: Int32(index), x: 0.5 + radius * cos(angle),
                                       y: 0.5 + radius * sin(angle))
        }
    }

    func testAllPinchPresetsFollowAndReverseBeforeLift() throws {
        for preset in TrackpadGesturePreset.allCases where preset != .disabled {
            for direction in [TrackpadGestureAction.show, .hide] {
                var recognizer = TrackpadGestureRecognizer()
                let sign: Float = direction == .show ? -1 : 1
                func frame(_ delta: Float, _ time: Double, lift: Bool = false) -> PinchMotion? {
                    let samples = lift ? [] : contacts(preset.fingerCount, radius: 0.2 * (1 + sign * delta))
                    _ = recognizer.consume(samples: samples, timestamp: time, preset: preset)
                    return recognizer.motion
                }
                XCTAssertNil(frame(0, 1))
                XCTAssertNil(frame(0.025, 1.01))
                let middle = try XCTUnwrap(frame(0.15, 1.1))
                XCTAssertEqual(middle.direction, direction)
                XCTAssertTrue((0.4...0.6).contains(middle.visibility))
                XCTAssertTrue(try XCTUnwrap(frame(0.32, 1.2)).commits)
                XCTAssertFalse(try XCTUnwrap(frame(0.1, 1.3)).commits)
                let release = try XCTUnwrap(frame(0, 1.4, lift: true))
                XCTAssertTrue(release.finished)
                XCTAssertFalse(release.commits)
                XCTAssertNil(frame(0, 1.5, lift: true))
            }
        }
    }

    func testQuickReleaseSurvivesFrameCoalescingAndDeviceChange() throws {
        var router = TrackpadFrameRouter()
        router.configure(.threeFingerPinch, devices: [1, 2])
        _ = router.consume(device: 1, samples: contacts(3, radius: 0.2), timestamp: 1)
        let generation = try XCTUnwrap(router.scheduleDelivery())
        _ = router.consume(device: 1, samples: contacts(3, radius: 0.13), timestamp: 1.02)
        XCTAssertNil(router.scheduleDelivery())
        _ = router.consume(device: 2, samples: contacts(3, radius: 0.1), timestamp: 1.03)
        _ = router.consume(device: 2, samples: contacts(3, radius: 0.2), timestamp: 1.04)
        _ = router.consume(device: 1, samples: contacts(2, radius: 0.13), timestamp: 1.05)
        let final = try XCTUnwrap(router.takeDelivery(generation: generation)?.motion)
        XCTAssertEqual(final.direction, .show)
        XCTAssertTrue(final.finished && final.commits)
        XCTAssertNil(router.scheduleDelivery())
        router.configure(.disabled, devices: [])
        XCTAssertNil(router.takeDelivery(generation: generation))
    }

    func testHotCornersIncludeOuterPixelOnDisplaysWithNegativeOrigins() {
        let screen = CGRect(x: -1440, y: -300, width: 1440, height: 900)
        for (corner, x, y) in [(LauncherCorner.topLeft, -1440, 600), (.topRight, 0, 600),
                                (.bottomLeft, -1440, -300), (.bottomRight, 0, -300)] {
            XCTAssertTrue(corner.contains(CGPoint(x: x, y: y), in: screen, distance: 3))
            XCTAssertFalse(corner.contains(CGPoint(x: -720, y: 100), in: screen, distance: 3))
            XCTAssertFalse(corner.contains(CGPoint(x: 1, y: y), in: screen, distance: 3))
            XCTAssertFalse(LauncherCorner.disabled.contains(CGPoint(x: x, y: y), in: screen, distance: 3))
        }
    }

    func testHotCornerRequiresFreshEntryAfterPresentationAndScreenRefresh() {
        let frame = CGRect(x: -1440, y: 0, width: 1440, height: 900)
        let inside = CGPoint(x: -1439, y: 899)
        var visit = HotCornerVisit()
        XCTAssertEqual(visit.candidate(.topLeft, at: inside, screens: [frame]), frame)
        visit.synchronize(.topLeft, at: inside, screens: [frame])
        XCTAssertNil(visit.candidate(.topLeft, at: CGPoint(x: -1438, y: 898), screens: [frame]))
        visit.synchronize(.topLeft, at: CGPoint(x: -1430, y: 890), screens: [frame])
        XCTAssertNil(visit.candidate(.topLeft, at: inside, screens: [frame]))
        XCTAssertNil(visit.candidate(.topLeft, at: CGPoint(x: -1400, y: 850), screens: [frame]))
        XCTAssertEqual(visit.candidate(.topLeft, at: inside, screens: [frame]), frame)
    }

    func testOptionalFeaturesAndGestureSettingsRoundTrip() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.hotCorner, .disabled)
        XCTAssertFalse(settings.showDockBadges)
        settings.hotCorner = .bottomRight
        settings.showDockBadges = true
        defaults.set("threeFingerPinch", forKey: "OrbitPad.settings.trackpadGesture")
        let restored = AppSettings(defaults: defaults)
        XCTAssertEqual(restored.trackpadGesture, .threeFingerPinch)
        XCTAssertEqual(restored.hotCorner, .bottomRight)
        XCTAssertTrue(restored.showDockBadges)
    }

    func testBadgeLabelsNeverForwardStatusText() {
        XCTAssertNil(DockBadgeValue.label("0"))
        XCTAssertNil(DockBadgeValue.label(" "))
        XCTAssertEqual(DockBadgeValue.label("42"), "42")
        XCTAssertEqual(DockBadgeValue.label("1234"), "999+")
        XCTAssertEqual(DockBadgeValue.label("Some status message"), "•")
    }

    func testDockPollingRecoversFromTimeoutsAndStopsOnPermissionLoss() {
        var polling = DockBadgePolling()
        XCTAssertEqual(polling.nextDelay(after: .unavailable), .seconds(1))
        XCTAssertEqual(polling.nextDelay(after: .ready), .seconds(3))
        for delay in [1, 2, 4] {
            XCTAssertEqual(polling.nextDelay(after: .unavailable), .seconds(delay))
        }
        XCTAssertNil(polling.nextDelay(after: .unavailable))
        XCTAssertNil(polling.nextDelay(after: .permissionRequired))
        XCTAssertEqual(polling.nextDelay(after: .ready), .seconds(3))
    }

    func testEmbeddedReaderAnswersWithoutPromptOrDockContent() async throws {
        let service = DockBadgeStore()
        service.setEnabled(true)
        service.checkPermission()
        let deadline = ContinuousClock.now + .seconds(3)
        while service.badgeStatus == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(30))
        }
        let status = try XCTUnwrap(service.badgeStatus)
        XCTAssertTrue(status == .ready || status == .permissionRequired)
        XCTAssertTrue(service.badges.isEmpty)
        service.setEnabled(false)
        XCTAssertNil(service.badgeStatus)
    }

    func testPinchFramesFollowElapsedTimeAndReverseWithoutOvershoot() {
        var standard = PinchPresentation(visible: false, reduceMotion: false)
        var fast = standard
        for target in [0.48, 0.97, 0.97, 0.21, 0.08, 0.08] {
            let previous = standard.visibility
            standard.follow(target)
            fast.follow(target)
            standard.advance(by: 1.0 / 60)
            fast.advance(by: 1.0 / 120)
            fast.advance(by: 1.0 / 120)
            XCTAssertEqual(standard.visibility, fast.visibility, accuracy: 0.0001)
            XCTAssertGreaterThan(standard.visibility, min(previous, target))
            XCTAssertLessThan(standard.visibility, max(previous, target))
        }
    }

    func testPinchReleaseContinuesFromRenderedFrameAndStopsAtEitherEnd() {
        for showing in [true, false] {
            for reduced in [true, false] {
                var frame = PinchPresentation(visible: !showing, reduceMotion: reduced)
                frame.follow(showing ? 0.75 : 0.25)
                frame.advance(by: 1.0 / 60)
                let previous = frame.visibility
                frame.settle(visible: showing)
                XCTAssertEqual(frame.visibility, previous)
                XCTAssertFalse(frame.isTracking)
                for _ in 0..<16 {
                    let last = frame.visibility
                    frame.advance(by: 1.0 / 60)
                    XCTAssertTrue(showing ? frame.visibility >= last : frame.visibility <= last)
                    XCTAssertTrue((0...1).contains(frame.visibility))
                    if reduced { XCTAssertEqual(frame.scale, 1) }
                }
                XCTAssertFalse(frame.needsFrame)
                XCTAssertEqual(frame.visibility, showing ? 1 : 0)
            }
        }
    }

    func testCoalescedFlickCanReverseDuringRelease() {
        for showing in [true, false] {
            var frame = PinchPresentation(visible: !showing, reduceMotion: false)
            let start = frame.visibility
            frame.follow(showing ? 1 : 0)
            frame.settle(visible: showing)
            XCTAssertEqual(frame.visibility, start)
            frame.advance(by: 1.0 / 60)
            XCTAssertTrue((0.01...0.2).contains(abs(frame.visibility - start)))
            frame.advance(by: 1.0 / 60)
            let interrupted = frame.visibility
            frame.settle(visible: !showing)
            XCTAssertEqual(frame.visibility, interrupted)
            frame.advance(by: 1.0 / 60)
            XCTAssertLessThan(abs(frame.visibility - start), abs(interrupted - start))
            for _ in 0..<16 { frame.advance(by: 1.0 / 60) }
            XCTAssertEqual(frame.visibility, start)
            XCTAssertFalse(frame.needsFrame)
        }
    }

    func testPreviewNeverTakesFocusAndDismissResetsInput() async throws {
        let keyBefore = NSApp.keyWindow
        let panel = OrbitPadPanel(content: NSView())
        panel.resize(to: CGRect(x: -30000, y: -30000, width: 320, height: 180))
        defer { panel.orderOut(nil) }
        panel.followPinch(visibility: 0.42)
        XCTAssertTrue(panel.isTrackingPinch)
        XCTAssertTrue(panel.ignoresMouseEvents)
        XCTAssertTrue(NSApp.keyWindow === keyBefore)
        func waitForAlpha(_ target: CGFloat) async throws {
            let deadline = ContinuousClock.now + .seconds(1)
            while abs(panel.alphaValue - target) > 0.001 && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertEqual(panel.alphaValue, target, accuracy: 0.001)
        }
        XCTAssertEqual(panel.alphaValue, 0)
        try await waitForAlpha(0.42)
        panel.followPinch(visibility: 0.08)
        XCTAssertEqual(panel.alphaValue, 0.42, accuracy: 0.001)
        try await waitForAlpha(0.08)
        panel.restoreAfterPinch()
        try await waitForAlpha(1)
        XCTAssertFalse(panel.ignoresMouseEvents)
        XCTAssertFalse(panel.isPresenting)
        panel.followPinch(visibility: 0.35)
        try await waitForAlpha(0.35)
        var completed = false
        panel.dismiss { completed = true }
        let deadline = ContinuousClock.now + .seconds(2)
        while !completed && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(completed)
        XCTAssertFalse(panel.isVisible)
        XCTAssertFalse(panel.isTrackingPinch)
        XCTAssertFalse(panel.isClosing)
        XCTAssertEqual(panel.stage.layer?.transform.m11, 1)
        XCTAssertTrue(NSApp.keyWindow === keyBefore)
    }
}
