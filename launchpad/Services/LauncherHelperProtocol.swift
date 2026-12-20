import Foundation

@objc(LaunchSpaceHelperProtocol)
protocol LauncherHelperProtocol {
    /// Fixed operation only. Clients cannot choose the process or AX attribute.
    func read(prompt: Bool, includeLabels: Bool, reply: @escaping ([String: String], Int) -> Void)
    func shortcut(action: Int, reply: @escaping (Int) -> Void)
    func observeDockShortcut()
    func recycleApplication(_ target: Data, reply: @escaping (Int) -> Void)
}

@objc(LaunchSpaceDockChangeListener)
protocol DockChangeListener {
    func dockShortcutChanged()
}

enum DockBadgeStatus: Int {
    case ready, permissionRequired, unavailable
}

enum DockBadgeValue {
    /// Never forward arbitrary Dock status text or notification content.
    static func label(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value != "0" else { return nil }
        if value == "!" || value == "99+" || value == "999+" { return value }
        guard value.allSatisfy(\.isNumber) else { return "•" }
        return value.count > 3 ? "999+" : value
    }
}
