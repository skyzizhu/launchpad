import AppKit
import AVFoundation
import CoreImage
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

enum LauncherMaterial: String, CaseIterable { case frosted, liquid }
enum FrostedBackground: String, CaseIterable { case none, image, color }
enum WallpaperSource: String, CaseIterable { case builtIn, desktop, custom }

extension EnvironmentValues {
    @Entry var launcherMaterial: LauncherMaterial = .frosted
}

/// Both hosting views and Settings share one set of preferences. Changing
/// material leaves the user's preferred frosted background intact.
@MainActor @Observable
final class LauncherAppearance {
    static let swatches: [(rgb: Int, name: AppSettings.TextKey)] = [
        (0xA6C8EC, .defaultBackdropColor), (0xA8D6C6, .mintGreen), (0xC6BAE6, .lilac),
        (0xEDBCCB, .blushPink), (0xF2CEAB, .apricot), (0xBCC9D6, .pearlGray)
    ]
    static let recommendedRGB = swatches.map(\.rgb)
    static let defaultRGB = recommendedRGB[0]
    private enum Key {
        static let material = "LaunchSpace.appearance.material"
        static let background = "LaunchSpace.appearance.background"
        static let source = "LaunchSpace.appearance.source"
        static let rgb = "LaunchSpace.appearance.rgb"
        static let wallpaperAccess = "LaunchSpace.appearance.wallpaperAccess"
    }

    var material: LauncherMaterial {
        didSet { defaults.set(material.rawValue, forKey: Key.material) }
    }
    var background: FrostedBackground {
        didSet { defaults.set(background.rawValue, forKey: Key.background) }
    }
    var source: WallpaperSource {
        didSet { defaults.set(source.rawValue, forKey: Key.source) }
    }
    var rgb: Int {
        didSet { defaults.set(rgb, forKey: Key.rgb) }
    }
    var color: Color {
        get { Self.color(rgb) }
        set {
            guard let value = NSColor(newValue).usingColorSpace(.sRGB) else { return }
            func byte(_ x: CGFloat) -> Int { min(255, max(0, Int((x * 255).rounded()))) }
            let packed = byte(value.redComponent) << 16 | byte(value.greenComponent) << 8 | byte(value.blueComponent)
            if rgb != packed { rgb = packed }
        }
    }
    static func color(_ rgb: Int) -> Color {
        Color(.sRGB, red: Double(rgb >> 16 & 255) / 255,
              green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }

    private(set) var picture: FrostedWallpaper?
    /// Until a photo is ready, both surfaces use their system material.
    var usesFrostedArtwork: Bool {
        material == .frosted && (background == .color || (background == .image && picture != nil))
    }

    private(set) var isLoading = false
    private(set) var isImporting = false
    private(set) var unavailable = false
    private(set) var authorizationURL: URL?
    private(set) var hasCustomImage: Bool
    private let defaults: UserDefaults
    private let store: WallpaperStore
    @ObservationIgnored private var request: Task<Void, Never>?
    @ObservationIgnored private var currentURL: URL?
    // Only the two immutable bundle resources are reusable across theme switches.
    @ObservationIgnored private var builtInPictures: [URL: FrostedWallpaper] = [:]

    init(defaults: UserDefaults = .standard, file: URL = WallpaperStore.defaultFile) {
        self.defaults = defaults
        store = WallpaperStore(file: file)
        material = defaults.string(forKey: Key.material).flatMap(LauncherMaterial.init) ?? .frosted
        background = defaults.string(forKey: Key.background).flatMap(FrostedBackground.init) ?? .none
        let exists = FileManager.default.fileExists(atPath: file.path)
        hasCustomImage = exists
        let savedSource = defaults.string(forKey: Key.source).flatMap(WallpaperSource.init)
        source = savedSource == .custom && !exists ? .builtIn : savedSource ?? .builtIn
        let value = defaults.object(forKey: Key.rgb) as? Int ?? Self.defaultRGB
        rgb = (0...0xFFFFFF).contains(value) ? value : Self.defaultRGB
    }

    static func builtInURL(for scheme: ColorScheme) -> URL? {
        Bundle.main.url(forResource: scheme == .dark ? "Yosemite-3-dark" : "Rice-Paddy-light", withExtension: "jpg")
    }

    func refresh(on screen: NSScreen?, scheme: ColorScheme? = nil) {
        guard material == .frosted, background == .image else {
            request?.cancel()
            currentURL = nil
            authorizationURL = nil
            picture = nil
            isLoading = false
            unavailable = false
            return
        }
        switch source {
        case .builtIn:
            let resolved = scheme ?? (NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                                      ? .dark : .light)
            loadPicture(Self.builtInURL(for: resolved))
        case .desktop:
            loadPicture(screen.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) })
        case .custom:
            loadPicture(store.file)
        }
    }

    private var wallpaperAccess: [String: Data] {
        defaults.dictionary(forKey: Key.wallpaperAccess) as? [String: Data] ?? [:]
    }

    private func remember(_ bookmark: Data, for url: URL) {
        var access = wallpaperAccess
        access[url.standardizedFileURL.path] = bookmark
        defaults.set(access, forKey: Key.wallpaperAccess)
    }

    private func loadPicture(_ url: URL?) {
        if url == currentURL, isLoading || picture != nil || authorizationURL != nil { return }
        request?.cancel()
        // Keep the current photo in place while decoding the other theme.
        if source != .builtIn || url == nil { picture = nil }
        currentURL = url
        authorizationURL = nil
        unavailable = url == nil
        isLoading = url != nil
        guard let url else { return }
        if source == .builtIn, let cached = builtInPictures[url] {
            picture = cached
            isLoading = false
            return
        }
        let builtIn = source == .builtIn
        let desktop = source == .desktop
        let bookmark = desktop ? wallpaperAccess[url.standardizedFileURL.path] : nil
        request = Task { [weak self, store] in
            do {
                let result = try await store.load(url, bookmark: bookmark)
                guard !Task.isCancelled, let self else { return }
                if builtIn { builtInPictures[url] = result.wallpaper }
                if let updated = result.renewedBookmark { remember(updated, for: url) }
                picture = result.wallpaper
                isLoading = false
            } catch {
                guard !Task.isCancelled, let self else { return }
                picture = nil
                isLoading = false
                unavailable = true
                if desktop && WallpaperStore.needsPermission(error) { authorizationURL = url }
            }
        }
    }

    /// Only an explicit choice of the current wallpaper can grant persistent
    /// read access. Other pictures use the independent custom-image importer.
    func authorizeWallpaper(_ selected: URL) async throws {
        guard let expected = authorizationURL, source == .desktop, !isImporting,
              WallpaperStore.matches(selected, expected) else { throw CocoaError(.fileReadNoPermission) }
        isImporting = true
        defer { isImporting = false }
        let result = try await store.authorize(selected)
        remember(result.bookmark, for: expected)
        guard authorizationURL == expected, source == .desktop else { return }
        picture = result.wallpaper
        authorizationURL = nil
        unavailable = false
    }

    func importImage(_ url: URL) async throws {
        guard !isImporting else { return }
        isImporting = true
        defer { isImporting = false }
        let wallpaper = try await store.save(url)
        request?.cancel()
        currentURL = store.file
        authorizationURL = nil
        hasCustomImage = true
        source = .custom
        picture = wallpaper
        unavailable = false
        isLoading = false
    }
}

/// Only the selected image's decoded pixels are copied to Application Support.
/// Desktop pixels stay in memory. A user-approved, read-only bookmark may
/// identify a wallpaper outside the app sandbox.
actor WallpaperStore {
    static let defaultFile = URL.applicationSupportDirectory
        .appending(path: "LaunchSpace", directoryHint: .isDirectory)
        .appending(path: "Background.png")
    // Keep filtering in display-referred sRGB to avoid bright halos around highlights.
    lazy var context = CIContext(options: [.cacheIntermediates: false,
                                           .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])
    let file: URL
    init(file: URL) { self.file = file }

    nonisolated static func matches(_ candidate: URL, _ expected: URL) -> Bool {
        candidate.isFileURL && expected.isFileURL &&
            candidate.standardizedFileURL.path == expected.standardizedFileURL.path
    }

    nonisolated static func needsPermission(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain && ns.code == NSFileReadNoPermissionError { return true }
        if ns.domain == NSPOSIXErrorDomain && (ns.code == Int(EACCES) || ns.code == Int(EPERM)) { return true }
        return (ns.userInfo[NSUnderlyingErrorKey] as? NSError).map { needsPermission($0) } ?? false
    }

    private func readOnlyBookmark(_ url: URL) throws -> Data {
        try url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                             includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    func authorize(_ selected: URL) async throws -> (wallpaper: FrostedWallpaper, bookmark: Data) {
        let scoped = selected.startAccessingSecurityScopedResource()
        defer { if scoped { selected.stopAccessingSecurityScopedResource() } }
        let image = try await decode(selected)
        return (prepare(image), try readOnlyBookmark(selected))
    }

    func load(_ url: URL, bookmark: Data?) async throws -> (wallpaper: FrostedWallpaper, renewedBookmark: Data?) {
        var stale = false
        if let bookmark, let scopedURL = try? URL(resolvingBookmarkData: bookmark,
            options: [.withSecurityScope, .withoutUI, .withoutMounting], relativeTo: nil,
            bookmarkDataIsStale: &stale), Self.matches(scopedURL, url),
            scopedURL.startAccessingSecurityScopedResource() {
            defer { scopedURL.stopAccessingSecurityScopedResource() }
            let image = try await decode(scopedURL)
            return (prepare(image), stale ? try? readOnlyBookmark(scopedURL) : nil)
        }
        return (prepare(try await decode(url)), nil)
    }

    private func decode(_ url: URL) async throws -> CGImage {
        try Task.checkCancellation()
        guard url.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        // ImageIO collapses sandbox denials and corrupt files into the same
        // nil result. Preserve the file-system error for the permission UI.
        let handle = try FileHandle(forReadingFrom: url)
        try handle.close()
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) == true {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.maximumSize = CGSize(width: 1920, height: 1920)
            generator.appliesPreferredTrackTransform = true
            return try await generator.image(at: .zero).image
        }
        let image = try thumbnail(url)
        try Task.checkCancellation()
        return image
    }

    private func thumbnail(_ url: URL) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1920,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard url.isFileURL, let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(source) > 0 else { throw CocoaError(.fileReadCorruptFile) }
        let index = CGImageSourceGetPrimaryImageIndex(source)
        guard index < CGImageSourceGetCount(source),
              let image = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return image
    }

    func save(_ url: URL) throws -> FrostedWallpaper {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let image = try thumbnail(url)
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (data as Data).write(to: file, options: .atomic)
        return prepare(image)
    }
}
