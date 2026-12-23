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
    enum LaunchSource {
        case launcher, search, workspace

        var points: Double {
            switch self {
            case .launcher: 1
            case .search: 1.2
            case .workspace: 0.5
            }
        }
    }

    // Opening a document can start these tools without a direct app choice.
    private static let manualOnly: Set<String> = [
        "com.apple.archiveutility", "com.apple.DiskImageMounter", "com.apple.ProblemReporter",
        "com.apple.installer", "com.apple.Installer-Progress", "com.apple.IPAInstaller",
        "com.apple.AutomatorInstaller"
    ]
    private static let frequentThreshold = 2.5

    private struct Usage: Codable, Equatable {
        var score: Double
        var lastLaunch: Date
        // Absent on old records, whose launches were all equally weighted.
        var lastLaunchPoints: Double?

        func weight(at now: Date) -> Double {
            score * exp2(-max(0, now.timeIntervalSince(lastLaunch)) / (14 * 86400))
        }
    }

    private var usage: [String: Usage] = [:]
    private var discoveries: [String: Date] = [:]
    private static let key = "LaunchSpace.discovery.v1"

    var hasNewApps: Bool { !discoveries.isEmpty }

    static func load(from defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: key),
              var saved = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        // Older builds could flag the installed launcher after running from Xcode.
        saved.clearNewMarker(for: AppItem.launcherID)
        saved.usage.removeValue(forKey: AppItem.launcherID)
        // Old helper scores cannot distinguish a direct launch from file handling.
        for id in manualOnly where saved.usage[id]?.lastLaunchPoints == nil {
            saved.usage.removeValue(forKey: id)
        }
        return saved
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }

    mutating func discover(_ additions: [AppItem], now: Date = .now) {
        for app in additions where !app.isSystemApp && !app.isHidden
            && !app.isLauncher && usage[app.id] == nil {
            if discoveries[app.id] == nil { discoveries[app.id] = now }
        }
    }

    /// Returning to a running app clears the badge without counting a new launch.
    @discardableResult
    mutating func clearNewMarker(for id: String) -> Bool {
        discoveries.removeValue(forKey: id) != nil
    }

    @discardableResult
    mutating func launched(_ id: String, source: LaunchSource = .launcher, now: Date = .now) -> Bool {
        guard id != AppItem.launcherID else { return false }
        let cleared = clearNewMarker(for: id)
        if source == .workspace && Self.manualOnly.contains(id) { return cleared }
        let points = source.points
        var score = points
        if var prior = usage[id] {
            let elapsed = now.timeIntervalSince(prior.lastLaunch)
            guard elapsed >= 0 else { return cleared }
            if elapsed < 3 {
                // Workspace may report the same open before the launcher succeeds.
                // Keep the stronger credit once, regardless of callback order.
                let previous = prior.lastLaunchPoints ?? 1
                if points > previous {
                    prior.score += points - previous
                    prior.lastLaunchPoints = points
                    usage[id] = prior
                    return true
                }
                return cleared
            }
            score += prior.weight(at: now)
            if elapsed < 14 * 86400 && !Calendar.current.isDate(prior.lastLaunch, inSameDayAs: now) {
                score += 0.6
            }
        }
        usage[id] = Usage(score: score, lastLaunch: now, lastLaunchPoints: points)
        return true
    }

    mutating func retain(visibleIDs: Set<String>, now: Date = .now) {
        discoveries = discoveries.filter { visibleIDs.contains($0.key) && now.timeIntervalSince($0.value) < 7 * 86400 }
        usage = usage.filter { visibleIDs.contains($0.key) && $0.value.weight(at: now) > 0.01 }
    }

    func highlights(in apps: [String: AppItem], pinnedIDs: [String] = [],
                    excludedFromFrequent: Set<String> = [], now: Date = .now) -> AppHighlights {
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
            guard id != AppItem.launcherID, !excluded.contains(id), !excludedFromFrequent.contains(id),
                  discoveries[id] == nil,
                  let app = apps[id], !app.isHidden else { return nil }
            let weight = record.weight(at: now)
            guard weight >= Self.frequentThreshold else { return nil }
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
