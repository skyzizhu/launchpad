//
//  LauncherService.swift
//  OrbitPad
//
//  Launches apps and moves removable apps to Trash.
//

import AppKit
import Foundation
import UniformTypeIdentifiers

enum LauncherError: LocalizedError {
    case launchFailed(URL, underlying: String)
    case trashFailed(URL)
    case trashForbiddenSystem(URL)

    var errorDescription: String? {
        switch self {
        case .launchFailed(let url, let underlying):
            return AppSettings.currentFormat(.launchFailed, url.lastPathComponent, underlying)
        case .trashFailed(let url):
            return AppSettings.currentFormat(.trashFailed, url.lastPathComponent)
        case .trashForbiddenSystem(let url):
            return AppSettings.currentFormat(.trashForbiddenSystem, url.lastPathComponent)
        }
    }
}

struct LauncherService {
    // Launch Services can display a modal Finder error before its completion
    // handler runs. A saved URL may have disappeared since the last scan.
    private static func exists(_ url: URL) -> Bool {
        url.isFileURL && FileManager.default.fileExists(atPath: url.path)
    }

    /// Open the app at the given URL; throws on failure.
    static func launch(url: URL) async throws {
        guard exists(url) else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSURLErrorKey: url])
        }
        let configuration = NSWorkspace.OpenConfiguration()
        do {
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        } catch {
            throw LauncherError.launchFailed(url, underlying: error.localizedDescription)
        }
    }

    /// Reveal the bundle in Finder.
    static func showInFinder(_ url: URL) {
        guard exists(url) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Check the target as well as the public entry point before moving anything.
    @MainActor
    static func moveToTrash(_ url: URL) async throws {
        guard exists(url) else { throw LauncherError.trashFailed(url) }
        if AppItem.isSystemBundle(url, identifier: Bundle(url: url)?.bundleIdentifier,
                                  resolved: url.resolvingSymlinksInPath()) {
            throw LauncherError.trashForbiddenSystem(url)
        }
        // This API does not grant sandbox access to an app found by scanning.
        let moved = try await NSWorkspace.shared.recycle([url])
        guard !moved.isEmpty else {
            throw LauncherError.trashFailed(url)
        }
    }
}

/// Pin the confirmation to the original bundle, even if an updater replaces
/// it or a scan changes the catalog while the system picker is open.
@MainActor
final class TrashRequest: NSObject, NSOpenSavePanelDelegate {
    let app: AppItem
    private let device: NSNumber
    private let inode: NSNumber

    init?(_ app: AppItem) {
        let url = app.bundleURL
        guard !app.isSystemApp, !app.isHidden, url.isFileURL,
              url.pathExtension.lowercased() == "app",
              !AppItem.isSystemBundle(url, identifier: app.bundleIdentifier,
                                      resolved: url.resolvingSymlinksInPath()),
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let device = attributes[.systemNumber] as? NSNumber,
              let inode = attributes[.systemFileNumber] as? NSNumber else { return nil }
        self.app = app
        self.device = device
        self.inode = inode
    }

    func matches(_ url: URL) -> Bool {
        guard url.isFileURL, url.standardizedFileURL.path == app.bundleURL.standardizedFileURL.path,
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else { return false }
        return attributes[.systemNumber] as? NSNumber == device && attributes[.systemFileNumber] as? NSNumber == inode
    }

    static func needsAccess(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain {
            if ns.code == NSUserCancelledError { return false }
            if ns.code == NSFileWriteNoPermissionError || ns.code == NSFileReadNoPermissionError { return true }
        }
        if ns.domain == NSPOSIXErrorDomain, ns.code == Int(EPERM) || ns.code == Int(EACCES) { return true }
        guard let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError else { return false }
        return needsAccess(underlying)
    }

    func panel(_ sender: Any, shouldEnable url: URL) -> Bool {
        if url.pathExtension.lowercased() == "app" { return matches(url) }
        return url.hasDirectoryPath
    }

    func selectBundle(in window: NSWindow, settings: AppSettings) async throws -> URL {
        let panel = NSOpenPanel()
        panel.directoryURL = app.bundleURL.deletingLastPathComponent()
        panel.allowedContentTypes = [.applicationBundle]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = false
        panel.delegate = self
        panel.message = settings.format(.trashGrantPrompt, app.bundleURL.lastPathComponent)
        panel.prompt = settings.text(.moveToTrash)
        guard await panel.beginSheetModal(for: window) == .OK, let selected = panel.url else {
            throw CocoaError(.userCancelled)
        }
        return selected
    }

    func perform(requestAccess: () async throws -> URL,
                 recycle: (URL) async throws -> Void) async throws {
        guard matches(app.bundleURL) else { throw LauncherError.trashFailed(app.bundleURL) }
        do {
            try await recycle(app.bundleURL)
        } catch where Self.needsAccess(error) {
            // NSOpenPanel starts security-scoped access. Do not save a bookmark
            // or request write access to the containing Applications directory.
            let selected = try await requestAccess()
            defer { selected.stopAccessingSecurityScopedResource() }
            guard matches(selected) else { throw LauncherError.trashFailed(app.bundleURL) }
            try await recycle(selected)
        }
    }
}
