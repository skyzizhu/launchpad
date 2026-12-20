import AppKit
import SwiftUI
import XCTest
@testable import OrbitPad

@MainActor
final class LauncherAppearanceTests: XCTestCase {
    func testFrostedColorsKeepTextReadableAtBothExtremes() {
        for scheme in [ColorScheme.light, .dark] {
            let extreme = scheme == .dark ? 0xFFFFFF : 0x000000
            let normal = FrostedColor.tintOpacity(rgb: extreme, scheme: scheme, contrast: .standard)
            let increased = FrostedColor.tintOpacity(rgb: extreme, scheme: scheme, contrast: .increased)
            XCTAssertGreaterThanOrEqual(normal, 0.54)
            XCTAssertGreaterThan(increased, normal)
            let blue = FrostedColor.tintOpacity(rgb: LauncherAppearance.defaultRGB, scheme: scheme, contrast: .standard)
            XCTAssertEqual(blue, scheme == .dark ? 0.49 : 0.42, accuracy: 0.001)
        }
    }

    private func withStorage(_ body: (UserDefaults, URL) async throws -> Void) async throws {
        let suite = "LaunchSpaceTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let directory = URL.temporaryDirectory.appending(path: suite, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        try await body(defaults, directory.appending(path: "store/background.png"))
    }

    func testWallpaperToneAdaptsToPhotoAndAccessibility() {
        for scheme in [ColorScheme.light, .dark] {
            let dark = FrostedWallpaper.Tone(brightness: 0.15, scheme: scheme, contrast: .standard)
            let bright = FrostedWallpaper.Tone(brightness: 0.95, scheme: scheme, contrast: .standard)
            XCTAssertTrue(dark.whiteLabels)
            XCTAssertFalse(bright.whiteLabels)
            XCTAssertLessThan(dark.dimming, bright.dimming)
            XCTAssertLessThan(bright.dimming, scheme == .light ? 0.13 : 0.30)
            let accessible = FrostedWallpaper.Tone(brightness: 1, scheme: scheme, contrast: .increased)
            XCTAssertTrue(accessible.whiteLabels)
            XCTAssertGreaterThan(accessible.dimming, 0.60)
        }
    }

    func testFrostedFolderKeepsArtworkUnchangedExceptForEdgeShadow() async throws {
        try await withStorage { defaults, file in
            let model = LauncherAppearance(defaults: defaults, file: file)
            model.material = .frosted
            XCTAssertFalse(model.usesFrostedArtwork)
            model.background = .color
            XCTAssertTrue(model.usesFrostedArtwork)
            let shell = FolderShell(source: CGRect(x: 40, y: 80, width: 48, height: 48),
                                    destination: CGRect(x: 60, y: 50, width: 280, height: 140),
                                    radius: 28, progress: 1)
            for scheme in [ColorScheme.light, .dark] {
                let overlay = FolderBackdrop(appearance: model, shell: shell, expanded: true)
                    .frame(width: 400, height: 240)
                    .environment(\.launcherMaterial, .frosted)
                    .environment(\.colorScheme, scheme)
                let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(ImageRenderer(content: overlay).cgImage))
                let center = try XCTUnwrap(bitmap.colorAt(x: 200, y: 120))
                let outside = try XCTUnwrap(bitmap.colorAt(x: 5, y: 120))
                let edge = try XCTUnwrap(bitmap.colorAt(x: 55, y: 120))
                XCTAssertEqual(center.alphaComponent, 0, accuracy: 0.01)
                XCTAssertEqual(outside.alphaComponent, 0, accuracy: 0.01)
                XCTAssertGreaterThan(edge.alphaComponent, outside.alphaComponent)
            }
            model.material = .liquid
            XCTAssertFalse(model.usesFrostedArtwork)
        }
    }

    func testLiquidBackdropDoesNotInheritTheDefaultFrostedMaterial() async throws {
        try await withStorage { defaults, file in
            let model = LauncherAppearance(defaults: defaults, file: file)
            let backdrop = LauncherBackdrop(appearance: model, radius: 24)
            model.material = .liquid
            // The panel and the grid live under separate NSHostingViews.
            // The backdrop must match explicit Liquid Glass even when its
            // parent has the default frosted environment.
            @MainActor func pixels(_ inherited: LauncherMaterial) throws -> Data {
                let content = backdrop.frame(width: 180, height: 100)
                    .environment(\.launcherMaterial, inherited)
                    .environment(\.colorScheme, .light)
                let image = try XCTUnwrap(ImageRenderer(content: content).cgImage)
                return try XCTUnwrap(image.dataProvider?.data) as Data
            }
            XCTAssertEqual(try pixels(.frosted), try pixels(.liquid))
        }
    }

    func testLiquidFolderLeavesDistantBackgroundClearThroughoutTransition() async throws {
        try await withStorage { defaults, file in
            let model = LauncherAppearance(defaults: defaults, file: file)
            model.material = .liquid
            model.background = .color
            for progress: CGFloat in [0, 0.5, 1] {
                let shell = FolderShell(source: CGRect(x: 100, y: 100, width: 44, height: 44),
                                        destination: CGRect(x: 80, y: 60, width: 240, height: 120),
                                        radius: 20, progress: progress)
                let overlay = FolderBackdrop(appearance: model, shell: shell, expanded: progress > 0)
                    .frame(width: 400, height: 240)
                    .environment(\.launcherMaterial, .liquid)
                let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(ImageRenderer(content: overlay).cgImage))
                for x in [5, 395] {
                    XCTAssertEqual(try XCTUnwrap(bitmap.colorAt(x: x, y: 120)).alphaComponent, 0, accuracy: 0.01)
                }
            }
        }
    }

    func testPhotoFolderKeepsWallpaperVisibleThroughoutTransition() async throws {
        try await withStorage { defaults, file in
            let model = LauncherAppearance(defaults: defaults, file: file)
            model.material = .frosted
            model.background = .image
            let source = file.deletingLastPathComponent().deletingLastPathComponent().appending(path: "photo.png")
            let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 320, pixelsHigh: 200,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0))
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: source)
            try await model.importImage(source)
            @MainActor func render(progress: CGFloat, expanded: Bool) throws -> NSBitmapImageRep {
                let shell = FolderShell(source: CGRect(x: 30, y: 80, width: 40, height: 40),
                                        destination: CGRect(x: 60, y: 32, width: 200, height: 136),
                                        radius: 20, progress: progress)
                let overlay = FolderBackdrop(appearance: model, shell: shell, expanded: expanded)
                    .frame(width: 320, height: 200)
                    .environment(\.launcherMaterial, .frosted)
                return NSBitmapImageRep(cgImage: try XCTUnwrap(ImageRenderer(content: overlay).cgImage))
            }
            XCTAssertTrue(model.usesFrostedArtwork)
            let midway = try render(progress: 0.5, expanded: true)
            let open = try render(progress: 1, expanded: true)
            let closed = try render(progress: 0, expanded: false)
            XCTAssertEqual(try XCTUnwrap(midway.colorAt(x: 100, y: 100)).alphaComponent, 0)
            XCTAssertEqual(try XCTUnwrap(midway.colorAt(x: 300, y: 100)).alphaComponent, 0)
            XCTAssertEqual(try XCTUnwrap(open.colorAt(x: 220, y: 100)).alphaComponent, 0)
            XCTAssertEqual(try XCTUnwrap(open.colorAt(x: 5, y: 100)).alphaComponent, 0, accuracy: 0.01)
            XCTAssertEqual(try XCTUnwrap(closed.colorAt(x: 300, y: 100)).alphaComponent, 0)
        }
    }

    func testWallpaperSoftnessScalesWithPhotoSizeAndOrientation() {
        let sigma = FrostedWallpaper.sigma(width: 1440, height: 810)
        XCTAssertTrue((5...7).contains(sigma))
        XCTAssertEqual(sigma, FrostedWallpaper.sigma(width: 810, height: 1440))
        XCTAssertEqual(sigma * 2, FrostedWallpaper.sigma(width: 2880, height: 1620))
    }

    func testWallpaperBlursOnlyOnceAndKeepsOpaqueEdges() async throws {
        try await withStorage { _, file in
            let canvas = try XCTUnwrap(CGContext(data: nil, width: 400, height: 200, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            let store = WallpaperStore(file: file)
            let transparent = await store.prepare(try XCTUnwrap(canvas.makeImage()))
            let corner = try XCTUnwrap(NSBitmapImageRep(cgImage: transparent.image).colorAt(x: 0, y: 0))
            XCTAssertEqual(corner.alphaComponent, 1, accuracy: 0.01)
            XCTAssertEqual(transparent.brightness, 0.18, accuracy: 0.02)

            canvas.setFillColor(gray: 0, alpha: 1)
            canvas.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
            canvas.setFillColor(gray: 1, alpha: 1)
            canvas.fill(CGRect(x: 200, y: 0, width: 200, height: 200))
            let original = file.deletingLastPathComponent().deletingLastPathComponent().appending(path: "edge.png")
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(canvas.makeImage()))
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: original)
            let first = try await store.save(original)
            let restored = try await store.load(file, bookmark: nil).wallpaper
            func red(_ image: CGImage, _ x: Int) throws -> CGFloat {
                try XCTUnwrap(NSBitmapImageRep(cgImage: image).colorAt(x: x, y: 100)?.usingColorSpace(.sRGB)).redComponent
            }
            XCTAssertEqual(first.brightness, 0.5, accuracy: 0.02)
            XCTAssertEqual(try red(first.image, 0), 0, accuracy: 0.01)
            XCTAssertEqual(try red(first.image, 399), 1, accuracy: 0.01)
            XCTAssertTrue((0.1...0.9).contains(try red(first.image, 200)))
            XCTAssertEqual(try red(first.image, 201), try red(restored.image, 201), accuracy: 0.01)
            let saved = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: file))?.cgImage)
            XCTAssertEqual(try red(saved, 200), 1, accuracy: 0.01)
        }
    }

    func testPastelPaletteKeepsExistingColorChoices() async throws {
        XCTAssertEqual(Set(LauncherAppearance.recommendedRGB).count, 6)
        XCTAssertEqual(LauncherAppearance.defaultRGB, LauncherAppearance.recommendedRGB.first)
        for rgb in LauncherAppearance.recommendedRGB {
            let channels = [rgb >> 16, rgb >> 8 & 255, rgb & 255]
            XCTAssertTrue(channels.allSatisfy { $0 >= 150 })
        }
        try await withStorage { defaults, file in
            let model = LauncherAppearance(defaults: defaults, file: file)
            model.rgb = 0x668BC4
            XCTAssertEqual(LauncherAppearance(defaults: defaults, file: file).rgb, 0x668BC4)
        }
    }

    func testWallpaperAccessIsSpecificToPermissionFailuresAndOneFile() {
        XCTAssertTrue(WallpaperStore.needsPermission(CocoaError(.fileReadNoPermission)))
        XCTAssertTrue(WallpaperStore.needsPermission(POSIXError(.EPERM)))
        XCTAssertTrue(WallpaperStore.needsPermission(NSError(domain: "test", code: 2,
            userInfo: [NSUnderlyingErrorKey: POSIXError(.EACCES)])))
        XCTAssertFalse(WallpaperStore.needsPermission(CocoaError(.fileReadCorruptFile)))
        XCTAssertFalse(WallpaperStore.needsPermission(CocoaError(.fileReadNoSuchFile)))
        let expected = URL(filePath: "/Photos/wall.jpg")
        XCTAssertTrue(WallpaperStore.matches(URL(filePath: "/Photos/./wall.jpg"), expected))
        XCTAssertFalse(WallpaperStore.matches(URL(filePath: "/Other/wall.jpg"), expected))
        XCTAssertFalse(WallpaperStore.matches(expected.deletingLastPathComponent(), expected))
    }

    func testReadOnlyBookmarkRestoresImageWithoutImportingACopy() async throws {
        try await withStorage { _, file in
            let original = file.deletingLastPathComponent().deletingLastPathComponent().appending(path: "wall.png")
            let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 16,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0))
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: original)
            let grant = try await WallpaperStore(file: file).authorize(original)
            var stale = false
            let resolved = try URL(resolvingBookmarkData: grant.bookmark, options: [.withSecurityScope, .withoutUI],
                                   relativeTo: nil, bookmarkDataIsStale: &stale)
            XCTAssertTrue(WallpaperStore.matches(resolved, original))
            let read = try await WallpaperStore(file: file).load(original, bookmark: grant.bookmark)
            XCTAssertEqual(read.wallpaper.image.width, 32)
            XCTAssertEqual(read.wallpaper.image.height, 16)
            XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        }
    }

    func testStartsFrostedAndPreservesExplicitMaterialAndBackground() async throws {
        try await withStorage { defaults, file in
            let model = LauncherAppearance(defaults: defaults, file: file)
            XCTAssertEqual(LauncherMaterial.allCases, [.frosted, .liquid])
            XCTAssertEqual(model.material, .frosted)
            XCTAssertEqual(model.background, .none)
            XCTAssertEqual(model.source, .builtIn)
            XCTAssertFalse(model.hasCustomImage)
            XCTAssertEqual(model.rgb, LauncherAppearance.defaultRGB)
            model.material = .frosted
            model.background = .color
            for rgb in [0, 0x9C3065, 0xFFFFFF] {
                model.color = LauncherAppearance.color(rgb)
                XCTAssertEqual(LauncherAppearance(defaults: defaults, file: file).rgb, rgb)
            }
            model.material = .liquid
            let restored = LauncherAppearance(defaults: defaults, file: file)
            XCTAssertEqual(restored.background, .color)
            XCTAssertEqual(restored.material, .liquid)
            XCTAssertEqual(restored.rgb, 0xFFFFFF)
        }
    }

    func testBundledWallpaperTracksThemeWithoutDesktopAccessOrCustomFile() async throws {
        try await withStorage { defaults, file in
            let model = LauncherAppearance(defaults: defaults, file: file)
            model.background = .image
            XCTAssertEqual(LauncherAppearance.builtInURL(for: .light)?.lastPathComponent, "Rice-Paddy-light.jpg")
            XCTAssertEqual(LauncherAppearance.builtInURL(for: .dark)?.lastPathComponent, "Yosemite-3-dark.jpg")
            model.refresh(on: nil, scheme: .light)
            for _ in 0..<150 where model.isLoading { try await Task.sleep(for: .milliseconds(20)) }
            let light = try XCTUnwrap(model.picture)
            XCTAssertTrue(model.usesFrostedArtwork)
            model.refresh(on: nil, scheme: .dark)
            XCTAssertNotNil(model.picture)
            for _ in 0..<150 where model.isLoading { try await Task.sleep(for: .milliseconds(20)) }
            let dark = try XCTUnwrap(model.picture)
            XCTAssertNotEqual(light.brightness, dark.brightness)
            XCTAssertNil(model.authorizationURL)
            XCTAssertFalse(model.unavailable)
            XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))

            model.source = .desktop
            XCTAssertEqual(LauncherAppearance(defaults: defaults, file: file).source, .desktop)
            model.source = .builtIn
            XCTAssertEqual(LauncherAppearance(defaults: defaults, file: file).source, .builtIn)
            model.refresh(on: nil, scheme: .light)
            XCTAssertFalse(model.isLoading)
            XCTAssertTrue(model.picture?.image === light.image)
            model.refresh(on: nil, scheme: .dark)
            XCTAssertTrue(model.picture?.image === dark.image)
            for _ in 0..<150 where model.isLoading { try await Task.sleep(for: .milliseconds(20)) }
            XCTAssertEqual(model.picture?.brightness, dark.brightness)
        }
    }

    func testImportSurvivesSourceRemovalAndRejectsCorruptReplacement() async throws {
        try await withStorage { defaults, file in
            let model = LauncherAppearance(defaults: defaults, file: file)
            model.material = .frosted
            model.background = .image
            let original = file.deletingLastPathComponent().deletingLastPathComponent().appending(path: "test.png")
            let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 3840, pixelsHigh: 1920,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0))
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: original)
            try await model.importImage(original)
            XCTAssertTrue(model.usesFrostedArtwork)
            XCTAssertTrue(model.hasCustomImage)
            XCTAssertEqual(model.source, .custom)
            XCTAssertEqual(model.picture?.image.width, 1920)
            XCTAssertEqual(model.picture?.image.height, 960)
            let copy = try Data(contentsOf: file)
            try Data("invalid".utf8).write(to: original)
            do {
                try await model.importImage(original)
                XCTFail("Invalid data must not replace the stored image")
            } catch {
                XCTAssertFalse(model.isImporting)
            }
            XCTAssertEqual(try Data(contentsOf: file), copy)
            try FileManager.default.removeItem(at: original)
            let restored = LauncherAppearance(defaults: defaults, file: file)
            XCTAssertEqual(restored.material, .frosted)
            XCTAssertEqual(restored.background, .image)
            XCTAssertEqual(restored.source, .custom)
            restored.refresh(on: nil)
            for _ in 0..<100 where restored.isLoading { try await Task.sleep(for: .milliseconds(20)) }
            XCTAssertEqual(restored.picture?.image.width, 1920)
            XCTAssertFalse(restored.unavailable)
            restored.source = .desktop
            restored.refresh(on: nil)
            XCTAssertTrue(restored.unavailable)
            XCTAssertFalse(restored.usesFrostedArtwork)
            XCTAssertNil(restored.picture)
            XCTAssertTrue(restored.hasCustomImage)
        }
    }

    func testUnavailableDesktopFallsBackAndDoesNotLeakIntoOtherModes() async throws {
        try await withStorage { defaults, file in
            let model = LauncherAppearance(defaults: defaults, file: file)
            model.material = .frosted
            model.background = .image
            model.source = .desktop
            model.refresh(on: nil)
            XCTAssertTrue(model.unavailable)
            XCTAssertFalse(model.isLoading)
            model.background = .none
            model.refresh(on: nil)
            XCTAssertFalse(model.unavailable)
            XCTAssertNil(model.picture)
            XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        }
    }
}
