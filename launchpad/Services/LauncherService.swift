//
//  LauncherService.swift
//  OrbitPad
//
//  Launches apps and moves removable apps to Trash.
//

import AppKit
import Foundation

enum LauncherError: LocalizedError {
    case launchFailed(URL, underlying: String)
    case trashFailed(URL)
    case trashForbiddenSystem(URL)

    var errorDescription: String? {
        switch self {
        case .launchFailed(let url, let underlying):
            return "Failed to launch \(url.lastPathComponent). \(underlying)"
        case .trashFailed(let url):
            return "Failed to move \(url.lastPathComponent) to Trash."
        case .trashForbiddenSystem(let url):
            return "\(url.lastPathComponent) is a system app and cannot be removed."
        }
    }
}

struct LauncherService {
    /// Open the app at the given URL; throws on failure.
    static func launch(url: URL) async throws {
        let configuration = NSWorkspace.OpenConfiguration()
        do {
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        } catch {
            throw LauncherError.launchFailed(url, underlying: error.localizedDescription)
        }
    }

    /// Reveal the bundle in Finder.
    static func showInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Move a non-system bundle to Trash. Refuses /System paths.
    @discardableResult
    static func moveToTrash(_ url: URL) throws -> URL? {
        if url.path.hasPrefix("/System/") {
            throw LauncherError.trashForbiddenSystem(url)
        }
        var resultURL: NSURL?
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: &resultURL)
            return resultURL as URL?
        } catch {
            throw LauncherError.trashFailed(url)
        }
    }
}
