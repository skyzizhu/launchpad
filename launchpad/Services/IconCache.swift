//
//  IconCache.swift
//  OrbitPad
//
//  Warms nearby pages and caches NSWorkspace icons by bundle URL path.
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

    // Leave a quarter of the cache for search, open folders and header icons.
    private static let cacheBudget = 48 * 1024 * 1024
    private static let workerLimit = 3
    private let images = NSCache<NSString, NSImage>()
    private var loadingEntries = [String: Entry]()
    private var requested = ArraySlice<String>()
    private var upcoming = ArraySlice<String>()
    private var inFlight = Set<String>()
    private var pixels = 160
    private let renderSize = CGSize(width: 64, height: 64)
    private lazy var emptyIcon = NSImage(size: renderSize)
    private lazy var placeholder = NSImage(systemSymbolName: "app", accessibilityDescription: nil) ?? emptyIcon

    private init() {
        images.totalCostLimit = Self.cacheBudget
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
        if loadingEntries[key] == nil {
            request(key)
            fillWorkers()
        }
        return loadingEntries[key]?.image ?? placeholder
    }

    /// Replace speculative work on a jump or reversal. Never discard a request
    /// that a visible SwiftUI view is already observing.
    func preloadAsync(pages: [Page], around page: Int) {
        upcoming = Self.warmupPaths(pages: pages, around: page, pixels: pixels)[...]
        fillWorkers()
    }

    static func warmupPaths(pages: [Page], around page: Int, pixels: Int) -> [String] {
        guard !pages.isEmpty else { return [] }
        let center = min(max(page, 0), pages.count - 1)
        let pageLimit = min(5, pages.count)
        let limit = cacheBudget * 3 / 4 / (pixels * pixels * 4)
        var paths = [String]()
        var seen = Set<String>()
        func append(_ app: AppItem) {
            guard !app.isHidden else { return }
            let path = app.bundleURL.path
            if seen.insert(path).inserted { paths.append(path) }
        }

        // At the start this covers pages 1...5. In the middle, alternate
        // neighbors so reversing direction also has artwork ready.
        var visited = 0
        for distance in 0..<pageLimit {
            let indices = distance == 0 ? [center] : [center + distance, center - distance]
            for index in indices where pages.indices.contains(index) {
                for item in pages[index].items {
                    switch item {
                    case .app(let app): append(app)
                    case .folder(let folder):
                        for child in folder.children.prefix(9) {
                            append(child)
                            if paths.count >= limit { return paths }
                        }
                    }
                    if paths.count >= limit { return paths }
                }
                visited += 1
                if visited == pageLimit { return paths }
            }
        }
        return paths
    }

    /// Warm one folder without blocking the click that starts its transition.
    func preloadAsync(apps: some Collection<AppItem>) {
        for app in apps where !app.isHidden {
            let path = app.bundleURL.path
            if loadingEntries[path] == nil, images.object(forKey: path as NSString) == nil {
                request(path)
            }
        }
        fillWorkers()
    }

    private func request(_ path: String) {
        loadingEntries[path] = Entry()
        if !inFlight.contains(path) { requested.append(path) }
    }

    /// Each worker delivers its icon independently. A slow bundle cannot
    /// block publication of an entire batch or the start of the next page.
    private func fillWorkers() {
        while inFlight.count < Self.workerLimit,
              let path = requested.popFirst() ?? upcoming.popFirst() {
            guard images.object(forKey: path as NSString) == nil,
                  inFlight.insert(path).inserted else { continue }
            let size = pixels
            Task {
                let bitmap = await Self.render(path, pixels: size)
                inFlight.remove(path)
                defer { fillWorkers() }
                guard size >= pixels else {
                    if loadingEntries[path] != nil { requested.append(path) }
                    return
                }
                let image = bitmap.map { NSImage(cgImage: $0, size: renderSize) } ?? placeholder
                let cost = bitmap.map { $0.bytesPerRow * $0.height } ?? 0
                images.setObject(image, forKey: path as NSString, cost: cost)
                loadingEntries.removeValue(forKey: path)?.image = image
            }
        }
    }

    @concurrent private static func render(_ path: String, pixels: Int) async -> CGImage? {
        autoreleasepool { rasterizedIcon(path: path, pixels: pixels) }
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
