//
//  AppItem.swift
//  OrbitPad
//
//  An installed .app's persisted identity. Icon is loaded on demand and not
//  serialized; we resolve it from bundleURL each session.
//

import Foundation

struct AppItem: Codable, Identifiable, Hashable {
    /// Stable id derived from bundle identifier so reordering survives rescans.
    let id: String
    var bundleIdentifier: String
    var displayName: String
    /// Optional extra aliases used by search (English / pinyin hints, etc.).
    var aliases: [String]
    /// Absolute URL of the .app bundle. May go stale if the app moves.
    var bundleURL: URL
    /// true when the app lives under /System (we never allow trash from there).
    var isSystemApp: Bool
    /// Hidden apps are kept in the catalog but never shown in the grid.
    var isHidden: Bool
    /// Timestamp of the last scan that confirmed the app still exists.
    var lastSeenAt: Date

    init(bundleIdentifier: String,
         displayName: String,
         aliases: [String] = [],
         bundleURL: URL,
         isSystemApp: Bool,
         isHidden: Bool = false,
         lastSeenAt: Date = .init()) {
        // Prefer bundle id as the stable key; fall back to the path for apps
        // that ship without one (rare, but some internal tools do).
        self.id = bundleIdentifier.isEmpty
            ? "path:\(bundleURL.path)"
            : bundleIdentifier
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName
        self.aliases = aliases
        self.bundleURL = bundleURL
        self.isSystemApp = isSystemApp
        self.isHidden = isHidden
        self.lastSeenAt = lastSeenAt
    }

    /// Whether the bundle still exists on disk at the recorded URL.
    var isMissing: Bool {
        !FileManager.default.fileExists(atPath: bundleURL.path)
    }
}
