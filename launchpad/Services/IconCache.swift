//
//  IconCache.swift
//  OrbitPad
//
//  Loads NSWorkspace icons lazily and caches them by bundle URL path.
//  Folder icons are composed from the first few children and re-cached by id.
//

import AppKit
import Combine
import Foundation
import OSLog

/// Caches app and folder icons for the SwiftUI layer.
@MainActor
final class IconCache: ObservableObject {
    static let shared = IconCache()

    private var appIcons: [String: NSImage] = [:]        // bundleURL.path -> icon
    private var folderIcons: [UUID: NSImage] = [:]       // folder.id -> composed icon
    private var queuedPaths: [String] = []
    private var queuedPathSet: Set<String> = []
    private var loadingPaths: Set<String> = []
    private var loadStartScheduled = false
    private var loadGeneration = 0
    private var publishTask: Task<Void, Never>?
    private let log = Logger(subsystem: "com.iashes.orbitpad", category: "IconCache")

    /// Render size for every returned icon.
    let renderSize = CGSize(width: 64, height: 64)

    private init() {}

    /// Return the cached app icon, loading it off the main thread if needed.
    func appIcon(for app: AppItem) -> NSImage {
        let key = app.bundleURL.path
        if let cached = appIcons[key] { return cached }
        enqueue(paths: [key])
        return emptyIcon
    }

    /// Return a folder icon composed from up to 9 child icons.
    func folderIcon(for folder: FolderItem) -> NSImage {
        if let cached = folderIcons[folder.id] { return cached }
        // Build synchronously so folder previews never render as empty tiles.
        let composed = FolderIconComposer.compose(
            from: folder.children.prefix(9).map { immediateAppIcon(for: $0) }
        )
        folderIcons[folder.id] = composed
        return composed
    }

    /// Cached small icon used by folder previews and Hero source views.
    /// A miss is queued instead of blocking SwiftUI layout on NSWorkspace I/O.
    func previewIcon(for app: AppItem) -> NSImage {
        appIcon(for: app)
    }

    /// Load a small group of app icons immediately before a folder is opened.
    /// Folder contents are capped, so doing this synchronously avoids visible
    /// gray placeholders without adding noticeable work to normal page render.
    func preload(apps: some Collection<AppItem>) {
        var changed = false
        for app in apps {
            let key = app.bundleURL.path
            guard appIcons[key] == nil else { continue }
            let image = NSWorkspace.shared.icon(forFile: key)
            image.size = renderSize
            appIcons[key] = image
            changed = true
        }
        if changed { schedulePublish() }
    }

    /// Warm the icons that are about to appear on a page. This keeps the first
    /// Launchpad reveal from showing label-only cells while NSWorkspace loads
    /// app artwork for the first time.
    func preload(items: some Collection<GridItem>) {
        var apps: [AppItem] = []
        for item in items {
            switch item {
            case .app(let app):
                apps.append(app)
            case .folder(let folder):
                apps.append(contentsOf: folder.children.prefix(9))
            }
        }
        preload(apps: apps)
    }

    /// Warm page icons without blocking panel presentation.
    func preloadAsync(items: some Collection<GridItem>) {
        var paths: [String] = []
        for item in items {
            switch item {
            case .app(let app):
                paths.append(app.bundleURL.path)
            case .folder(let folder):
                // Warm the complete folder while its page is idle. The Hero
                // transition can then start without synchronous NSWorkspace
                // icon reads or cache publications in its first frames.
                paths.append(contentsOf: folder.children.map { $0.bundleURL.path })
            }
        }
        enqueue(paths: paths)
    }

    /// Warm one folder without blocking the click that starts its transition.
    func preloadAsync(apps: some Collection<AppItem>) {
        enqueue(paths: apps.map { $0.bundleURL.path })
    }

    /// Invalidate a single folder's composed icon (call after its contents change).
    func invalidate(folderId: UUID) {
        folderIcons.removeValue(forKey: folderId)
        schedulePublish()
    }

    /// Drop everything (used when the screen changes density and we want fresh renders).
    func clear() {
        appIcons.removeAll()
        folderIcons.removeAll()
        queuedPaths.removeAll()
        queuedPathSet.removeAll()
        loadingPaths.removeAll()
        loadGeneration += 1
        schedulePublish()
    }

    private lazy var emptyIcon = NSImage(size: renderSize)

    private func immediateAppIcon(for app: AppItem) -> NSImage {
        let key = app.bundleURL.path
        if let cached = appIcons[key] { return cached }
        let image = NSWorkspace.shared.icon(forFile: key)
        image.size = renderSize
        appIcons[key] = image
        return image
    }

    private func enqueue(paths: some Sequence<String>) {
        for path in paths where appIcons[path] == nil && !loadingPaths.contains(path) {
            guard queuedPathSet.insert(path).inserted else { continue }
            queuedPaths.append(path)
        }
        guard !queuedPaths.isEmpty, !loadStartScheduled else { return }
        loadStartScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.startQueuedLoads()
        }
    }

    private func startQueuedLoads() {
        loadStartScheduled = false
        let paths = queuedPaths.filter { appIcons[$0] == nil && !loadingPaths.contains($0) }
        queuedPaths.removeAll(keepingCapacity: true)
        queuedPathSet.removeAll(keepingCapacity: true)
        guard !paths.isEmpty else { return }

        loadingPaths.formUnion(paths)
        let generation = loadGeneration
        let size = renderSize
        Task.detached(priority: .userInitiated) { [paths, size, generation] in
            let batchSize = 12
            var batch: [(String, NSImage)] = []
            batch.reserveCapacity(batchSize)

            for path in paths {
                let image = NSWorkspace.shared.icon(forFile: path)
                image.size = size
                batch.append((path, image))
                if batch.count == batchSize {
                    await IconCache.shared.storeLoadedIcons(batch, generation: generation)
                    batch.removeAll(keepingCapacity: true)
                }
            }
            if !batch.isEmpty {
                await IconCache.shared.storeLoadedIcons(batch, generation: generation)
            }
        }
    }

    private func storeLoadedIcons(_ loaded: [(String, NSImage)], generation: Int) {
        guard generation == loadGeneration, !loaded.isEmpty else { return }
        for (key, image) in loaded {
            appIcons[key] = image
            loadingPaths.remove(key)
        }
        schedulePublish()
    }

    private func schedulePublish() {
        publishTask?.cancel()
        publishTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000)
            guard !Task.isCancelled else { return }
            self?.objectWillChange.send()
        }
    }
}
