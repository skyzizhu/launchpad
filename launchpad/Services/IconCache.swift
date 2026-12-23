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

    @MainActor @Observable fileprivate final class Entry {
        var image: NSImage?
        @ObservationIgnored var bitmap: CGImage?
        @ObservationIgnored var pendingSizes = Set<Int>()
        var shortcuts = [Int: NSImage]()
    }

    // Leave a quarter of the cache for search, open folders and header icons.
    private static let cacheBudget = 48 * 1024 * 1024
    private static let workerLimit = 3
    private let images = NSCache<NSString, Entry>()
    private var loadingEntries = [String: Entry]()
    private var requested = ArraySlice<String>()
    private var upcoming = ArraySlice<String>()
    private var inFlight = Set<String>()
    private var invalidatedInFlight = Set<String>()
    private var pixels = 160
    private let renderSize = CGSize(width: 64, height: 64)
    private lazy var emptyIcon = NSImage(size: renderSize)
    private lazy var placeholder = NSImage(systemSymbolName: "app", accessibilityDescription: nil) ?? emptyIcon

    private let renderer: @MainActor (String, Int) async -> CGImage?

    init(renderer: @escaping @MainActor (String, Int) async -> CGImage? = { path, pixels in
        await IconCache.render(path, pixels: pixels)
    }) {
        self.renderer = renderer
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

    func invalidate(_ app: AppItem) {
        let path = app.bundleURL.path
        images.removeObject(forKey: path as NSString)
        // A worker may still be rasterizing the previous bundle at this path.
        // Keep its observer alive and retry the request against the new bundle.
        if inFlight.contains(path) { invalidatedInFlight.insert(path) }
    }

    func appIcon(for app: AppItem) -> NSImage {
        guard !app.isHidden else { return emptyIcon }
        return entry(for: app).image ?? placeholder
    }

    private func entry(for app: AppItem) -> Entry {
        let key = app.bundleURL.path
        if let entry = images.object(forKey: key as NSString) ?? loadingEntries[key] { return entry }
        let entry = request(key)
        fillWorkers()
        return entry
    }

    static let shortcutPoints: CGFloat = 32

    /// The grid bitmap is typically 160–256 pixels wide. Filter it once for
    /// the actual display instead of minifying it again on every scroll frame.
    func shortcutIcon(for app: AppItem, displayScale: CGFloat) -> NSImage {
        guard !app.isHidden else { return emptyIcon }
        let entry = entry(for: app)
        let pixels = Self.shortcutPixels(displayScale: displayScale)
        if let icon = entry.shortcuts[pixels] { return icon }
        guard let original = entry.image, let bitmap = entry.bitmap else { return placeholder }
        if entry.pendingSizes.insert(pixels).inserted {
            let key = app.bundleURL.path as NSString
            Task { [weak entry] in
                let scaled = await Self.downsample(bitmap, pixels: pixels)
                guard let entry, images.object(forKey: key) === entry else { return }
                entry.pendingSizes.remove(pixels)
                let size = NSSize(width: Self.shortcutPoints, height: Self.shortcutPoints)
                entry.shortcuts[pixels] = scaled.map { NSImage(cgImage: $0, size: size) } ?? original
                let cost = entry.shortcuts.keys.reduce(bitmap.bytesPerRow * bitmap.height) { $0 + $1 * $1 * 4 }
                images.setObject(entry, forKey: key, cost: cost)
            }
        }
        return original
    }

    static func shortcutPixels(displayScale: CGFloat) -> Int {
        Int(shortcutPoints) * (displayScale > 1 ? 2 : 1)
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

    @discardableResult
    private func request(_ path: String) -> Entry {
        let entry = Entry()
        loadingEntries[path] = entry
        if !inFlight.contains(path) { requested.append(path) }
        return entry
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
                let bitmap = await renderer(path, size)
                inFlight.remove(path)
                defer { fillWorkers() }
                guard invalidatedInFlight.remove(path) == nil, size >= pixels else {
                    if loadingEntries[path] != nil { requested.append(path) }
                    return
                }
                // Do not pin a failed speculative warmup in the cache.
                guard bitmap != nil || loadingEntries[path] != nil else { return }
                let entry = loadingEntries.removeValue(forKey: path) ?? Entry()
                entry.bitmap = bitmap
                entry.image = bitmap.map { NSImage(cgImage: $0, size: renderSize) } ?? placeholder
                let cost = bitmap.map { $0.bytesPerRow * $0.height } ?? 0
                images.setObject(entry, forKey: path as NSString, cost: cost)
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
        // A queued warmup can outlive an uninstalled app or a mounted volume.
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let url = iconURL(for: URL(fileURLWithPath: path))
        let source = NSWorkspace.shared.icon(forFile: url.path)
        var rect = CGRect(x: 0, y: 0, width: pixels, height: pixels)
        guard let image = source.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        return rasterize(image, pixels: pixels)
    }

    @concurrent private static func downsample(_ image: CGImage, pixels: Int) async -> CGImage? {
        rasterize(image, pixels: pixels)
    }

    nonisolated private static func rasterize(_ image: CGImage, pixels: Int) -> CGImage? {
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
