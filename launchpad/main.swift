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
    // The persistent Dock tile is a launcher; the long-running process stays
    // a UIElement so macOS does not draw a running indicator below that tile.
    app.setActivationPolicy(.accessory)
    app.run()
}

MainActor.assumeIsolated {
    runOrbitPad()
}
