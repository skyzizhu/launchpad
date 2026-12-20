import Foundation

enum DockShortcutStatus: Int {
    case available, saved, pinned, otherCopy, needsInstall, unavailable
}

enum DockShortcutAction: Int {
    case check, add, replaceOtherCopy
}

/// Only the containing app can be pinned. The XPC interface never accepts URLs,
/// preference keys, tile dictionaries or commands from a caller.
struct DockShortcut {
    typealias Tile = [String: Any]
    static let identifier = "com.iashes.launchpad"
    let app: URL

    static func isInstalled(_ url: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let path = url.standardizedFileURL.path
        return url.isFileURL && url.pathExtension == "app" &&
            (path.hasPrefix("/Applications/") || path.hasPrefix(home.appendingPathComponent("Applications").path + "/"))
    }

    private func matchesPath(_ tile: Tile) -> Bool {
        guard let data = tile["tile-data"] as? Tile,
              let file = data["file-data"] as? Tile,
              let string = file["_CFURLString"] as? String else { return false }
        let url = string.hasPrefix("/") ? URL(fileURLWithPath: string) : URL(string: string)
        return url?.isFileURL == true && url?.standardizedFileURL.path == app.standardizedFileURL.path
    }

    private func matchesID(_ tile: Tile) -> Bool {
        (tile["tile-data"] as? Tile)?["bundle-identifier"] as? String == Self.identifier
    }

    func status(in tiles: [Tile], fixed: [Tile] = []) -> DockShortcutStatus {
        if fixed.contains(where: matchesPath) { return .pinned }
        // A manual drag can supply a bookmarked tile alongside our earlier
        // saved entry. Prefer confirmation for this path regardless of order.
        var saved = false
        for tile in tiles where matchesPath(tile) {
            if (tile["tile-data"] as? Tile)?["book"] != nil { return .pinned }
            saved = true
        }
        if saved { return .saved }
        if fixed.contains(where: matchesID) { return .unavailable }
        let copies = tiles.filter(matchesID)
        guard copies.count <= 1 else { return .unavailable }
        return copies.isEmpty ? .available : .otherCopy
    }

    /// Check the current list again even when the UI previously offered a
    /// replacement. Never replace another copy on an automatic request.
    func updating(_ tiles: [Tile], action: DockShortcutAction) -> [Tile]? {
        let state = status(in: tiles)
        guard (action == .add && state == .available) ||
              (action == .replaceOtherCopy && state == .otherCopy) else { return nil }
        let data: Tile = [
            "bundle-identifier": Self.identifier,
            "file-label": app.deletingPathExtension().lastPathComponent,
            "file-type": 41,
            "file-data": ["_CFURLString": app.absoluteString, "_CFURLStringType": 15] as Tile
        ]
        var tile: Tile = ["tile-type": "file-tile", "tile-data": data]
        var result = tiles
        if action == .replaceOtherCopy {
            let matches = tiles.indices.filter { matchesID(tiles[$0]) }
            guard matches.count == 1, let index = matches.first else { return nil }
            tile["GUID"] = tiles[index]["GUID"]
            result[index] = tile
        } else {
            result.append(tile)
        }
        return result
    }
}
