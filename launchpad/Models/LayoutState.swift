//
//  LayoutState.swift
//  OrbitPad
//
//  Top-level persisted layout. Versioned so future migrations can detect the
//  on-disk schema.
//

import Foundation

struct LayoutState: Codable {
    var version: Int
    var pages: [Page]
    var hiddenBundleIdentifiers: Set<String>
    var lastSelectedPage: Int

    static let currentVersion = 1

    static var empty: LayoutState {
        LayoutState(version: currentVersion,
                    pages: [Page()],
                    hiddenBundleIdentifiers: [],
                    lastSelectedPage: 0)
    }
}
