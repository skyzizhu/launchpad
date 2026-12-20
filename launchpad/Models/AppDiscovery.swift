import Foundation

struct AppHighlights: Equatable {
    static let frequentLimit = 5

    var pinned: [AppItem] = []
    var recent: [AppItem] = []
    var frequent: [AppItem] = []
    var newIDs: Set<String> = []

    func forHeader(showFrequentApps: Bool) -> Self {
        guard !showFrequentApps else { return self }
        var visible = self
        visible.frequent = []
        return visible
    }
}

/// Local aggregates only. Never export usage with the user's page layout.
struct AppDiscovery: Codable, Equatable {
    private struct Usage: Codable, Equatable {
        var score: Double
        var lastLaunch: Date

        func weight(at now: Date) -> Double {
            score * exp2(-max(0, now.timeIntervalSince(lastLaunch)) / (14 * 86400))
        }
    }

    private var usage: [String: Usage] = [:]
    private var discoveries: [String: Date] = [:]
    private static let key = "LaunchSpace.discovery.v1"

    static func load(from defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: key),
              let saved = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return saved
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }

    mutating func discover(_ additions: [AppItem], now: Date = .now) {
        for app in additions where !app.isSystemApp && !app.isHidden && usage[app.id] == nil {
            if discoveries[app.id] == nil { discoveries[app.id] = now }
        }
    }

    mutating func launched(_ id: String, now: Date = .now) {
        discoveries.removeValue(forKey: id)
        // Workspace and openApplication can report the same successful launch.
        if let prior = usage[id], (0..<3).contains(now.timeIntervalSince(prior.lastLaunch)) { return }
        usage[id] = Usage(score: (usage[id]?.weight(at: now) ?? 0) + 1, lastLaunch: now)
    }

    mutating func retain(visibleIDs: Set<String>, now: Date = .now) {
        discoveries = discoveries.filter { visibleIDs.contains($0.key) && now.timeIntervalSince($0.value) < 7 * 86400 }
        usage = usage.filter { visibleIDs.contains($0.key) && $0.value.weight(at: now) > 0.01 }
    }

    func highlights(in apps: [String: AppItem], pinnedIDs: [String] = [], now: Date = .now) -> AppHighlights {
        let pinned = pinnedIDs.compactMap { apps[$0] }.filter { !$0.isHidden }
        let excluded = Set(pinnedIDs)
        let recent = discoveries.compactMap { id, date -> (app: AppItem, date: Date)? in
            guard let app = apps[id], !app.isSystemApp, !app.isHidden else { return nil }
            return (app, date)
        }.sorted { a, b in
            if a.date != b.date { return a.date > b.date }
            return CatalogOrder.older(.app(b.app), .app(a.app))
        }.map(\.app)
        // Compute the decayed score only once per candidate, outside the sort.
        let frequent = usage.compactMap { id, record -> (app: AppItem, weight: Double, last: Date)? in
            guard !excluded.contains(id), discoveries[id] == nil,
                  let app = apps[id], !app.isHidden else { return nil }
            let weight = record.weight(at: now)
            guard weight >= 1.25 else { return nil }
            return (app, weight, record.lastLaunch)
        }.sorted { a, b in
            if a.weight != b.weight { return a.weight > b.weight }
            return a.last != b.last ? a.last > b.last : a.app.id < b.app.id
        }
        let latest = recent.lazy.filter { !excluded.contains($0.id) }.prefix(5)
        return AppHighlights(pinned: pinned, recent: Array(latest),
                             frequent: frequent.prefix(AppHighlights.frequentLimit).map(\.app),
                             newIDs: Set(recent.map(\.id)))
    }
}

enum CatalogOrder {
    static func older(_ lhs: GridItem, _ rhs: GridItem) -> Bool {
        func date(_ item: GridItem) -> Date {
            item.app?.installedAt ?? item.folder?.children.compactMap(\.installedAt).min() ?? .distantPast
        }
        let a = date(lhs), b = date(rhs)
        if a != b { return a < b }
        // Keep newly created groups ahead of their overflow on equal dates.
        if lhs.isFolder != rhs.isFolder { return lhs.isFolder }
        let order = lhs.displayName.localizedStandardCompare(rhs.displayName)
        return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
    }
}
