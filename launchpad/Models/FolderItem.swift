//
//  FolderItem.swift
//  OrbitPad
//
//  A user-created folder that holds apps (no nested folders in v1).
//

import Foundation

struct FolderItem: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var children: [AppItem]

    init(id: UUID = UUID(), name: String = AppSettings.currentText(.folderPlaceholder), children: [AppItem] = []) {
        self.id = id
        self.name = name
        self.children = children
    }

    static let maxChildren = 36
    var isFull: Bool { children.count >= Self.maxChildren }
}
