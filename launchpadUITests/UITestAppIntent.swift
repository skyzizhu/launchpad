//
//  UITestAppIntent.swift
//  launchpadUITests
//
//  Keeps Xcode's AppIntents metadata extraction quiet for the UI test bundle.
//

import AppIntents

@available(macOS 15.0, *)
struct OrbitPadUITestIntent: AppIntent {
    static var title: LocalizedStringResource = "LaunchSpace UI Test Intent"

    func perform() async throws -> some IntentResult {
        .result()
    }
}
