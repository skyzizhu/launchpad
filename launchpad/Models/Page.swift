//
//  Page.swift
//  OrbitPad
//
//  One screen of the launcher. Capacity is decided at render time based on
//  screen size, so storage only keeps an ordered list of slots.
//

import Foundation

struct Page: Codable, Identifiable, Hashable {
    var id: UUID
    var items: [GridItem]

    init(id: UUID = UUID(), items: [GridItem] = []) {
        self.id = id
        self.items = items
    }

    var count: Int { items.count }
    subscript(index: Int) -> GridItem? {
        get { items.indices.contains(index) ? items[index] : nil }
        set {
            guard let newValue, items.indices.contains(index) else {
                if newValue == nil { items.remove(at: index) }
                return
            }
            items[index] = newValue
        }
    }
}
