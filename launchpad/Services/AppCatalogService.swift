//
//  AppCatalogService.swift
//  OrbitPad
//
//  Scans the standard application directories and produces the canonical list
//  of installed apps. Runs off the main thread; icon resolution is deferred to
//  the cache layer.
//

import AppKit
import CoreServices
import Foundation

/// Snapshot of installed apps keyed by stable id.
struct AppCatalogSnapshot: Sendable {
    let apps: [String: AppItem]   // id -> AppItem
    let ordered: [AppItem]
    let orderedFolders: [CatalogFolder]
}

/// A real Finder/Application-folder grouping discovered on disk.
struct CatalogFolder: Sendable {
    let id: UUID
    let name: String
    let sourceURL: URL
    let children: [AppItem]
}

private struct DirectoryScanResult: Sendable {
    let priority: Int
    var directApps: [AppItem] = []
    var folders: [CatalogFolder] = []
}

private struct ApplicationScanRoot: Sendable {
    let url: URL
    let priority: Int
    let groupsTopLevelFolders: Bool
}

actor AppCatalogService {
    private let overriddenSearchRoots: [URL]?

    init(searchRoots: [URL]? = nil) {
        overriddenSearchRoots = searchRoots
    }

    /// Scan all roots and return a deduplicated, name-sorted snapshot.
    func scan() async -> AppCatalogSnapshot {
        var seenResolvedPaths = Set<String>()
        var byId = [String: AppItem]()
        var orderedFolders = [CatalogFolder]()
        let roots = overriddenSearchRoots.map(Self.makeScanRoots) ?? Self.applicationScanRoots()
        var results = [DirectoryScanResult]()

        await withTaskGroup(of: DirectoryScanResult.self) { group in
            for root in roots {
                group.addTask { Self.scanDirectory(root) }
            }
            for await result in group {
                results.append(result)
            }
        }

        // Task-group completion order is intentionally nondeterministic. Merge
        // by root priority so duplicate installations always resolve to the
        // same public URL and never reshuffle between scans.
        for result in results.sorted(by: { $0.priority < $1.priority }) {
            for app in result.directApps {
                guard Self.claim(
                    app,
                    seenResolvedPaths: &seenResolvedPaths,
                    byId: &byId
                ) else { continue }
            }

            for folder in result.folders.sorted(by: {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }) {
                var children = [AppItem]()
                for child in folder.children.sorted(by: {
                    $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
                }) {
                    guard Self.claim(
                        child,
                        seenResolvedPaths: &seenResolvedPaths,
                        byId: &byId
                    ) else { continue }
                    children.append(child)
                }
                guard children.count > 1 else { continue }
                orderedFolders.append(CatalogFolder(
                    id: folder.id,
                    name: folder.name,
                    sourceURL: folder.sourceURL,
                    children: children
                ))
            }
        }

        let ordered = byId.values.sorted { lhs, rhs in
            lhs.displayName.localizedStandardCompare(rhs.displayName) == .orderedAscending
        }
        return AppCatalogSnapshot(apps: byId, ordered: ordered, orderedFolders: orderedFolders)
    }

    /// Public Foundation search domains cover user, local, network, system, and
    /// Cryptex application directories. CoreServices applications are added
    /// explicitly because they are launchable but not returned by that API.
    nonisolated static func applicationSearchRootURLs() -> [URL] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        var candidates = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            home.appendingPathComponent("Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Library/CoreServices/Applications", isDirectory: true),
            URL(fileURLWithPath: "/Library/CoreServices/Applications", isDirectory: true),
        ]
        candidates.append(contentsOf: fm.urls(for: .applicationDirectory, in: .allDomainsMask))
        candidates.append(contentsOf: fm.urls(for: .allApplicationsDirectory, in: .allDomainsMask))

        if let volumes = fm.mountedVolumeURLs(
            includingResourceValuesForKeys: [.volumeIsBrowsableKey],
            options: [.skipHiddenVolumes]
        ) {
            for volume in volumes where volume.path != "/" {
                candidates.append(volume.appendingPathComponent("Applications", isDirectory: true))
            }
        }

        var acceptedPaths = [String]()
        return candidates.compactMap { candidate in
            let url = candidate.standardizedFileURL
            let path = url.path
            guard fm.fileExists(atPath: path),
                  !acceptedPaths.contains(where: {
                    path == $0 || path.hasPrefix($0 + "/")
                  }) else {
                return nil
            }
            acceptedPaths.append(path)
            return url
        }
    }

    nonisolated private static func applicationScanRoots() -> [ApplicationScanRoot] {
        makeScanRoots(applicationSearchRootURLs())
    }

    nonisolated private static func makeScanRoots(_ urls: [URL]) -> [ApplicationScanRoot] {
        urls.enumerated().map { priority, url in
            let path = url.standardizedFileURL.path
            return ApplicationScanRoot(
                url: url.standardizedFileURL,
                priority: priority,
                groupsTopLevelFolders: !path.contains("/CoreServices/")
                    && !path.contains("/Cryptexes/")
            )
        }
    }

    nonisolated private static func claim(
        _ app: AppItem,
        seenResolvedPaths: inout Set<String>,
        byId: inout [String: AppItem]
    ) -> Bool {
        let resolvedPath = app.bundleURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
        guard !seenResolvedPaths.contains(resolvedPath), byId[app.id] == nil else {
            return false
        }
        seenResolvedPaths.insert(resolvedPath)
        byId[app.id] = app
        return true
    }

    /// Enumerate a root directory. Direct .app bundles become loose apps, while
    /// normal top-level subdirectories containing multiple launchable apps
    /// become folders. A single nested app is promoted into the loose grid.
    nonisolated private static func scanDirectory(_ root: ApplicationScanRoot) -> DirectoryScanResult {
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(
            at: root.url,
            includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
            options: []
        ) else { return DirectoryScanResult(priority: root.priority) }

        var result = DirectoryScanResult(priority: root.priority)
        for entry in contents.sorted(by: { $0.path < $1.path }) {
            // Some public system aliases carry the Finder `hidden` flag. Do not
            // use `.skipsHiddenFiles`; exclude only actual dotfiles/helpers.
            guard !entry.lastPathComponent.hasPrefix(".") else { continue }
            if isApplicationBundleURL(entry) {
                if let app = makeAppItem(bundleURL: entry, includeAgentApps: true) {
                    result.directApps.append(app)
                }
                continue
            }

            guard let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
                  values.isDirectory == true,
                  values.isPackage != true else {
                continue
            }

            let children = scanAppsRecursively(in: entry)
            if root.groupsTopLevelFolders, children.count > 1 {
                result.folders.append(CatalogFolder(
                    id: stableFolderID(for: entry),
                    name: localizedDisplayName(for: entry, fallback: entry.lastPathComponent),
                    sourceURL: entry,
                    children: children
                ))
            } else {
                result.directApps.append(contentsOf: children)
            }
        }
        return result
    }

    nonisolated private static func scanAppsRecursively(in folder: URL) -> [AppItem] {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: folder,
            includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
            options: [.skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else { return [] }

        var apps = [AppItem]()
        var seenPaths = Set<String>()
        while let entry = enumerator.nextObject() as? URL {
            if entry.lastPathComponent.hasPrefix(".") {
                enumerator.skipDescendants()
                continue
            }
            guard isApplicationBundleURL(entry) else { continue }
            enumerator.skipDescendants()
            let relativeDepth = max(
                0,
                entry.pathComponents.count - folder.pathComponents.count
            )
            guard let app = makeAppItem(
                bundleURL: entry,
                includeAgentApps: relativeDepth <= 1
            ) else { continue }
            let resolvedPath = app.bundleURL
                .resolvingSymlinksInPath()
                .standardizedFileURL
                .path
            guard seenPaths.insert(resolvedPath).inserted else { continue }
            apps.append(app)
        }
        return apps.sorted {
            $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
    }

    nonisolated private static func isApplicationBundleURL(_ url: URL) -> Bool {
        url.pathExtension.caseInsensitiveCompare("app") == .orderedSame
    }

    nonisolated private static func makeAppItem(
        bundleURL: URL,
        includeAgentApps: Bool
    ) -> AppItem? {
        // Keep the public Applications URL as the app's usable location. Some
        // system apps (notably Safari) are symlinks into a Cryptex. Opening the
        // resolved target directly can be denied to a sandboxed App Store build
        // even though the public /Applications entry remains readable.
        let publicURL = bundleURL.standardizedFileURL
        let launchURL = resolvedFinderAliasTarget(for: publicURL) ?? publicURL
        let bundle = Bundle(url: launchURL)
        let resolved = launchURL.resolvingSymlinksInPath().standardizedFileURL
        let fileDisplayName = localizedDisplayName(
            for: publicURL,
            fallback: publicURL.deletingPathExtension().lastPathComponent
        )
        let bundleId = firstNonEmpty([
            bundle?.bundleIdentifier,
            metadataBundleIdentifier(for: launchURL),
            metadataBundleIdentifier(for: publicURL)
        ]) ?? ""
        guard bundle != nil || !bundleId.isEmpty else { return nil }

        if !includeAgentApps,
           bundleBooleanValue(bundle, key: "LSUIElement")
            || bundleBooleanValue(bundle, key: "LSBackgroundOnly") {
            return nil
        }
        if let bundle, bundle.executableURL == nil { return nil }

        let displayName = firstNonEmpty([
            fileDisplayName,
            bundle?.localizedInfoDictionary?["CFBundleDisplayName"] as? String,
            bundle?.localizedInfoDictionary?["CFBundleName"] as? String,
            bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String,
            bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String,
            publicURL.deletingPathExtension().lastPathComponent
        ]) ?? publicURL.deletingPathExtension().lastPathComponent
        let isSystem = publicURL.path.hasPrefix("/System/")
            || resolved.path.hasPrefix("/System/")
        return AppItem(
            bundleIdentifier: bundleId,
            displayName: displayName,
            aliases: [],
            bundleURL: launchURL,
            isSystemApp: isSystem,
            lastSeenAt: Date()
        )
    }

    nonisolated private static func resolvedFinderAliasTarget(for url: URL) -> URL? {
        let values = try? url.resourceValues(forKeys: [.isAliasFileKey, .isSymbolicLinkKey])
        guard values?.isAliasFile == true, values?.isSymbolicLink != true else { return nil }
        return try? URL(
            resolvingAliasFileAt: url,
            options: [.withoutUI, .withoutMounting]
        ).standardizedFileURL
    }

    nonisolated private static func bundleBooleanValue(_ bundle: Bundle?, key: String) -> Bool {
        guard let value = bundle?.object(forInfoDictionaryKey: key) else { return false }
        if let bool = value as? Bool { return bool }
        if let number = value as? NSNumber { return number.boolValue }
        if let string = value as? String {
            return ["1", "true", "yes"].contains(string.lowercased())
        }
        return false
    }

    nonisolated private static func localizedDisplayName(for url: URL, fallback: String) -> String {
        if let metadataName = metadataDisplayName(for: url),
           let name = firstNonEmpty([metadataName]) {
            return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
        }

        if let localizedName = try? url.resourceValues(forKeys: [.localizedNameKey]).localizedName,
           let name = firstNonEmpty([localizedName]) {
            return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
        }

        let displayName = FileManager.default.displayName(atPath: url.path)
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return fallback }
        return trimmed.hasSuffix(".app") ? String(trimmed.dropLast(4)) : trimmed
    }

    nonisolated private static func metadataDisplayName(for url: URL) -> String? {
        guard let item = MDItemCreate(kCFAllocatorDefault, url.path as CFString),
              let value = MDItemCopyAttribute(item, kMDItemDisplayName) else {
            return nil
        }
        return value as? String
    }

    nonisolated private static func metadataBundleIdentifier(for url: URL) -> String? {
        guard let item = MDItemCreate(kCFAllocatorDefault, url.path as CFString),
              let value = MDItemCopyAttribute(item, kMDItemCFBundleIdentifier) else {
            return nil
        }
        return value as? String
    }

    nonisolated private static func firstNonEmpty(_ values: [String?]) -> String? {
        for value in values {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }

    nonisolated private static func stableFolderID(for url: URL) -> UUID {
        let key = url.resolvingSymlinksInPath().standardizedFileURL.path
        var first: UInt64 = 0xcbf29ce484222325
        var second: UInt64 = 0x84222325cbf29ce4
        for byte in key.utf8 {
            first ^= UInt64(byte)
            first &*= 0x100000001b3
            second &+= UInt64(byte) &* 0x9e3779b185ebca87
            second = (second << 13) | (second >> 51)
        }
        return UUID(uuid: (
            UInt8((first >> 56) & 0xff),
            UInt8((first >> 48) & 0xff),
            UInt8((first >> 40) & 0xff),
            UInt8((first >> 32) & 0xff),
            UInt8((first >> 24) & 0xff),
            UInt8((first >> 16) & 0xff),
            UInt8((first >> 8) & 0xff),
            UInt8(first & 0xff),
            UInt8((second >> 56) & 0xff),
            UInt8((second >> 48) & 0xff),
            UInt8((second >> 40) & 0xff),
            UInt8((second >> 32) & 0xff),
            UInt8((second >> 24) & 0xff),
            UInt8((second >> 16) & 0xff),
            UInt8((second >> 8) & 0xff),
            UInt8(second & 0xff)
        ))
    }
}
