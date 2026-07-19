//
//  OrbitPadAppIntent.swift
//  OrbitPad
//
//  Minimal public App Intent so Xcode's metadata extractor has an intentional
//  AppIntents dependency instead of emitting a skipped-extraction warning.
//

import AppIntents
import Foundation

@available(macOS 15.0, *)
struct OpenOrbitPadIntent: AppIntent {
    static var title: LocalizedStringResource = "Open LaunchSpace"
    static var description = IntentDescription("Shows the LaunchSpace application launcher.")

    @MainActor
    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .orbitPadOpenPanel, object: nil)
        return .result()
    }
}
