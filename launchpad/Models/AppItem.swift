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
    /// Includes public entry points for apps installed in the system Cryptex.
    var isSystemApp: Bool
    /// An app on unavailable storage retains its slot until its directory returns.
    var isHidden: Bool
    /// Last confirmed metadata change, independent of the grid order.
    var lastSeenAt: Date
    /// Finder date added, falling back to creation date on other filesystems.
    var installedAt: Date?
    /// Version the cached artwork independently of the install date and grid order.
    var bundleModifiedAt: Date?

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

    static let launcherID = Bundle.main.bundleIdentifier ?? "com.iashes.launchpad"
    var isLauncher: Bool { id == Self.launcherID }

    // Keep grid controls, confirmation and the final catalog check in sync.
    var canMoveToTrash: Bool { !isSystemApp && !isHidden && !isLauncher }

    static let safariID = "com.apple.Safari"

    static func isSystemBundle(_ url: URL, identifier: String?, resolved: URL) -> Bool {
        url.path.hasPrefix("/System/") || resolved.path.hasPrefix("/System/")
            || (identifier == safariID && url.path == "/Applications/Safari.app")
    }

    /// Whether the bundle still exists on disk at the recorded URL.
    var isMissing: Bool {
        !FileManager.default.fileExists(atPath: bundleURL.path)
    }
}
