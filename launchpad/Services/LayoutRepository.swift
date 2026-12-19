//
//  LayoutRepository.swift
//  OrbitPad
//
//  Persists the user's page/folder arrangement as JSON in Application Support.
//  Only committed layouts enter the serial writer, never drag previews.
//

import Foundation
import OSLog

final class LayoutRepository: Sendable {
    static let shared = LayoutRepository()

    private struct UnsupportedVersion: LocalizedError {
        let version: Int
        var errorDescription: String? { AppSettings.currentFormat(.layoutTooNew, version) }
    }

    private let fileURL: URL
    private let queue = DispatchQueue(label: "LaunchSpace.layout", qos: .utility)
    private let log = Logger(subsystem: "LaunchSpace", category: "Layout")

    init(directory: URL? = nil) {
        let fm = FileManager.default
        let supportDirectory = (try? fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? fm.temporaryDirectory
        let dir = directory ?? supportDirectory.appending(path: "LaunchSpace", directoryHint: .isDirectory)
        let legacyFileURL = supportDirectory
            .appending(path: "OrbitPad", directoryHint: .isDirectory)
            .appending(path: "layout.json", directoryHint: .notDirectory)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let fileURL = dir.appending(path: "layout.json", directoryHint: .notDirectory)
        if directory == nil, !fm.fileExists(atPath: fileURL.path), fm.fileExists(atPath: legacyFileURL.path) {
            try? fm.copyItem(at: legacyFileURL, to: fileURL)
        }
        self.fileURL = fileURL
    }

    func load() async throws -> LayoutState {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [fileURL] in
                do {
                    let state = try JSONDecoder().decode(LayoutState.self, from: Data(contentsOf: fileURL))
                    guard state.version <= LayoutState.currentVersion else {
                        throw UnsupportedVersion(version: state.version)
                    }
                    continuation.resume(returning: state)
                } catch CocoaError.fileReadNoSuchFile {
                    continuation.resume(returning: .empty)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Enqueue snapshots in caller order, without an unstructured task or a
    /// delay that could lose the final drag when the user quits immediately.
    func save(_ state: LayoutState) {
        queue.async { [self] in
            do { try write(state) }
            catch { log.error("Failed to save launcher layout: \(error.localizedDescription)") }
        }
    }

    func saveImmediately(_ state: LayoutState) async throws {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                continuation.resume(with: Result { try write(state) })
            }
        }
    }

    private func write(_ state: LayoutState) throws {
        try JSONEncoder().encode(state).write(to: fileURL, options: .atomic)
    }

    func flush() {
        queue.sync {}
    }
}
