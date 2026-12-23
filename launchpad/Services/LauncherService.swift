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
    case trashInUse(URL)
    case trashReadOnly(URL)
    case trashAutomationDenied
    case trashServiceUnavailable

    var errorDescription: String? {
        switch self {
        case .launchFailed(let url, let underlying):
            return AppSettings.currentFormat(.launchFailed, url.lastPathComponent, underlying)
        case .trashFailed(let url):
            return AppSettings.currentFormat(.trashFailed, url.lastPathComponent)
        case .trashInUse(let url):
            return AppSettings.currentFormat(.trashInUse, url.deletingPathExtension().lastPathComponent)
        case .trashReadOnly(let url):
            return AppSettings.currentFormat(.trashReadOnly, url.deletingPathExtension().lastPathComponent)
        case .trashAutomationDenied:
            return AppSettings.currentText(.trashAutomationDenied)
        case .trashServiceUnavailable:
            return AppSettings.currentText(.trashServiceUnavailable)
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

    /// The bundled service runs as the current user and rechecks the confirmed
    /// file identity before calling the system Trash API.
    @MainActor
    static func moveToTrash(_ target: TrashTarget) async throws {
        let data = try JSONEncoder().encode(target)
        let connection = LauncherHelperConnection.connection()
        connection.resume()
        defer { connection.invalidate() }
        let result: TrashResult = await withCheckedContinuation { continuation in
            let proxy = connection.remoteObjectProxyWithErrorHandler { _ in
                continuation.resume(returning: .unavailable)
            } as? LauncherHelperProtocol
            guard let proxy else {
                continuation.resume(returning: .unavailable)
                return
            }
            proxy.recycleApplication(data) { raw in
                continuation.resume(returning: TrashResult(rawValue: raw) ?? .failed)
            }
        }
        switch result {
        case .moved: return
        case .cancelled: throw CocoaError(.userCancelled)
        case .denied: throw CocoaError(.fileWriteNoPermission)
        case .inUse: throw LauncherError.trashInUse(target.url)
        case .readOnly: throw LauncherError.trashReadOnly(target.url)
        case .automationDenied: throw LauncherError.trashAutomationDenied
        case .unavailable: throw LauncherError.trashServiceUnavailable
        case .rejected, .failed: throw LauncherError.trashFailed(target.url)
        }
    }
}

struct TrashRequest {
    let app: AppItem
    let target: TrashTarget

    init?(_ app: AppItem) {
        guard app.canMoveToTrash,
              let target = TrashTarget(url: app.bundleURL, identifier: app.bundleIdentifier) else { return nil }
        self.app = app
        self.target = target
    }
}
