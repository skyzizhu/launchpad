//
//  LayoutRepository.swift
//  OrbitPad
//
//  Persists the user's page/folder arrangement as JSON in Application Support.
//  Writes are debounced so drag operations don't hammer the disk.
//

import Foundation

actor LayoutRepository {
    static let shared = LayoutRepository()

    private let fileURL: URL
    private var pendingSave: Task<Void, Never>?

    init() {
        let fm = FileManager.default
        let supportDirectory = (try? fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = supportDirectory.appendingPathComponent("LaunchSpace", isDirectory: true)
        let legacyFileURL = supportDirectory
            .appendingPathComponent("OrbitPad", isDirectory: true)
            .appendingPathComponent("layout.json", isDirectory: false)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let fileURL = dir.appendingPathComponent("layout.json", isDirectory: false)
        if !fm.fileExists(atPath: fileURL.path), fm.fileExists(atPath: legacyFileURL.path) {
            try? fm.copyItem(at: legacyFileURL, to: fileURL)
        }
        self.fileURL = fileURL
    }

    /// Synchronous read of the on-disk layout, or an empty layout if none.
    func load() -> LayoutState {
        guard let data = try? Data(contentsOf: fileURL),
              let state = try? JSONDecoder().decode(LayoutState.self, from: data) else {
            return .empty
        }
        return state
    }

    /// Debounced save: coalesce rapid writes within 400ms.
    func save(_ state: LayoutState) {
        pendingSave?.cancel()
        let snapshot = state
        pendingSave = Task { [fileURL] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: fileURL, options: .atomic)
            }
        }
    }

    /// Persist immediately for explicit user operations such as import/reset.
    func saveImmediately(_ state: LayoutState) throws {
        pendingSave?.cancel()
        pendingSave = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(state)
        try data.write(to: fileURL, options: .atomic)
    }

    func location() -> URL {
        fileURL
    }
}
