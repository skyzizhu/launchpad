import SwiftUI

enum LaunchpadMode: Equatable {
    case home
    case openingFolder(UUID)
    case folder(UUID)
    case closingFolder(UUID)
}

enum FolderHeroCoordinateSpace {
    static let name = "OrbitPadFolderHeroCoordinateSpace"
}

@MainActor
final class FolderFrameStore {
    var values: [UUID: CGRect] = [:]
}

extension EnvironmentValues {
    @Entry var folderFrameStore: FolderFrameStore?
}

/// The folder can close before expansion finishes, and the same folder can
/// reopen before the previous animation completes. Only the latest token wins.
@MainActor @Observable
final class FolderPresentation {
    let frames = FolderFrameStore()
    var preparedID: UUID?
    var sourceFrame: CGRect?
    private(set) var mode: LaunchpadMode = .home
    private(set) var homeHidden = false
    @ObservationIgnored private var generation = 0

    var transitioning: Bool {
        switch mode {
        case .openingFolder, .closingFolder: true
        case .home, .folder: false
        }
    }

    func frame(for id: UUID) -> CGRect? { sourceFrame ?? frames.values[id] }

    func beginOpening(_ id: UUID) -> Bool {
        guard mode == .home else { return false }
        generation += 1
        sourceFrame = frames.values[id]
        preparedID = id
        mode = .openingFolder(id)
        return true
    }

    func expansionToken(for id: UUID) -> Int? {
        guard mode == .openingFolder(id), !homeHidden else { return nil }
        return generation
    }

    func expand() { homeHidden = true }

    func finishOpening(_ id: UUID, token: Int) {
        guard generation == token, mode == .openingFolder(id) else { return }
        mode = .folder(id)
    }

    var isClosing: Bool {
        if case .closingFolder = mode { return true }
        return false
    }

    @discardableResult
    func beginClosing(_ id: UUID) -> Int {
        generation += 1
        mode = .closingFolder(id)
        return generation
    }

    func collapse() { homeHidden = false }

    func canFinishClosing(_ token: Int) -> Bool {
        generation == token && isClosing
    }

    func reset() {
        generation += 1
        mode = .home
        homeHidden = false
        sourceFrame = nil
    }
}
