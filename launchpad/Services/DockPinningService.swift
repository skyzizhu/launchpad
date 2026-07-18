//
//  DockPinningService.swift
//  OrbitPad
//
//  Keeps OrbitPad as a static Dock launcher while the application itself runs
//  as a UIElement. The Dock has no public API for adding persistent tiles, so
//  this service isolates the undocumented integration behind one boundary.
//

import AppKit
import Darwin
import Foundation

@MainActor
final class DockPinningService {
    enum Result: Equatable {
        case previouslyConfigured
        case skippedForTesting
        case alreadyPinned
        case pinned
        case failed(String)
    }

    static let shared = DockPinningService()

    private static let dockDomain = "com.apple.dock"
    private static let persistentAppsKey = "persistent-apps"
    private static let configuredPathKey = "OrbitPad.dockPinning.configuredPath.v1"
    private static let hiServicesPath =
        "/System/Library/Frameworks/ApplicationServices.framework/Frameworks/HIServices.framework/HIServices"

    private init() {}

    /// Pins the current bundle once. A matching stored path means the user has
    /// already made a choice, including deliberately removing the Dock tile.
    func ensureCurrentApplicationIsPinned() -> Result {
        let environment = ProcessInfo.processInfo.environment
        if environment["XCTestConfigurationFilePath"] != nil ||
            environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
            return .skippedForTesting
        }

        let bundleURL = Bundle.main.bundleURL.standardizedFileURL
        guard bundleURL.pathExtension.lowercased() == "app" else {
            return .failed("The running bundle is not an application bundle.")
        }

        let defaults = UserDefaults.standard
        let currentPath = bundleURL.path
        let previouslyConfiguredPath = defaults.string(forKey: Self.configuredPathKey)

        if previouslyConfiguredPath == currentPath {
            return .previouslyConfigured
        }

        var domain = defaults.persistentDomain(forName: Self.dockDomain) ?? [:]
        let persistentApps = domain[Self.persistentAppsKey] as? [[String: Any]] ?? []

        if Self.containsApplication(at: bundleURL, in: persistentApps) {
            defaults.set(currentPath, forKey: Self.configuredPathKey)
            return .alreadyPinned
        }

        if let previouslyConfiguredPath,
           Self.replaceApplication(
               atPath: previouslyConfiguredPath,
               with: bundleURL,
               in: &domain
           ) {
            defaults.setPersistentDomain(domain, forName: Self.dockDomain)
            Self.restartDock()
            defaults.set(currentPath, forKey: Self.configuredPathKey)
            return .pinned
        }

        let result = Self.addApplicationToDock(bundleURL)
        if result == 0 {
            defaults.set(currentPath, forKey: Self.configuredPathKey)
            return .pinned
        }

        // Keep a compatibility fallback for a future system that removes the
        // internal live-add entry point while retaining the Dock plist format.
        domain = defaults.persistentDomain(forName: Self.dockDomain) ?? domain
        var updatedApps = domain[Self.persistentAppsKey] as? [[String: Any]] ?? []
        updatedApps.append(Self.makeDockTile(for: bundleURL))
        domain[Self.persistentAppsKey] = updatedApps
        defaults.setPersistentDomain(domain, forName: Self.dockDomain)
        Self.restartDock()

        let verifiedDomain = defaults.persistentDomain(forName: Self.dockDomain) ?? [:]
        let verifiedApps = verifiedDomain[Self.persistentAppsKey] as? [[String: Any]] ?? []
        guard Self.containsApplication(at: bundleURL, in: verifiedApps) else {
            return .failed("Unable to add OrbitPad to the Dock (status \(result)).")
        }

        defaults.set(currentPath, forKey: Self.configuredPathKey)
        return .pinned
    }

    static func containsApplication(
        at bundleURL: URL,
        in persistentApps: [[String: Any]]
    ) -> Bool {
        let expectedPath = bundleURL.standardizedFileURL.path
        return persistentApps.contains { item in
            guard let itemURL = applicationURL(from: item) else { return false }
            return itemURL.standardizedFileURL.path == expectedPath
        }
    }

    static func makeDockTile(for bundleURL: URL) -> [String: Any] {
        [
            "tile-data": [
                "file-data": [
                    "_CFURLString": bundleURL.standardizedFileURL.absoluteString,
                    "_CFURLStringType": 15
                ]
            ],
            "tile-type": "file-tile"
        ]
    }

    private static func replaceApplication(
        atPath oldPath: String,
        with bundleURL: URL,
        in domain: inout [String: Any]
    ) -> Bool {
        guard var persistentApps = domain[persistentAppsKey] as? [[String: Any]] else {
            return false
        }

        let expectedOldPath = URL(fileURLWithPath: oldPath).standardizedFileURL.path
        guard let index = persistentApps.firstIndex(where: { item in
            applicationURL(from: item)?.standardizedFileURL.path == expectedOldPath
        }) else {
            return false
        }

        persistentApps[index] = makeDockTile(for: bundleURL)
        domain[persistentAppsKey] = persistentApps
        return true
    }

    private static func applicationURL(from item: [String: Any]) -> URL? {
        guard let tileData = item["tile-data"] as? [String: Any],
              let fileData = tileData["file-data"] as? [String: Any],
              let value = fileData["_CFURLString"] as? String else {
            return nil
        }

        let representation = fileData["_CFURLStringType"] as? Int
        if representation == 15, let url = URL(string: value), url.isFileURL {
            return url
        }
        return URL(fileURLWithPath: value)
    }

    private static func addApplicationToDock(_ bundleURL: URL) -> Int32 {
        guard let handle = dlopen(hiServicesPath, RTLD_LAZY) else { return -1 }
        defer { dlclose(handle) }
        guard let symbol = dlsym(handle, "CoreDockAddFileToDock") else { return -2 }

        typealias AddFileToDock = @convention(c) (Unmanaged<CFURL>, Int32) -> Int32
        let function = unsafeBitCast(symbol, to: AddFileToDock.self)
        return function(Unmanaged.passUnretained(bundleURL as CFURL), 0)
    }

    private static func restartDock() {
        let dockApplications = NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.apple.dock"
        )
        for application in dockApplications {
            Darwin.kill(application.processIdentifier, SIGTERM)
        }
    }
}
