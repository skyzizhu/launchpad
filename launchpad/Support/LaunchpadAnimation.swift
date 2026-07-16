//
//  LaunchpadAnimation.swift
//  OrbitPad
//
//  Shared animation parameters for the Launchpad-style presentation.
//

import AppKit
import SwiftUI

enum LaunchpadOverlayPhase: Equatable {
    case preparing
    case open
    case closing
    case launching
}

enum LaunchpadIconLaunchPhase: Equatable {
    case idle
    case pressing
    case released
    case fading

    var isActive: Bool {
        self != .idle
    }

    var hidesSecondaryChrome: Bool {
        switch self {
        case .idle, .pressing:
            return false
        case .released, .fading:
            return true
        }
    }
}

enum LaunchpadMode: Equatable {
    case home
    case openingFolder(UUID)
    case folder(UUID)
    case closingFolder(UUID)
    case switchingFolder(from: UUID, to: UUID)
}

enum FolderHeroCoordinateSpace {
    static let name = "OrbitPadFolderHeroCoordinateSpace"
}

struct FolderHeroFramePreferenceKey: PreferenceKey {
    static var defaultValue: [UUID: CGRect] = [:]

    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

enum LaunchpadAnimation {
    static let openDuration: TimeInterval = 0.32
    static let closeDuration: TimeInterval = 0.30
    static let reducedMotionDuration: TimeInterval = 0.14

    static let windowContentPresentedScale: CGFloat = 1.0
    static let windowContentHiddenScale: CGFloat = 1.08

    static let chromeDelay: TimeInterval = 0.055
    static let launchPressDuration: TimeInterval = 0.08
    static let launchFadeDuration: TimeInterval = 0.18
    static let launchDismissDelay: TimeInterval = 0.09

    static var coreTimingFunction: CAMediaTimingFunction {
        CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.4, 1.0)
    }

    static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    static func iconDelay(index: Int) -> TimeInterval {
        0
    }

    static var openAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: reducedMotionDuration)
            : .timingCurve(0.2, 0.8, 0.4, 1.0, duration: openDuration)
    }

    static var closeAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: reducedMotionDuration)
            : .timingCurve(0.2, 0.8, 0.4, 1.0, duration: closeDuration)
    }

    static var iconEntryAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: reducedMotionDuration)
            : .timingCurve(0.2, 0.8, 0.4, 1.0, duration: openDuration)
    }

    static var launchPressAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.08)
            : .timingCurve(0.25, 0.85, 0.25, 1.0, duration: launchPressDuration)
    }

    static var launchFadeAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.12)
            : .easeOut(duration: launchFadeDuration)
    }
}

enum FolderModeAnimation {
    static let openTotalDuration: TimeInterval = LaunchpadAnimation.reduceMotion ? 0.12 : 0.45
    static let closeTotalDuration: TimeInterval = LaunchpadAnimation.reduceMotion ? 0.12 : 0.43
    static let previewFadeDelay: TimeInterval = 0
    static let contentRevealDelay: TimeInterval = LaunchpadAnimation.reduceMotion ? 0 : 0.015
    static let titleRevealDelay: TimeInterval = LaunchpadAnimation.reduceMotion ? 0 : 0.035
    static let closePreviewRevealDelay: TimeInterval = LaunchpadAnimation.reduceMotion ? 0 : 0.035
    static let closeContentLead: TimeInterval = LaunchpadAnimation.reduceMotion ? 0 : 0.06
    static let folderLaunchDelay: TimeInterval = LaunchpadAnimation.reduceMotion ? 0.06 : 0.075

    static var homeExit: Animation {
        LaunchpadAnimation.reduceMotion
            ? .easeOut(duration: 0.12)
            : .timingCurve(0.20, 0.80, 0.24, 1.00, duration: 0.20)
    }

    static var homeRestore: Animation {
        LaunchpadAnimation.reduceMotion
            ? .easeOut(duration: 0.12)
            : .timingCurve(0.20, 0.80, 0.24, 1.00, duration: 0.22)
    }

    static var heroOpen: Animation {
        LaunchpadAnimation.reduceMotion
            ? .easeOut(duration: openTotalDuration)
            : .timingCurve(0.20, 0.82, 0.22, 1.00, duration: openTotalDuration)
    }

    static var heroClose: Animation {
        LaunchpadAnimation.reduceMotion
            ? .easeOut(duration: closeTotalDuration)
            : .timingCurve(
                0.22,
                0.76,
                0.24,
                1.00,
                duration: closeTotalDuration - closeContentLead
            )
    }

    /// The app grid finishes at the same instant as the expanding shell. This
    /// avoids the grid looking complete while the folder is still growing.
    static var contentOpen: Animation {
        LaunchpadAnimation.reduceMotion
            ? .easeOut(duration: openTotalDuration)
            : .timingCurve(
                0.20,
                0.82,
                0.24,
                1.00,
                duration: openTotalDuration - contentRevealDelay
            )
    }

    static var detailsOpen: Animation {
        LaunchpadAnimation.reduceMotion
            ? .easeOut(duration: 0.12)
            : .timingCurve(
                0.20,
                0.82,
                0.22,
                1.00,
                duration: openTotalDuration - titleRevealDelay
            )
    }

    static var detailsClose: Animation {
        LaunchpadAnimation.reduceMotion
            ? .easeOut(duration: 0.10)
            : .timingCurve(0.22, 0.76, 0.24, 1.00, duration: 0.10)
    }

    static var previewFadeOut: Animation {
        LaunchpadAnimation.reduceMotion
            ? .easeOut(duration: 0.08)
            : .easeOut(duration: 0.12)
    }

    static var previewFadeIn: Animation {
        LaunchpadAnimation.reduceMotion
            ? .easeOut(duration: 0.08)
            : .easeOut(duration: 0.10)
    }

}

enum LaunchpadBackdrop {
    static let baseVeilAlpha: CGFloat = 0.26
    static let trashOverlayAlpha: CGFloat = 0.28

    static func menuBarVeilAlpha(extraOverlayAlpha: CGFloat = 0) -> CGFloat {
        1 - (1 - baseVeilAlpha) * (1 - extraOverlayAlpha)
    }
}
