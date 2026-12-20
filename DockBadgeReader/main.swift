import AppKit
import ApplicationServices

final class LauncherHelper: NSObject, NSXPCListenerDelegate, LauncherHelperProtocol {
    private let shortcutQueue = DispatchQueue(label: "LaunchSpace.DockShortcut")
    private let trashQueue = DispatchQueue(label: "LaunchSpace.Trash")

    func recycleApplication(_ data: Data, reply: @escaping (Int) -> Void) {
        trashQueue.async {
            guard let target = try? JSONDecoder().decode(TrashTarget.self, from: data),
                  let url = target.validatedURL(in: Self.applicationRoots()) else {
                reply(TrashResult.rejected.rawValue)
                return
            }
            do {
                // Never fall back to permanent deletion on a volume without Trash.
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                reply(TrashResult.moved.rawValue)
            } catch CocoaError.userCancelled {
                reply(TrashResult.cancelled.rawValue)
            } catch {
                reply((TrashTarget.needsAccess(error) ? TrashResult.denied : .failed).rawValue)
            }
        }
    }

    private static func applicationRoots() -> [URL] {
        let fm = FileManager.default
        let volumes = fm.mountedVolumeURLs(includingResourceValuesForKeys: nil,
                                           options: [.skipHiddenVolumes]) ?? []
        return [URL(filePath: "/Applications"), fm.homeDirectoryForCurrentUser.appending(path: "Applications")]
            + volumes.filter { $0.path.hasPrefix("/Volumes/") }.map { $0.appending(path: "Applications") }
    }

    func shortcut(action: Int, reply: @escaping (Int) -> Void) {
        shortcutQueue.async {
            guard let request = DockShortcutAction(rawValue: action) else {
                reply(DockShortcutStatus.unavailable.rawValue)
                return
            }
            reply(DockPreferences.perform(request).rawValue)
        }
    }

    func observeDockShortcut() {
        guard let connection = NSXPCConnection.current(), connection.invalidationHandler == nil,
              let observer = DockPreferencesObserver(connection: connection) else { return }
        connection.invalidationHandler = { observer.stop() }
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        // A bundled service listener does not own a connection until resume.
        // Verify each incoming connection before exporting the reader.
        connection.setCodeSigningRequirement("anchor apple generic and identifier \"com.iashes.launchpad\" and certificate leaf[subject.OU] = \"5X9FV29QBX\"")
        connection.exportedInterface = NSXPCInterface(with: LauncherHelperProtocol.self)
        connection.remoteObjectInterface = NSXPCInterface(with: DockChangeListener.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    func read(prompt: Bool, includeLabels: Bool, reply: @escaping ([String: String], Int) -> Void) {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        guard AXIsProcessTrustedWithOptions(options) else {
            reply([:], DockBadgeStatus.permissionRequired.rawValue)
            return
        }
        guard includeLabels else { reply([:], DockBadgeStatus.ready.rawValue); return }
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            reply([:], DockBadgeStatus.unavailable.rawValue)
            return
        }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.25)
        guard let children = attribute(app, kAXChildrenAttribute) as? [AXUIElement],
              let list = children.first(where: { attribute($0, kAXRoleAttribute) as? String == kAXListRole }),
              let tiles = attribute(list, kAXChildrenAttribute) as? [AXUIElement] else {
            reply([:], DockBadgeStatus.unavailable.rawValue)
            return
        }
        var badges = [String: String]()
        for tile in tiles {
            guard attribute(tile, kAXSubroleAttribute) as? String == "AXApplicationDockItem",
                  let raw = attribute(tile, "AXStatusLabel") as? String,
                  let label = DockBadgeValue.label(raw),
                  let url = attribute(tile, kAXURLAttribute) as? URL, url.isFileURL,
                  url.pathExtension.lowercased() == "app" else { continue }
            badges[url.standardizedFileURL.path] = label
        }
        reply(badges, DockBadgeStatus.ready.rawValue)
    }

    private func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &result) == .success ? result : nil
    }
}

/// Observe only while the settings row has a live subscription. Never send
/// Dock contents to the app: a change just invalidates its last status read.
private final class DockPreferencesObserver: NSObject {
    private let preferences: UserDefaults
    private weak var connection: NSXPCConnection?

    init?(connection: NSXPCConnection) {
        guard let preferences = UserDefaults(suiteName: DockPreferences.domain as String) else { return nil }
        self.preferences = preferences
        self.connection = connection
        super.init()
        // The initial callback closes the race between the first status read
        // and installing the subscription.
        preferences.addObserver(self, forKeyPath: DockPreferences.key as String, options: .initial, context: nil)
    }

    func stop() {
        preferences.removeObserver(self, forKeyPath: DockPreferences.key as String)
    }

    override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                               change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        let listener = connection?.remoteObjectProxyWithErrorHandler { _ in } as? DockChangeListener
        listener?.dockShortcutChanged()
    }
}

private enum DockPreferences {
    static let domain = "com.apple.dock" as CFString
    static let key = "persistent-apps" as CFString

    static func perform(_ action: DockShortcutAction) -> DockShortcutStatus {
        // .../LaunchSpace.app/Contents/XPCServices/DockBadgeReader.xpc
        let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().resolvingSymlinksInPath()
        guard app.pathExtension == "app", Bundle(url: app)?.bundleIdentifier == DockShortcut.identifier,
              let tiles = readTiles() else { return .unavailable }
        let shortcut = DockShortcut(app: app)
        let fixed = CFPreferencesCopyAppValue("static-apps" as CFString, domain) as? [DockShortcut.Tile] ?? []
        let status = shortcut.status(in: tiles, fixed: fixed)
        if status == .pinned || status == .saved { return status }
        guard DockShortcut.isInstalled(app) else { return .needsInstall }
        guard !CFPreferencesAppValueIsForced(key, domain),
              CFPreferencesCopyAppValue("contents-immutable" as CFString, domain) as? Bool != true,
              CFPreferencesCopyAppValue("static-only" as CFString, domain) as? Bool != true
        else { return .unavailable }
        guard action != .check, status != .unavailable else { return status }
        guard let updated = shortcut.updating(tiles, action: action) else { return status }

        // Abort if the user has reordered the Dock since the initial read.
        // Never replace the entire preference domain or reset a missing list.
        guard let latest = readTiles(), (latest as NSArray).isEqual(tiles as NSArray) else { return .unavailable }
        CFPreferencesSetAppValue(key, updated as CFArray, domain)
        guard let saved = readTiles() else { return .unavailable }
        let result = shortcut.status(in: saved)
        guard result == .saved || result == .pinned else { return .unavailable }
        DistributedNotificationCenter.default().postNotificationName(
            .init("com.apple.dock.prefchanged"), object: nil, userInfo: nil, deliverImmediately: true
        )
        return result
    }

    private static func readTiles() -> [DockShortcut.Tile]? {
        guard CFPreferencesAppSynchronize(domain) else { return nil }
        return CFPreferencesCopyAppValue(key, domain) as? [DockShortcut.Tile]
    }
}

let helper = LauncherHelper()
let listener = NSXPCListener.service()
listener.delegate = helper
listener.resume()
