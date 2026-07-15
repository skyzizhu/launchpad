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
    private let log = Logger(subsystem: "com.iashes.orbitpad", category: "IconCache")

    /// Render size for every returned icon.
    let renderSize = CGSize(width: 64, height: 64)

    private init() {}

    /// Return the cached app icon, loading it off the main thread if needed.
    func appIcon(for app: AppItem) -> NSImage {
        let key = app.bundleURL.path
        if let cached = appIcons[key] { return cached }
        let placeholder = emptyIcon()
        appIcons[key] = placeholder
        let url = app.bundleURL
        let size = renderSize
        Task.detached(priority: .userInitiated) { [url, size] in
            let image = NSWorkspace.shared.icon(forFile: url.path)
            image.size = size
            await IconCache.shared.store(image, for: url.path)
        }
        return placeholder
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

    /// Synchronous small icon used by folder previews and Hero source views.
    func previewIcon(for app: AppItem) -> NSImage {
        immediateAppIcon(for: app)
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
        if changed { objectWillChange.send() }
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
                paths.append(contentsOf: folder.children.prefix(9).map { $0.bundleURL.path })
            }
        }

        let missingPaths = Array(Set(paths)).filter { appIcons[$0] == nil }
        guard !missingPaths.isEmpty else { return }
        let size = renderSize

        Task.detached(priority: .utility) { [missingPaths, size] in
            let loaded = missingPaths.map { path -> (String, NSImage) in
                let image = NSWorkspace.shared.icon(forFile: path)
                image.size = size
                return (path, image)
            }
            await IconCache.shared.storeLoadedIcons(loaded)
        }
    }

    /// Invalidate a single folder's composed icon (call after its contents change).
    func invalidate(folderId: UUID) {
        folderIcons.removeValue(forKey: folderId)
        objectWillChange.send()
    }

    /// Drop everything (used when the screen changes density and we want fresh renders).
    func clear() {
        appIcons.removeAll()
        folderIcons.removeAll()
        objectWillChange.send()
    }

    private func emptyIcon() -> NSImage {
        let image = NSImage(size: renderSize)
        return image
    }

    private func immediateAppIcon(for app: AppItem) -> NSImage {
        let key = app.bundleURL.path
        if let cached = appIcons[key] { return cached }
        let image = NSWorkspace.shared.icon(forFile: key)
        image.size = renderSize
        appIcons[key] = image
        return image
    }

    private func store(_ image: NSImage, for key: String) {
        appIcons[key] = image
        folderIcons.removeAll()
        objectWillChange.send()
    }

    private func storeLoadedIcons(_ loaded: [(String, NSImage)]) {
        guard !loaded.isEmpty else { return }
        for (key, image) in loaded {
            appIcons[key] = image
        }
        folderIcons.removeAll()
        objectWillChange.send()
    }
}
