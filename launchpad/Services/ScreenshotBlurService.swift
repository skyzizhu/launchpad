//
//  ScreenshotBlurService.swift
//  OrbitPad
//
//  Desktop backdrop. macOS 14+ deprecates CGWindowListCreateImage in favor of
//  ScreenCaptureKit, which requires a permission prompt that hurts the "instant
//  open" feel. Instead we rely on a strong NSVisualEffectView material plus a
//  dark veil: visually close to the classic Monterey Launchpad, zero prompts,
//  zero async, robust on every screen.
//

import AppKit
import Foundation

enum ScreenshotBlurService {
    /// Returns nil here; the panel mounts its own NSVisualEffectView directly
    /// (see BlurredBackgroundView). Kept as a placeholder so callers can later
    /// swap in ScreenCaptureKit behind a setting without touching signatures.
    static func captureBlurred(screen: NSScreen) -> NSImage? { nil }
}
