//
//  IconCache.swift
//  OrbitPad
//
//  Loads NSWorkspace icons lazily and caches them by bundle URL path.
//

import AppKit
import Combine
import Observation

/// Observe just the icon being rendered. A batch arriving from an adjacent
/// page should never invalidate every icon on the visible page.
@MainActor
final class IconCache: ObservableObject {
    static let shared = IconCache()

    @Observable fileprivate final class Entry {
        var image: NSImage?
    }

    // A 256-pixel RGBA rendition costs 256 KiB. Keep enough for three
    // pages and open folders without retaining the entire installed catalog.
    private let images = NSCache<NSString, NSImage>()
    private var loadingEntries = [String: Entry]()
    private var pending = ArraySlice<String>()
    private var loading = false
    private var pixels = 160
    private let renderSize = CGSize(width: 64, height: 64)
    private lazy var emptyIcon = NSImage(size: renderSize)

    private init() {
        images.totalCostLimit = 48 * 1024 * 1024
        images.countLimit = 480
    }

    // Round up to a 2x rendition, with room for the lift animation. A
    // larger screen or icon preference must never reuse undersized artwork.
    static func pixelSize(for points: CGFloat) -> Int {
        min(256, max(160, Int(ceil(points * 2.1 / 32)) * 32))
    }

    func prepare(for points: CGFloat) {
        let next = Self.pixelSize(for: points)
        guard pixels != next else { return }
        if next > pixels { images.removeAllObjects() }
        pixels = next
    }

    func appIcon(for app: AppItem) -> NSImage {
        guard !app.isHidden else { return emptyIcon }
        let key = app.bundleURL.path
        if let image = images.object(forKey: key as NSString) { return image }
        if loadingEntries[key] == nil { enqueue(paths: [key]) }
        return loadingEntries[key]?.image ?? emptyIcon
    }

    /// Warm page icons without blocking panel presentation.
    func preloadAsync(items: some Collection<GridItem>) {
        var paths: [String] = []
        for item in items {
            switch item {
            case .app(let app):
                if !app.isHidden { paths.append(app.bundleURL.path) }
            case .folder(let folder):
                // Only nine children are visible in a thumbnail. The prepared
                // folder and openFolderItem warm the rest on demand.
                paths.append(contentsOf: folder.children.prefix(9).compactMap { $0.isHidden ? nil : $0.bundleURL.path })
            }
        }
        enqueue(paths: paths)
    }

    /// Warm one folder without blocking the click that starts its transition.
    func preloadAsync(apps: some Collection<AppItem>) {
        enqueue(paths: apps.compactMap { $0.isHidden ? nil : $0.bundleURL.path })
    }

    private func enqueue(paths: some Sequence<String>) {
        for path in paths where loadingEntries[path] == nil && images.object(forKey: path as NSString) == nil {
            loadingEntries[path] = Entry()
            pending.append(path)
        }
        guard !pending.isEmpty, !loading else { return }
        loading = true
        Task { @MainActor in
            defer {
                pending = []
                loading = false
            }
            while !pending.isEmpty {
                // Limit concurrent IconServices work and yield between batches.
                let batch = Array(pending.prefix(12))
                let size = pixels
                let rendered = await Self.render(batch, pixels: size)
                guard size >= pixels else { continue }
                pending.removeFirst(batch.count)
                for (path, bitmap) in rendered {
                    let image = bitmap.map { NSImage(cgImage: $0, size: renderSize) }
                        ?? NSImage(systemSymbolName: "app", accessibilityDescription: nil) ?? emptyIcon
                    let cost = bitmap.map { $0.bytesPerRow * $0.height } ?? 0
                    images.setObject(image, forKey: path as NSString, cost: cost)
                    loadingEntries.removeValue(forKey: path)?.image = image
                }
            }
        }
    }

    @concurrent private static func render(_ paths: [String], pixels: Int) async -> [(String, CGImage?)] {
        paths.map { path in
            (path, autoreleasepool { rasterizedIcon(path: path, pixels: pixels) })
        }
    }

    // Finder badges the entry point of linked bundles (including Safari).
    // Resolve only the icon source, preserving the public URL for launching.
    nonisolated static func iconURL(for url: URL) -> URL {
        let target = url.resolvingSymlinksInPath()
        guard target != url, FileManager.default.fileExists(atPath: target.path) else { return url }
        return target
    }

    /// Workspace images can contain lazy IconServices representations. Resolve
    /// and draw them here so SwiftUI never requests a new rendition over XPC
    /// for each intermediate icon size during a folder transition.
    nonisolated private static func rasterizedIcon(path: String, pixels: Int) -> CGImage? {
        let url = iconURL(for: URL(fileURLWithPath: path))
        let source = NSWorkspace.shared.icon(forFile: url.path)
        var rect = CGRect(x: 0, y: 0, width: pixels, height: pixels)
        guard let image = source.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        return context.makeImage() ?? image
    }
}
