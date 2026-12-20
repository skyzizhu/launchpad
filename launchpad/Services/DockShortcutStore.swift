import Foundation
import Observation

private final class DockChangeReceiver: NSObject, DockChangeListener {
    let changed: @MainActor @Sendable () -> Void

    init(changed: @escaping @MainActor @Sendable () -> Void) {
        self.changed = changed
    }

    func dockShortcutChanged() {
        Task { @MainActor [changed] in changed() }
    }
}

@MainActor @Observable
final class DockShortcutStore {
    static let shared = DockShortcutStore()
    private(set) var status: DockShortcutStatus?
    private(set) var busy = false
    var settingsWindowVisible = false
    @ObservationIgnored private var request: NSXPCConnection?
    @ObservationIgnored private var timeout: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var refreshPending = false
    @ObservationIgnored private var subscription: NSXPCConnection?

    /// Claim before writing. Even if a reply is lost, a later launch must
    /// not undo a user's decision to remove the shortcut.
    static func claimAutomaticPin(background: Bool, app: URL, defaults: UserDefaults) -> Bool {
        let key = "LaunchSpace.dmg.didOfferDockShortcut"
        guard background, !defaults.bool(forKey: key), DockShortcut.isInstalled(app) else { return false }
        defaults.set(true, forKey: key)
        return true
    }

    func pinOnceIfNeeded(background: Bool) {
        guard Self.claimAutomaticPin(background: background, app: Bundle.main.bundleURL, defaults: .standard)
        else { return }
        perform(.add)
    }

    /// Watch manual changes directly. The periodic check covers a missing
    /// notification or a helper restart while Settings remains open.
    func monitorStatus() async {
        let connection = LauncherHelperConnection.connection()
        subscription = connection
        connection.exportedInterface = NSXPCInterface(with: DockChangeListener.self)
        connection.exportedObject = DockChangeReceiver { [weak self, weak connection] in
            guard let self, let connection, subscription === connection else { return }
            refreshStatus()
        }
        connection.resume()
        let proxy = connection.remoteObjectProxyWithErrorHandler { _ in } as? LauncherHelperProtocol
        proxy?.observeDockShortcut()
        defer {
            connection.invalidate()
            if subscription === connection {
                subscription = nil
                refreshPending = false
            }
        }

        // The subscription sends an initial change. Dock can publish the
        // bookmark a little after saving the tile, so retry briefly too.
        var confirmationDelays = [60, 90, 140, 210, 300, 400, 500].makeIterator()
        while !Task.isCancelled {
            let delay = status == .saved ? confirmationDelays.next() : nil
            do {
                try await Task.sleep(for: .milliseconds(delay ?? 1000),
                                     tolerance: .milliseconds(delay == nil ? 50 : 10))
            } catch { return }
            perform(.check)
        }
    }

    /// A change can arrive between the helper's read and its reply. Coalesce
    /// those events into one fresh read without interrupting an add/replace.
    func refreshStatus() {
        if request != nil {
            refreshPending = true
        } else {
            perform(.check)
        }
    }

    func perform(_ action: DockShortcutAction) {
        guard !busy else { return }
        if action == .check && request != nil { return }
        cancel()
        if action != .check { busy = true }
        let connection = LauncherHelperConnection.connection()
        let token = generation
        request = connection
        let finish: @Sendable (Int) -> Void = { [weak self] raw in
            Task { @MainActor [weak self] in
                guard let self, generation == token else { return }
                cancel()
                let next = DockShortcutStatus(rawValue: raw) ?? .unavailable
                if status != next { status = next }
                if refreshPending {
                    refreshPending = false
                    perform(.check)
                }
            }
        }
        timeout = Task {
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            finish(DockShortcutStatus.unavailable.rawValue)
        }
        connection.resume()
        let proxy = connection.remoteObjectProxyWithErrorHandler { _ in
            finish(DockShortcutStatus.unavailable.rawValue)
        } as? LauncherHelperProtocol
        proxy?.shortcut(action: action.rawValue, reply: finish)
    }

    private func cancel() {
        generation &+= 1
        timeout?.cancel()
        timeout = nil
        request?.invalidate()
        request = nil
        if busy { busy = false }
    }
}
