//
//  GridItem.swift
//  OrbitPad
//
//  A single cell of the page grid: either a loose app or a folder of apps.
//

import Foundation

enum GridItem: Codable, Identifiable, Hashable {
    case app(AppItem)
    case folder(FolderItem)

    var id: String {
        switch self {
        case .app(let app):     return "app:\(app.id)"
        case .folder(let folder): return "folder:\(folder.id.uuidString)"
        }
    }

    var displayName: String {
        switch self {
        case .app(let app):     return app.displayName
        case .folder(let folder): return folder.name
        }
    }

    /// Invisible slots still participate in page and row geometry.
    var isVacant: Bool {
        switch self {
        case .app(let app): app.isHidden
        case .folder(let folder): folder.children.allSatisfy(\.isHidden)
        }
    }

    var isFolder: Bool {
        if case .folder = self { return true }
        return false
    }

    /// Extract the underlying app if this slot is a loose app.
    var app: AppItem? {
        if case .app(let app) = self { return app }
        return nil
    }

    /// Extract the underlying folder if this slot is a folder.
    var folder: FolderItem? {
        if case .folder(let folder) = self { return folder }
        return nil
    }
}
