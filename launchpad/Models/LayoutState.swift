//
//  LayoutState.swift
//  OrbitPad
//
//  Top-level persisted layout. Versioned so future migrations can detect the
//  on-disk schema.
//

import Foundation

struct LayoutState: Codable, Equatable {
    var version: Int
    var pages: [Page]
    var hiddenBundleIdentifiers: Set<String>
    var lastSelectedPage: Int
    // Absent in older layouts. Explicit ejections must survive rescans and restarts.
    var ungroupedAppIDs: Set<String>?

    // Missing only in layouts saved before linked system apps were regrouped.
    var didRepairSafariPlacement: Bool?

    // Shortcuts reference the existing apps without taking up grid slots.
    var pinnedAppIDs: [String]?

    static let currentVersion = 1

    static var empty: LayoutState {
        LayoutState(version: currentVersion,
                    pages: [Page()],
                    hiddenBundleIdentifiers: [],
                    lastSelectedPage: 0, didRepairSafariPlacement: true)
    }
}
