//
//  LaunchpadAnimation.swift
//  OrbitPad
//
//  Shared animation parameters for the Launchpad-style presentation.
//

import AppKit
import SwiftUI

enum LaunchpadIconLaunchPhase: Equatable {
    case idle
    case pressing
    case released
}

enum LaunchpadAnimation {
    static let reducedMotionDuration: TimeInterval = 0.14
    static let launchPressDuration: TimeInterval = 0.08

    static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    static let hiddenScale: CGFloat = 1.08
    static var presentationTiming: CAMediaTimingFunction {
        CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.4, 1)
    }

    static func presentationAnimation(duration: TimeInterval, reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: duration) : .timingCurve(0.2, 0.8, 0.4, 1, duration: duration)
    }

    static func presentationDuration(showing: Bool, reduceMotion: Bool) -> TimeInterval {
        reduceMotion ? reducedMotionDuration : (showing ? 0.32 : 0.30)
    }

    static var pageIndicatorAnimation: Animation {
        reduceMotion ? .easeOut(duration: reducedMotionDuration) : .smooth(duration: 0.24)
    }

    static var launchPressAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.08)
            : .timingCurve(0.25, 0.85, 0.25, 1.0, duration: launchPressDuration)
    }
}

/// The gesture decides whether to commit from the raw finger distance. Only
/// the rendered opacity and zoom follow this critically damped response.
struct PinchPresentation {
    private(set) var visibility: Double
    private(set) var target: Double
    private(set) var isTracking = true
    private var velocity = 0.0
    let reduceMotion: Bool

    init(visible: Bool, reduceMotion: Bool) {
        visibility = visible ? 1 : 0
        target = visibility
        self.reduceMotion = reduceMotion
    }

    var needsFrame: Bool { visibility != target }
    var scale: CGFloat { reduceMotion ? 1 : 1 + (1 - visibility) * (LaunchpadAnimation.hiddenScale - 1) }

    mutating func follow(_ amount: Double) {
        target = min(1, max(0, amount))
        if !needsFrame { velocity = 0 }
    }

    mutating func settle(visible: Bool) {
        isTracking = false
        follow(visible ? 1 : 0)
    }

    mutating func advance(by interval: TimeInterval) {
        guard needsFrame, interval > 0 else { return }
        // Integrate in seconds, bounding the catch-up after a blocked frame.
        let dt = min(interval, 1.0 / 30)
        let rate = isTracking ? 68.0 : (reduceMotion ? 58.0 : 38.0)
        let distance = target - visibility
        // Retain momentum on lift, but never coast away from a reversal or
        // overshoot the destination when the finger stops abruptly.
        let speed = min(rate, max(0, velocity / distance))
        let decay = exp(-rate * dt)
        let remaining = distance * (1 + (rate - speed) * dt) * decay
        if abs(remaining) < 0.001 {
            visibility = target
            velocity = 0
        } else {
            visibility = target - remaining
            velocity = distance * (speed + rate * (rate - speed) * dt) * decay
        }
    }
}

enum FolderModeAnimation {
    static var folderLaunchDelay: TimeInterval { LaunchpadAnimation.reduceMotion ? 0.06 : 0.075 }

    // The shell covers two thirds of its travel in the first 80 ms.
    // Give the home icons their own clock, independent of that fast start.
    static let homeFadeOut: TimeInterval = 0.30
    static let homeFadeIn: TimeInterval = 0.26
    static let homeCurve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.32, y: 0.04),
                                            endControlPoint: UnitPoint(x: 0.38, y: 1))

    static func homeFade(opening: Bool) -> Animation {
        return .timingCurve(homeCurve, duration: opening ? homeFadeOut : homeFadeIn)
    }

    static func transition(opening: Bool, reduceMotion: Bool) -> Animation {
        if reduceMotion { return .easeOut(duration: 0.12) }
        // Classic Launchpad accelerates away from the icon and settles
        // gently. Give collapse a softer start without a separate lead-in.
        return opening
            ? .timingCurve(0.20, 0.82, 0.22, 1.00, duration: 0.40)
            : .timingCurve(0.24, 0.60, 0.28, 1.00, duration: 0.36)
    }
}
