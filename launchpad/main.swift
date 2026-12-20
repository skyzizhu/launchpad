//
//  main.swift
//  OrbitPad
//
//  Manual NSApplication bootstrap. We removed the main storyboard, and
//  `@main`/NSApplicationMain only attach the delegate via storyboard wiring —
//  so we wire it ourselves here and run the event loop explicitly.
//

import AppKit

@MainActor
private func runOrbitPad() {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    // Launch Services must not activate us before sending a Dock reopen.
    // AppDelegate enables UI creation and applies the user's Dock preference.
    app.run()
}

MainActor.assumeIsolated {
    runOrbitPad()
}
