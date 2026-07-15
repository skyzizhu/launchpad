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
