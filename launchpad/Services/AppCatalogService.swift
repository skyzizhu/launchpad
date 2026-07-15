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
    var directApps: [AppItem] = []
    var folders: [CatalogFolder] = []
}

actor AppCatalogService {
    /// Standard scan roots. Order matters only for `isSystemApp` inference.
    static let scanRoots: [URL] = [
        URL(fileURLWithPath: "/System/Applications", isDirectory: true),
        URL(fileURLWithPath: "/Applications", isDirectory: true),
    ]

    /// Per-user Applications folder, if present.
    private var userRoot: URL? {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications", isDirectory: true)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Scan all roots and return a deduplicated, name-sorted snapshot.
    func scan() async -> AppCatalogSnapshot {
        var seen = Set<URL>()                 // dedupe by resolved path
        var byId = [String: AppItem]()
        var folders = [CatalogFolder]()

        var roots = Self.scanRoots
        if let userRoot { roots.append(userRoot) }

        await withTaskGroup(of: DirectoryScanResult.self) { group in
            for root in roots {
                group.addTask { Self.scanDirectory(root) }
            }
            for await result in group {
                for app in result.directApps {
                    let resolved = app.bundleURL.resolvingSymlinksInPath().standardizedFileURL
                    if !seen.insert(resolved).inserted { continue }
                    byId[app.id] = app
                }
                folders.append(contentsOf: result.folders)
            }
        }

        let orderedFolders = folders
            .sorted { lhs, rhs in
                lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
            .compactMap { folder -> CatalogFolder? in
                var children = [AppItem]()
                for child in folder.children.sorted(by: {
                    $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
                }) {
                    let resolved = child.bundleURL.resolvingSymlinksInPath().standardizedFileURL
                    guard seen.insert(resolved).inserted else { continue }
                    byId[child.id] = child
                    children.append(child)
                }
                guard children.count > 1 else { return nil }
                return CatalogFolder(
                    id: folder.id,
                    name: folder.name,
                    sourceURL: folder.sourceURL,
                    children: children
                )
            }

        let ordered = byId.values.sorted { lhs, rhs in
            lhs.displayName.localizedStandardCompare(rhs.displayName) == .orderedAscending
        }
        return AppCatalogSnapshot(apps: byId, ordered: ordered, orderedFolders: orderedFolders)
    }

    /// Enumerate a root directory. Direct .app bundles become loose apps, while
    /// normal subdirectories containing multiple .app bundles become folders.
    nonisolated private static func scanDirectory(_ directory: URL) -> DirectoryScanResult {
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
            options: [.skipsHiddenFiles]
        ) else { return DirectoryScanResult() }

        var result = DirectoryScanResult()
        for entry in contents {
            if entry.pathExtension == "app" {
                if let app = makeAppItem(bundleURL: entry, root: directory) {
                    result.directApps.append(app)
                }
                continue
            }

            guard let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
                  values.isDirectory == true,
                  values.isPackage != true else {
                continue
            }

            let children = scanAppsInsideFolder(entry, root: directory)
            guard children.count > 1 else { continue }
            result.folders.append(CatalogFolder(
                id: stableFolderID(for: entry),
                name: localizedDisplayName(for: entry, fallback: entry.lastPathComponent),
                sourceURL: entry,
                children: children
            ))
        }
        return result
    }

    nonisolated private static func scanAppsInsideFolder(_ folder: URL, root: URL) -> [AppItem] {
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return contents.compactMap { entry in
            guard entry.pathExtension == "app" else { return nil }
            return makeAppItem(bundleURL: entry, root: root)
        }
    }

    nonisolated private static func makeAppItem(bundleURL: URL, root: URL) -> AppItem? {
        let resolved = bundleURL.resolvingSymlinksInPath()
        guard let bundle = Bundle(url: resolved) else { return nil }
        let fileDisplayName = localizedDisplayName(
            for: resolved,
            fallback: resolved.deletingPathExtension().lastPathComponent
        )
        let displayName = firstNonEmpty([
            fileDisplayName,
            bundle.localizedInfoDictionary?["CFBundleDisplayName"] as? String,
            bundle.localizedInfoDictionary?["CFBundleName"] as? String,
            bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String,
            bundle.object(forInfoDictionaryKey: "CFBundleName") as? String,
            resolved.deletingPathExtension().lastPathComponent
        ]) ?? resolved.deletingPathExtension().lastPathComponent
        let bundleId = bundle.bundleIdentifier ?? ""
        let isSystem = resolved.path.hasPrefix("/System/")
        return AppItem(
            bundleIdentifier: bundleId,
            displayName: displayName,
            aliases: [],
            bundleURL: resolved,
            isSystemApp: isSystem,
            lastSeenAt: Date()
        )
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
