//
//  ScreenshotBlurService.swift
//  OrbitPad
//
//  Desktop backdrop. macOS 14+ deprecates CGWindowListCreateImage in favor of
//  ScreenCaptureKit, which requires a permission prompt that hurts the "instant
//  open" feel. The panel instead loads the desktop wallpaper when permitted,
//  falling back to an appearance-aware bundled image before applying the same
//  Core Image blur pipeline.
//

import AppKit
import Foundation

enum ScreenshotBlurService {
    /// Kept as a placeholder so callers can later swap in ScreenCaptureKit
    /// behind a setting without touching signatures.
    static func captureBlurred(screen: NSScreen) -> NSImage? { nil }
}
