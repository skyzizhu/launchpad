import XCTest
@testable import OrbitPad

final class PagingMotionTests: XCTestCase {
    func testPreviewWindowCoversMotionAndNeverDuplicatesTheInteractivePage() {
        for count in [0, 1, 2, 8, 100] {
            for source in [0, count / 2, max(0, count - 1)] {
                for center in -1...count {
                    let previews = PagingMotion.previews(around: center, source: source, count: count)
                    let expected = (0..<count).filter {
                        $0 != source && abs($0 - min(count - 1, max(0, center))) <= 1
                    }
                    XCTAssertEqual(previews.map(\.index), expected)
                    XCTAssertEqual(Set(previews.map(\.id)).count, previews.count)
                    XCTAssertLessThanOrEqual(previews.count, 3)
                }
            }
        }
    }

    func testSuccessiveFlicksRecycleOnlyThePreviewLeavingTheScreen() {
        let sequence = [2, 3, 4, 5, 4, 3, 2]
        var previous = [Int: Int]()
        for center in sequence {
            let slots = PagingMotion.previews(around: center, source: 0, count: 8)
            let current = Dictionary(uniqueKeysWithValues: slots.map { ($0.index, $0.id) })
            if !previous.isEmpty {
                XCTAssertEqual(current.filter { previous[$0.key] == $0.value }.count, 2)
                XCTAssertEqual(Set(previous.values), Set(current.values))
            }
            previous = current
        }
    }

    @MainActor
    func testCachedRenditionsCoverRetinaIconsAtEveryPreference() {
        for size in [CGSize(width: 900, height: 500), CGSize(width: 1440, height: 775),
                     CGSize(width: 2000, height: 1200)] {
            for preset in LauncherIconSize.allCases {
                let points = GridGeometry.resolve(forPanel: size, iconSize: preset).iconSize
                let pixels = IconCache.pixelSize(for: points)
                XCTAssertGreaterThanOrEqual(CGFloat(pixels), 2 * points)
                XCTAssertLessThanOrEqual(pixels, 256)
            }
        }
    }

    func testReverseAfterHalfwayUsesLastMovementInBothDirections() {
        for sign: CGFloat in [-1, 1] {
            var motion = PagingMotion(page: 2)
            motion.track(distance: 580 * sign, width: 1000, count: 5)
            motion.track(distance: 390 * sign, width: 1000, count: 5)
            XCTAssertEqual(motion.position, 2 - 0.39 * sign, accuracy: 0.0001)
            XCTAssertEqual(motion.destination(distance: 390 * sign, speed: -780 * sign, width: 1000, count: 5), 2)
            motion.track(distance: -330 * sign, width: 1000, count: 5)
            XCTAssertEqual(motion.destination(distance: -330 * sign, speed: -780 * sign, width: 1000, count: 5),
                           2 + Int(sign))
        }
    }

    func testSlowReturnAcrossMidpointDoesNotReuseOutwardDistance() {
        var motion = PagingMotion(page: 1)
        motion.track(distance: -530, width: 1000, count: 4)
        motion.track(distance: -460, width: 1000, count: 4)
        XCTAssertEqual(motion.destination(distance: -460, speed: 0, width: 1000, count: 4), 1)
    }

    func testInterruptingSnapContinuesFromLastRenderedPosition() {
        for hz in [60, 120] {
            var motion = PagingMotion(page: 1)
            motion.settle(to: 2, releaseVelocity: 1.8)
            for _ in 0..<(hz / 15) {
                XCTAssertFalse(motion.advance(by: 1 / Double(hz), width: 1200))
            }
            let rendered = motion.position
            XCTAssertGreaterThan(rendered, 1)
            XCTAssertLessThan(rendered, 2)
            motion.track(distance: 12, width: 1200, count: 5)
            XCTAssertEqual(motion.position, rendered - 0.01, accuracy: 0.00001)
            XCTAssertNil(motion.target)
            XCTAssertFalse(motion.advance(by: 0.1, width: 1200))
            XCTAssertEqual(motion.position, rendered - 0.01, accuracy: 0.00001)
            motion.track(distance: 120, width: 1200, count: 5)
            XCTAssertEqual(motion.destination(distance: 120, speed: 1100, width: 1200, count: 5), 1)
        }
    }

    func testRepeatedFlicksAdvancePendingDestinationWithoutTeleporting() {
        var motion = PagingMotion()
        for page in 1...3 {
            let before = motion.position
            motion.track(distance: -120, width: 1000, count: 4)
            XCTAssertEqual(motion.position, before + 0.12, accuracy: 0.0001)
            let target = motion.destination(distance: -120, speed: -1400, width: 1000, count: 4)
            XCTAssertEqual(target, page)
            motion.settle(to: target, releaseVelocity: 1.4)
            XCTAssertFalse(motion.advance(by: 0.05, width: 1000))
        }
        let start = motion.position
        motion.track(distance: 38, width: 1000, count: 4)
        XCTAssertEqual(motion.position, start - 0.038, accuracy: 0.0001)
        XCTAssertEqual(motion.destination(distance: 0, speed: 0, width: 1000, count: 4), 3)
    }

    func testSpringIsFrameRateIndependentAndSettlesExactly() {
        var samples = [CGFloat]()
        for rate in [60, 90, 120] {
            var motion = PagingMotion()
            motion.settle(to: 1, releaseVelocity: 50)
            for frame in 1...rate {
                let last = motion.position
                let done = motion.advance(by: 1 / Double(rate), width: 1600)
                XCTAssertGreaterThanOrEqual(motion.position, last)
                XCTAssertLessThanOrEqual(motion.position, 1)
                if frame == rate / 10 { samples.append(motion.position) }
                if done { break }
            }
            XCTAssertEqual(motion.position, 1)
            XCTAssertNil(motion.target)
            XCTAssertEqual(motion.velocity, 0)
        }
        XCTAssertEqual(samples.count, 3)
        for sample in samples { XCTAssertEqual(sample, samples[0], accuracy: 0.001) }
    }

    func testFolderOnlyScrollsWhenItsContentsOverflow() {
        let desktop = FolderPanelMetrics(size: CGSize(width: 1440, height: 775), itemCount: 31)
        let compact = FolderPanelMetrics(size: CGSize(width: 720, height: 420), itemCount: 36)
        XCTAssertFalse(desktop.requiresScrolling)
        XCTAssertTrue(compact.requiresScrolling)
    }
}
